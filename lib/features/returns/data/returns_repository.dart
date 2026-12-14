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

  /// منتجات «المرتجع الحر».
  ///
  /// المصدر هو نفس كتالوج نقطة البيع (`get_rep_pos_catalogue`) مش جدول
  /// `products` مباشرة: المندوب بيشوف أصناف عهدته/فرعه بس، والقراءة المباشرة
  /// من `products` بترجع صفر صفوف بسبب RLS — وده اللي كان بيخلي القائمة فاضية.
  ///
  /// البحث محلي على الاسم **والباركود والـSKU**: قبل كده كان `ilike` على
  /// الاسم بس، فمسح باركود كان بيرجع «لا توجد منتجات».
  Future<List<FreeReturnProduct>> searchFreeReturnProducts({
    required String companyId,
    required String branchId,
    String query = '',
    int limit = 60,
  }) async {
    if (branchId.trim().isEmpty) {
      throw StateError('الفرع مش محدد — افتح الشاشة من جديد.');
    }

    final dynamic raw = await _sb.rpc('get_rep_pos_catalogue', params: {
      'p_company_id': companyId,
      'p_branch_id': branchId,
    });

    final List<Map<String, dynamic>> rows = (raw as List)
        .whereType<Map>()
        .map((Map r) => r.cast<String, dynamic>())
        .toList(growable: false);

    return filterFreeReturnProducts(rows, query: query, limit: limit);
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
