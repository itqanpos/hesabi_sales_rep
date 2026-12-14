import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/user_message.dart';
import '../../../core/local/snapshot_cache.dart';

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

  /// لوحة العهدة، من السيرفر أو من نسخة الجهاز لو النت قاطع.
  Future<CachedResult<CustodyDashboard?>> getOwnDashboard(
      String companyId) async {
    final CachedResult<Object?> result = await _cached(
      key: 'custody.dashboard.$companyId',
      what: 'عهدتك',
      fetch: () async {
        try {
          return await _supabase.rpc('get_rep_custody_dashboard',
              params: {'p_company_id': companyId});
        } on PostgrestException catch (e) {
          if (e.message.contains('Not an active rep')) return null;
          rethrow;
        }
      },
    );
    final Object? raw = result.data;
    return CachedResult<CustodyDashboard?>(
      data: raw is Map ? CustodyDashboard.fromMap(raw.cast<String, dynamic>()) : null,
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  Future<CachedResult<List<CustodyLedgerEntry>>> getOwnLedger({
    required String companyId, DateTime? from, DateTime? to,
  }) async {
    final CachedResult<Object?> result = await _cached(
      key: 'custody.ledger.$companyId',
      what: 'حركة الخزنة',
      fetch: () => _supabase.rpc('get_rep_custody_ledger_cash', params: {
        'p_company_id': companyId,
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': to?.toUtc().toIso8601String(),
      }),
    );
    final Object? raw = result.data;
    return CachedResult<List<CustodyLedgerEntry>>(
      data: <CustodyLedgerEntry>[
        if (raw is List)
          for (final Object? row in raw)
            if (row is Map) CustodyLedgerEntry.fromMap(row.cast<String, dynamic>()),
      ],
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  Future<CachedResult<List<WarehouseStockItem>>> getOwnStock(
      String companyId) async {
    final CachedResult<Object?> result = await _cached(
      key: 'custody.stock.$companyId',
      what: 'بضاعتك',
      fetch: () => _supabase
          .rpc('get_rep_own_stock', params: {'p_company_id': companyId}),
    );
    return _stock(result);
  }

  Future<CachedResult<List<WarehouseStockItem>>> getMainWarehouseStockForRep(
      String companyId) async {
    final CachedResult<Object?> result = await _cached(
      // v2: النتيجة بقت فيها `barcode` (ميجريشن 084). النسخة القديمة
      // المحفوظة على الأجهزة معندهاش العمود، فبدل ما نمسحها بنغيّر المفتاح
      // فتبقى بيانات ميتة والجديد يتملى من الشبكة أول مرة.
      key: 'custody.warehouse.v2.$companyId',
      what: 'مخزن الشركة',
      fetch: () => _supabase.rpc('get_main_warehouse_stock_for_rep',
          params: {'p_company_id': companyId}),
    );
    return _stock(result);
  }

  CachedResult<List<WarehouseStockItem>> _stock(CachedResult<Object?> result) {
    final Object? raw = result.data;
    return CachedResult<List<WarehouseStockItem>>(
      data: <WarehouseStockItem>[
        if (raw is List)
          for (final Object? row in raw)
            if (row is Map) WarehouseStockItem.fromMap(row.cast<String, dynamic>()),
      ],
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  Future<Map<String, dynamic>> createStockRequest({
    required String companyId, required List<Map<String, dynamic>> items,
  }) async {
    final res = await _supabase.rpc('create_stock_request', params: {'p_company_id': companyId, 'p_items': items});
    return res as Map<String, dynamic>;
  }

  Future<CachedResult<List<StockRequest>>> getMyStockRequests(
      String companyId) async {
    final CachedResult<Object?> result = await _cached(
      key: 'custody.requests.$companyId',
      what: 'طلبات التوريد',
      fetch: () => _supabase
          .rpc('get_rep_stock_requests', params: {'p_company_id': companyId}),
    );
    final Object? raw = result.data;
    return CachedResult<List<StockRequest>>(
      data: <StockRequest>[
        if (raw is List)
          for (final Object? row in raw)
            if (row is Map) StockRequest.fromMap(row.cast<String, dynamic>()),
      ],
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  Future<CachedResult<Object?>> _cached({
    required String key,
    required String what,
    required Future<Object?> Function() fetch,
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    return loadJsonCached(cache: cache, key: key, what: what, fetch: fetch);
  }
}

class CustodyException implements Exception {
  final String message;
  const CustodyException({required this.message});
  @override
  String toString() => message;
}

/// نفس مترجم الأخطاء الموحّد، ومحتفظ بالاسم ده لأن شاشات العهدة بتناديه.
String translateCustodyError(Object error) {
  if (error is CustodyException && error.message.isNotEmpty) {
    return error.message;
  }
  return userMessage(error);
}
