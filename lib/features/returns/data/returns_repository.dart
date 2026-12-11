import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/local/snapshot_cache.dart';
import '../../../core/network/pending_operation.dart';
import '../../../core/network/queued_write.dart';
import '../domain/return_models.dart';

class ReturnsRepository {
  final SupabaseClient _sb;
  ReturnsRepository(this._sb);

  /// مفتاح نسخة الجهاز من المرتجعات.
  static String returnsKey({
    required String companyId,
    required String salesRepId,
    DateTime? from,
    DateTime? to,
  }) =>
      'returns.$companyId.$salesRepId.'
      '${from == null ? 'all' : _dateStr(from)}.'
      '${to == null ? 'all' : _dateStr(to)}';

  static String returnableSalesKey({
    required String companyId,
    required String customerId,
    int limit = 20,
  }) =>
      'returns.sales.$companyId.$customerId.$limit';

  static String returnableItemsKey(String companyId, String saleId) =>
      'returns.items.$companyId.$saleId';

  /// المرتجعات، من السيرفر أو من نسخة الجهاز لو النت قاطع.
  Future<CachedResult<List<ReturnEntry>>> listReturns({
    required String companyId,
    required String salesRepId,
    DateTime? from,
    DateTime? to,
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: returnsKey(
        companyId: companyId,
        salesRepId: salesRepId,
        from: from,
        to: to,
      ),
      what: 'المرتجعات',
      fetch: () => _sb.rpc('get_rep_returns', params: {
        'p_company_id': companyId,
        'p_sales_rep_id': salesRepId,
        'p_from_date': from == null ? null : _dateStr(from),
        'p_to_date': to == null ? null : _dateStr(to),
      }),
    );
    final Object? raw = result.data;
    return CachedResult<List<ReturnEntry>>(
      data: <ReturnEntry>[
        if (raw is List)
          for (final Object? row in raw)
            if (row is Map) ReturnEntry.fromJson(row.cast<String, dynamic>()),
      ],
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  /// نفس نسخة العملاء اللي نقطة البيع بتستخدمها، فالبحث شغال أوفلاين.
  Future<List<ReturnCustomer>> searchCustomers({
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
        .map(ReturnCustomer.fromJson)
        .where((c) {
          if (q.isEmpty) return true;
          return c.name.toLowerCase().contains(q) ||
              (c.phone ?? '').toLowerCase().contains(q);
        })
        .toList();
  }

  /// الفواتير اللي ينفع عليها مرتجع، محفوظة على الجهاز كمان.
  Future<CachedResult<List<ReturnableSale>>> getReturnableSales({
    required String companyId,
    required String customerId,
    int limit = 20,
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: returnableSalesKey(
        companyId: companyId,
        customerId: customerId,
        limit: limit,
      ),
      what: 'فواتير العميل',
      fetch: () => _sb.rpc('get_returnable_sales', params: {
        'p_company_id': companyId,
        'p_customer_id': customerId,
        'p_limit': limit,
      }),
    );
    final Object? raw = result.data;
    return CachedResult<List<ReturnableSale>>(
      data: <ReturnableSale>[
        if (raw is List)
          for (final Object? row in raw)
            if (row is Map)
              ReturnableSale.fromJson(row.cast<String, dynamic>()),
      ],
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  /// بنود الفاتورة القابلة للارتجاع، محفوظة على الجهاز كمان.
  Future<CachedResult<List<ReturnableSaleItem>>> getReturnableSaleItems({
    required String companyId,
    required String saleId,
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: returnableItemsKey(companyId, saleId),
      what: 'بنود الفاتورة',
      fetch: () => _sb.rpc('get_returnable_sale_items', params: {
        'p_company_id': companyId,
        'p_sale_id': saleId,
      }),
    );
    final Object? raw = result.data;
    return CachedResult<List<ReturnableSaleItem>>(
      data: <ReturnableSaleItem>[
        if (raw is List)
          for (final Object? row in raw)
            if (row is Map)
              ReturnableSaleItem.fromJson(row.cast<String, dynamic>()),
      ],
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  Future<List<FreeReturnProduct>> searchFreeReturnProducts({
    required String companyId,
    String query = '',
    int limit = 30,
  }) async {
    var q = _sb
        .from('products')
        .select('id, name, default_unit_id, selling_price')
        .eq('company_id', companyId)
        .eq('is_active', true);
    final qs = query.trim();
    if (qs.isNotEmpty) q = q.ilike('name', '%$qs%');

    final rows = await q.order('name').limit(limit);
    final list = (rows as List).cast<Map<String, dynamic>>();
    if (list.isEmpty) return [];

    final unitIds = <String>{
      for (final p in list)
        if (p['default_unit_id'] != null) p['default_unit_id'] as String
    }.toList();

    final unitMap = <String, String>{};
    if (unitIds.isNotEmpty) {
      final ures = await _sb
          .from('units')
          .select('id, name')
          .eq('company_id', companyId)
          .inFilter('id', unitIds);
      for (final u in (ures as List)) {
        unitMap[u['id'] as String] = (u['name'] as String?) ?? '';
      }
    }

    return list.map((p) {
      final uid = p['default_unit_id'] as String?;
      return FreeReturnProduct(
        id: p['id'] as String,
        name: p['name'] as String,
        unitId: uid,
        unitName: unitMap[uid] ?? '',
        price: (p['selling_price'] as num?)?.toDouble() ?? 0,
      );
    }).toList();
  }

  /// Records a sale return. Returns true when the return is only on the
  /// device: the server has not accepted it yet.
  Future<bool> createReturn({
    required String companyId,
    required String? customerId,
    required String? saleId,
    required String refundMethod,
    required List<ReturnLineInput> items,
    String? notes,
  }) async {
    final String clientUuid = const Uuid().v4();
    final QueuedWriteOutcome outcome = await QueuedWrite.send(
      client: _sb,
      companyId: companyId,
      clientUuid: clientUuid,
      type: PendingOperationType.saleReturn,
      params: <String, Object?>{
        'p_company_id': companyId,
        'p_client_uuid': clientUuid,
        'p_payload': <String, Object?>{
          if (saleId != null) 'sale_id': saleId,
          if (customerId != null) 'customer_id': customerId,
          'refund_method': refundMethod,
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
          'items': items.map((i) => i.toJson()).toList(),
        },
      },
    );
    return outcome.isPending;
  }

  static String _dateStr(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
