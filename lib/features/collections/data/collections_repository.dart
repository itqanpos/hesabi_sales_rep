import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/local/snapshot_cache.dart';
import '../../../core/network/pending_operation.dart';
import '../../../core/network/queued_write.dart';
import '../domain/collection_models.dart';

/// نتيجة تسجيل الدفعة: معرّفها على السيرفر (لو اتقبلت) وهل لسه على الجهاز.
class PaymentCreationResult {
  const PaymentCreationResult({this.paymentId, required this.isPending});

  final String? paymentId;
  final bool isPending;

  bool get hasId => paymentId != null;
}

class CollectionsRepository {
  final SupabaseClient _sb;
  CollectionsRepository(this._sb);

  /// مفتاح نسخة الجهاز من التحصيل. الفترة جزء من المفتاح لأن كل فلتر
  /// إجابته مختلفة.
  static String collectionsKey({
    required String companyId,
    required String salesRepId,
    DateTime? from,
    DateTime? to,
  }) =>
      'collections.$companyId.$salesRepId.'
      '${from == null ? 'all' : _dateStr(from)}.'
      '${to == null ? 'all' : _dateStr(to)}';

  static String customerInvoicesKey({
    required String companyId,
    required String customerId,
    int limit = 20,
  }) =>
      'collections.invoices.$companyId.$customerId.$limit';

  /// التحصيل، من السيرفر أو من نسخة الجهاز لو النت قاطع.
  Future<CachedResult<List<CollectionEntry>>> listCollections({
    required String companyId,
    required String salesRepId,
    DateTime? from,
    DateTime? to,
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: collectionsKey(
        companyId: companyId,
        salesRepId: salesRepId,
        from: from,
        to: to,
      ),
      what: 'التحصيل',
      fetch: () => _sb.rpc('get_rep_collections', params: {
        'p_company_id': companyId,
        'p_sales_rep_id': salesRepId,
        'p_from_date': from == null ? null : _dateStr(from),
        'p_to_date': to == null ? null : _dateStr(to),
      }),
    );
    final Object? raw = result.data;
    return CachedResult<List<CollectionEntry>>(
      data: <CollectionEntry>[
        if (raw is List)
          for (final Object? row in raw)
            if (row is Map)
              CollectionEntry.fromJson(row.cast<String, dynamic>()),
      ],
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  /// نفس نسخة العملاء اللي نقطة البيع بتستخدمها، فالبحث شغال أوفلاين.
  Future<List<CollectionCustomer>> searchCustomers({
    required String companyId,
    String query = '',
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: 'pos.customers.$companyId',
      what: 'العملاء',
      fetch: () =>
          _sb.rpc('get_pos_customers', params: {'p_company_id': companyId}),
    );
    final Object? res = result.data;
    final q = query.trim().toLowerCase();
    return (res as List)
        .cast<Map<String, dynamic>>()
        .map(CollectionCustomer.fromJson)
        .where((c) {
          if (q.isEmpty) return true;
          return c.name.toLowerCase().contains(q) ||
              (c.phone ?? '').toLowerCase().contains(q);
        })
        .toList();
  }

  /// فواتير العميل، ومحفوظة على الجهاز عشان التحصيل يشتغل بلا نت.
  Future<CachedResult<List<CustomerInvoice>>> getCustomerInvoices({
    required String companyId,
    required String customerId,
    int limit = 20,
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: customerInvoicesKey(
        companyId: companyId,
        customerId: customerId,
        limit: limit,
      ),
      what: 'فواتير العميل',
      fetch: () => _sb.rpc('get_customer_invoices', params: {
        'p_company_id': companyId,
        'p_customer_id': customerId,
        'p_limit': limit,
      }),
    );
    final Object? raw = result.data;
    return CachedResult<List<CustomerInvoice>>(
      data: <CustomerInvoice>[
        if (raw is List)
          for (final Object? row in raw)
            if (row is Map)
              CustomerInvoice.fromJson(row.cast<String, dynamic>()),
      ],
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  // Deprecated (بس سايبينها عشان مفيش حاجة تكسر)
  Future<List<UnpaidInvoice>> getCustomerUnpaidInvoices({
    required String companyId,
    required String customerId,
  }) async {
    final res = await _sb.rpc('get_customer_unpaid_invoices', params: {
      'p_company_id': companyId,
      'p_customer_id': customerId,
    });
    return (res as List)
        .map((e) => UnpaidInvoice.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Records a customer payment. [PaymentCreationResult.isPending] is true
  /// when the payment is only on the device: the server has not accepted it
  /// yet, and then there is no server id to link to a visit.
  Future<PaymentCreationResult> createPayment({
    required String companyId,
    required String customerId,
    required double amount,
    required String method,
    String? reference,
    String? notes,
  }) async {
    final String clientUuid = const Uuid().v4();
    final QueuedWriteOutcome outcome = await QueuedWrite.send(
      client: _sb,
      companyId: companyId,
      clientUuid: clientUuid,
      type: PendingOperationType.customerPayment,
      params: <String, Object?>{
        'p_company_id': companyId,
        'p_client_uuid': clientUuid,
        'p_payload': <String, Object?>{
          'customer_id': customerId,
          'amount': amount,
          'method': method,
          if (reference != null && reference.trim().isNotEmpty)
            'reference': reference.trim(),
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        },
      },
    );
    final Object? id = outcome.result;
    return PaymentCreationResult(
      paymentId: id is String ? id : null,
      isPending: outcome.isPending,
    );
  }

  static String _dateStr(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
