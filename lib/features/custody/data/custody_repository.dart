import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/network/pending_operation.dart';
import '../../../core/network/queued_write.dart';
import '../domain/entities/custody_dashboard.dart';
import '../domain/entities/custody_ledger_entry.dart';
import '../domain/entities/stock_item.dart';
import '../domain/entities/stock_request.dart';

class CustodyRepository {
  final SupabaseClient? _client;
  CustodyRepository(this._client);

  SupabaseClient get _supabase {
    final c = _client;
    if (c == null) throw const CustodyException(message: 'تعذّر الاتصال بالخادم');
    return c;
  }

  Future<CustodyDashboard?> getOwnDashboard(String companyId) async {
    try {
      final res = await _supabase.rpc('get_rep_custody_dashboard', params: {'p_company_id': companyId});
      if (res == null) return null;
      return CustodyDashboard.fromMap(res as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      if (e.message.contains('Not an active rep')) return null;
      rethrow;
    }
  }

  Future<List<CustodyLedgerEntry>> getOwnLedger({
    required String companyId, DateTime? from, DateTime? to,
  }) async {
    final res = await _supabase.rpc('get_rep_custody_ledger_cash', params: {
      'p_company_id': companyId,
      'p_from': from?.toUtc().toIso8601String(),
      'p_to': to?.toUtc().toIso8601String(),
    });
    return (res as List).map((e) => CustodyLedgerEntry.fromMap(e as Map<String, dynamic>)).toList();
  }

  Future<List<WarehouseStockItem>> getOwnStock(String companyId) async {
    final res = await _supabase.rpc('get_rep_own_stock', params: {'p_company_id': companyId});
    return (res as List).map((e) => WarehouseStockItem.fromMap(e as Map<String, dynamic>)).toList();
  }

  Future<List<WarehouseStockItem>> getMainWarehouseStockForRep(String companyId) async {
    final res = await _supabase.rpc('get_main_warehouse_stock_for_rep', params: {'p_company_id': companyId});
    return (res as List).map((e) => WarehouseStockItem.fromMap(e as Map<String, dynamic>)).toList();
  }

  /// Asks the warehouse for stock, or keeps the request on the device when the
  /// server cannot be reached.
  ///
  /// The stock-request RPC takes no `client_uuid`, so a request whose answer
  /// was lost is parked for review instead of resent: a duplicate here means
  /// the warehouse loads the same order twice.
  Future<QueuedWriteOutcome> createStockRequest({
    required String companyId, required List<Map<String, dynamic>> items,
  }) async {
    final String clientUuid = const Uuid().v4();
    return QueuedWrite.send(
      client: _supabase,
      companyId: companyId,
      clientUuid: clientUuid,
      type: PendingOperationType.stockRequest,
      params: <String, Object?>{
        'p_company_id': companyId,
        'p_items': items,
      },
    );
  }

  Future<List<StockRequest>> getMyStockRequests(String companyId) async {
    final res = await _supabase.rpc('get_rep_stock_requests', params: {'p_company_id': companyId});
    return (res as List).map((e) => StockRequest.fromMap(e as Map<String, dynamic>)).toList();
  }
}

class CustodyException implements Exception {
  final String message;
  const CustodyException({required this.message});
  @override
  String toString() => message;
}

String translateCustodyError(Object error) {
  final msg = error is CustodyException ? error.message : error.toString();
  if (msg.contains('Permission denied')) return 'لا تملك صلاحية.';
  if (msg.contains('Not an active rep')) return 'هذا الحساب ليس مندوباً نشطاً.';
  if (msg.contains('Connection') || msg.contains('SocketException')) return 'تعذّر الاتصال.';
  return 'حدث خطأ غير متوقع.';
}
