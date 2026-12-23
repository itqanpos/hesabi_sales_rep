import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/local/snapshot_cache.dart';
import '../../../core/network/pending_operation.dart';
import '../../../core/network/queued_write.dart';
import '../domain/visit_models.dart';

class VisitsRepository {
  final SupabaseClient _sb;
  VisitsRepository(this._sb);

  /// مفتاح نسخة الجهاز من الزيارات.
  static String visitsKey({
    required String companyId,
    required String salesRepId,
    DateTime? from,
    DateTime? to,
  }) =>
      'visits.$companyId.$salesRepId.'
      '${from == null ? 'all' : _dateStr(from)}.'
      '${to == null ? 'all' : _dateStr(to)}';

  /// مفتاح نسخة الجهاز من خطة اليوم.
  static String planKey({
    required String companyId,
    required String salesRepId,
    required DateTime day,
  }) =>
      'visits.plan.$companyId.$salesRepId.${_dateStr(day)}';

  /// مفتاح نسخة الجهاز من المتابعة.
  static String followupsKey({
    required String companyId,
    required String salesRepId,
  }) =>
      'visits.followups.$companyId.$salesRepId';

  /// الزيارات، من السيرفر أو من نسخة الجهاز لو النت قاطع.
  Future<CachedResult<List<VisitEntry>>> listVisits({
    required String companyId,
    required String salesRepId,
    DateTime? from,
    DateTime? to,
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: visitsKey(
        companyId: companyId,
        salesRepId: salesRepId,
        from: from,
        to: to,
      ),
      what: 'الزيارات',
      fetch: () => _sb.rpc('get_rep_visits_v2', params: {
        'p_company_id': companyId,
        'p_sales_rep_id': salesRepId,
        'p_from_date': from == null ? null : _dateStr(from),
        'p_to_date': to == null ? null : _dateStr(to),
      }),
    );
    final Object? raw = result.data;
    return CachedResult<List<VisitEntry>>(
      data: <VisitEntry>[
        if (raw is List)
          for (final Object? row in raw)
            if (row is Map) VisitEntry.fromJson(row.cast<String, dynamic>()),
      ],
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  /// زيارات عميل واحد، الأحدث الأول — لسجل الزيارات في بطاقة العميل.
  ///
  /// مش بنضيف RPC جديد: `get_rep_visits_v2` بترجّع زيارات المندوب كلها
  /// (وهي محفوظة على الجهاز أصلًا)، والفلترة على العميل بتتم هنا. كده
  /// السجل بيشتغل أوفلاين زي باقي الشاشة، ومفيش تغيير على القاعدة.
  Future<CachedResult<List<VisitEntry>>> listCustomerVisits({
    required String companyId,
    required String salesRepId,
    required String customerId,
    int limit = 10,
  }) async {
    final CachedResult<List<VisitEntry>> all = await listVisits(
      companyId: companyId,
      salesRepId: salesRepId,
    );
    final List<VisitEntry> mine = all.data
        .where((VisitEntry v) => v.customerId == customerId)
        .toList()
      ..sort((VisitEntry a, VisitEntry b) => b.visitDate.compareTo(a.visitDate));
    return CachedResult<List<VisitEntry>>(
      data: mine.take(limit).toList(growable: false),
      savedAt: all.savedAt,
      fromCache: all.fromCache,
    );
  }

  /// خطة النهاردة. السيرفر بيولّدها بالقاعدة (رصيد أو ما اتزارش من 7 أيام)
  /// وبيرجعها مرتبة بالأقرب لو الإحداثيات معروفة.
  Future<CachedResult<List<VisitPlanEntry>>> listPlan({
    required String companyId,
    required String salesRepId,
    DateTime? day,
    double? latitude,
    double? longitude,
  }) async {
    final DateTime date = day ?? DateTime.now();
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: planKey(
        companyId: companyId,
        salesRepId: salesRepId,
        day: date,
      ),
      what: 'خطة الزيارات',
      fetch: () => _sb.rpc('get_rep_visit_plan', params: {
        'p_company_id': companyId,
        'p_sales_rep_id': salesRepId,
        'p_date': _dateStr(date),
        'p_lat': latitude,
        'p_lng': longitude,
      }),
    );
    final Object? raw = result.data;
    return CachedResult<List<VisitPlanEntry>>(
      data: <VisitPlanEntry>[
        if (raw is List)
          for (final Object? row in raw)
            if (row is Map)
              VisitPlanEntry.fromJson(row.cast<String, dynamic>()),
      ],
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  /// المندوب بيضيف عميل للخطة.
  Future<void> addToPlan({
    required String companyId,
    required String salesRepId,
    required String customerId,
  }) async {
    await _sb.rpc('add_rep_visit_plan', params: {
      'p_company_id': companyId,
      'p_sales_rep_id': salesRepId,
      'p_customer_id': customerId,
      'p_date': _dateStr(DateTime.now()),
    });
  }

  /// المندوب بيشيل عميل من الخطة (الحالة بتبقى cancelled فالقاعدة ما ترجّعهوش
  /// تاني نفس اليوم).
  Future<void> removeFromPlan({required String planId}) async {
    await _sb.rpc('remove_rep_visit_plan', params: {'p_plan_id': planId});
  }

  /// المتابعة: عملاء محتاجين زيارة + زيارات مخططة ما تمتش.
  Future<CachedResult<List<VisitFollowup>>> listFollowups({
    required String companyId,
    required String salesRepId,
    int days = 7,
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: followupsKey(companyId: companyId, salesRepId: salesRepId),
      what: 'المتابعة',
      fetch: () => _sb.rpc('get_rep_visit_followups', params: {
        'p_company_id': companyId,
        'p_sales_rep_id': salesRepId,
        'p_days': days,
      }),
    );
    final Object? raw = result.data;
    return CachedResult<List<VisitFollowup>>(
      data: <VisitFollowup>[
        if (raw is List)
          for (final Object? row in raw)
            if (row is Map) VisitFollowup.fromJson(row.cast<String, dynamic>()),
      ],
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  /// نفس نسخة العملاء اللي نقطة البيع بتستخدمها، فالتسجيل شغال أوفلاين.
  Future<List<VisitCustomer>> searchCustomers({
    required String companyId,
    String query = '',
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> cached = await loadJsonCached(
      cache: cache,
      key: 'pos.customers.$companyId',
      what: 'العملاء',
      fetch: () =>
          _sb.rpc('get_pos_customers', params: {'p_company_id': companyId}),
    );
    final Object? res = cached.data;
    final q = query.trim().toLowerCase();
    return (res as List)
        .cast<Map<String, dynamic>>()
        .map(VisitCustomer.fromJson)
        .where((c) {
          if (q.isEmpty) return true;
          return c.name.toLowerCase().contains(q) ||
              (c.phone ?? '').toLowerCase().contains(q);
        })
        .toList();
  }

  /// تسجيل الزيارة. بيمر على طابور الأوفلاين، فلو النت قاطع بتتحفظ على
  /// الجهاز وتترفع لوحدها (المفتاح `client_uuid` بيمنع التكرار على السيرفر).
  Future<VisitCheckInResult> createVisit({
    required String companyId,
    required String salesRepId,
    String? customerId,
    String? customerName,
    double customerBalance = 0,
    required String outcome,
    String? notes,
    double? latitude,
    double? longitude,
    String? planId,
    String? saleId,
    String? paymentId,
  }) async {
    final String clientUuid = const Uuid().v4();

    final QueuedWriteOutcome queued = await QueuedWrite.send(
      client: _sb,
      companyId: companyId,
      clientUuid: clientUuid,
      type: PendingOperationType.visit,
      params: <String, Object?>{
        'p_company_id': companyId,
        'p_sales_rep_id': salesRepId,
        'p_customer_id': customerId,
        'p_purpose': purposeForOutcome(outcome),
        'p_notes': (notes == null || notes.trim().isEmpty) ? null : notes.trim(),
        'p_latitude': latitude,
        'p_longitude': longitude,
        'p_client_uuid': clientUuid,
        'p_outcome': outcome,
        'p_plan_id': planId,
        'p_sale_id': saleId,
        'p_payment_id': paymentId,
      },
    );

    final Object? id = queued.result;
    return VisitCheckInResult(
      visitId: id is String ? id : clientUuid,
      customerId: customerId,
      customerName: customerName,
      balance: customerBalance,
      outcome: outcome,
      isPending: queued.isPending,
    );
  }

  /// ربط الزيارة بالفاتورة أو إيصال التحصيل بعد ما يتعملوا. best-effort:
  /// فشل الربط ما بيلغيش الزيارة نفسها.
  Future<void> attachResult({
    required String visitId,
    String? saleId,
    String? paymentId,
  }) async {
    await _sb.rpc('attach_rep_visit_result', params: {
      'p_visit_id': visitId,
      'p_sale_id': saleId,
      'p_payment_id': paymentId,
    });
  }

  static String _dateStr(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
