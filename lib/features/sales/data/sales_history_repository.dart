import 'package:supabase_flutter/supabase_flutter.dart';

import '../../customers/domain/customer_models.dart' show StatementEntry;
import '../../pos/domain/pos_models.dart' show PaymentEntry;
import '../domain/sales_models.dart';

class SalesHistoryRepository {
  final SupabaseClient _client;
  SalesHistoryRepository(this._client);

  Future<List<SaleSummary>> listSales({
    required String companyId,
    required String salesRepId,
    DateTime? fromDate,
    DateTime? toDate,
    String? search,
    int limit = 100,
  }) async {
    final res = await _client.rpc('get_rep_sales', params: {
      'p_company_id': companyId,
      'p_sales_rep_id': salesRepId,
      'p_from_date': fromDate?.toUtc().toIso8601String(),
      'p_to_date': toDate?.toUtc().toIso8601String(),
      'p_search': (search?.trim().isEmpty ?? true) ? null : search!.trim(),
      'p_limit': limit,
    });
    return (res as List).cast<Map<String, dynamic>>().map(SaleSummary.fromJson).toList();
  }

  /// The customer's balance immediately before [before], summed from the same
  /// ledger the statement screen reads (`get_customer_statement`). Never from
  /// the stored `customers.balance`: that is only right for the customer's
  /// latest invoice.
  ///
  /// Returns null when the ledger could not be read, so the screen can leave
  /// the previous-balance rows out instead of showing a zero it made up.
  Future<double?> customerBalanceBefore({
    required String companyId,
    required String customerId,
    required DateTime before,
  }) async {
    try {
      final res = await _client.rpc('get_customer_statement', params: {
        'p_company_id': companyId,
        'p_customer_id': customerId,
        'p_from_date': null,
        'p_to_date': null,
      });
      double balance = 0;
      for (final dynamic row in res as List) {
        final StatementEntry entry =
            StatementEntry.fromJson(row as Map<String, dynamic>);
        if (entry.date.isBefore(before)) balance += entry.balanceEffect;
      }
      return balance;
    } catch (_) {
      return null;
    }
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

  Future<SaleDetail?> getSaleDetail({
    required String saleId,
    required String companyId,
  }) async {
    final res = await _client.rpc('get_rep_sale_detail', params: {
      'p_sale_id': saleId,
      'p_company_id': companyId,
    });
    if (res == null) return null;
    return SaleDetail.fromJson(res as Map<String, dynamic>);
  }
}
