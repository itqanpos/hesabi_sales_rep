import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/local/snapshot_cache.dart';
import '../../pos/domain/pos_models.dart' show PaymentEntry;
import '../domain/sales_models.dart';

class SalesHistoryRepository {
  final SupabaseClient _client;
  SalesHistoryRepository(this._client);

  /// مفتاح نسخة الجهاز من سجل الفواتير. الفلتر والبحث جزء من المفتاح، لأن
  /// كل تركيبة ليها إجابة مختلفة.
  static String listKey({
    required String companyId,
    required String salesRepId,
    DateTime? fromDate,
    DateTime? toDate,
    String? search,
    int limit = 100,
  }) {
    String stamp(DateTime? d) => d == null
        ? 'all'
        : '${d.year.toString().padLeft(4, '0')}'
            '${d.month.toString().padLeft(2, '0')}'
            '${d.day.toString().padLeft(2, '0')}';
    final String q = (search ?? '').trim().toLowerCase();
    return 'sales.list.$companyId.$salesRepId.'
        '${stamp(fromDate)}.${stamp(toDate)}.$limit.${q.isEmpty ? 'all' : q}';
  }

  static String detailKey(String companyId, String saleId) =>
      'sales.detail.$companyId.$saleId';

  /// سجل الفواتير، من السيرفر أو من نسخة الجهاز لو النت قاطع.
  Future<CachedResult<List<SaleSummary>>> listSales({
    required String companyId,
    required String salesRepId,
    DateTime? fromDate,
    DateTime? toDate,
    String? search,
    int limit = 100,
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: listKey(
        companyId: companyId,
        salesRepId: salesRepId,
        fromDate: fromDate,
        toDate: toDate,
        search: search,
        limit: limit,
      ),
      what: 'سجل الفواتير',
      fetch: () => _client.rpc('get_rep_sales', params: {
        'p_company_id': companyId,
        'p_sales_rep_id': salesRepId,
        'p_from_date': fromDate?.toUtc().toIso8601String(),
        'p_to_date': toDate?.toUtc().toIso8601String(),
        'p_search': (search?.trim().isEmpty ?? true) ? null : search!.trim(),
        'p_limit': limit,
      }),
    );
    final Object? raw = result.data;
    return CachedResult<List<SaleSummary>>(
      data: <SaleSummary>[
        if (raw is List)
          for (final Object? row in raw)
            if (row is Map) SaleSummary.fromJson(row.cast<String, dynamic>()),
      ],
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  /// The invoice's own payment rows, the same rows the printed invoice lists
  /// under «طريقة الدفع». Null when they could not be read.
  Future<List<PaymentEntry>?> listSalePayments(String saleId) async {
    try {
      final rows = await _client
          .from('sale_payments')
          .select('method, amount')
          .eq('sale_id', saleId);
      return (rows as List)
          .cast<Map<String, dynamic>>()
          .map((r) => PaymentEntry(
                method: (r['method'] as String?) ?? 'cash',
                amount: (r['amount'] as num?)?.toDouble() ?? 0,
              ))
          .where((p) => p.amount > 0)
          .toList();
    } catch (_) {
      return null;
    }
  }

  /// تفاصيل فاتورة، محفوظة على الجهاز عشان تفتح تاني بلا نت.
  Future<CachedResult<SaleDetail?>> getSaleDetail({
    required String saleId,
    required String companyId,
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: detailKey(companyId, saleId),
      what: 'الفاتورة',
      fetch: () => _client.rpc('get_rep_sale_detail', params: {
        'p_sale_id': saleId,
        'p_company_id': companyId,
      }),
    );
    final Object? raw = result.data;
    return CachedResult<SaleDetail?>(
      data: raw is Map ? SaleDetail.fromJson(raw.cast<String, dynamic>()) : null,
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }
}
