import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/local/snapshot_cache.dart';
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
      fetch: () => _sb.rpc('get_rep_visits', params: {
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

  Future<String> createVisit({
    required String companyId,
    required String salesRepId,
    String? customerId,
    required String purpose,
    String? notes,
    double? latitude,
    double? longitude,
  }) async {
    final res = await _sb.rpc('create_rep_visit', params: {
      'p_company_id': companyId,
      'p_sales_rep_id': salesRepId,
      'p_customer_id': customerId,
      'p_purpose': purpose,
      'p_notes': notes,
      'p_latitude': latitude,
      'p_longitude': longitude,
    });
    return res as String;
  }

  static String _dateStr(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
