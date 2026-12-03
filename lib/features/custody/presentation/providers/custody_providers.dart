import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase, SupabaseClient;

import '../../data/custody_repository.dart';
import '../../domain/entities/custody_dashboard.dart';
import '../../domain/entities/custody_ledger_entry.dart';
import '../../domain/entities/stock_item.dart';
import '../../domain/entities/stock_request.dart';

final custodyRepositoryProvider = Provider<CustodyRepository>((ref) {
  SupabaseClient? client;
  try { client = Supabase.instance.client; } on Object { client = null; }
  return CustodyRepository(client);
});

final ownCustodyDashboardProvider = FutureProvider.autoDispose
    .family<CustodyDashboard?, String>((ref, String companyId) {
  return ref.read(custodyRepositoryProvider).getOwnDashboard(companyId);
});

final ownCustodyLedgerProvider = FutureProvider.autoDispose
    .family<List<CustodyLedgerEntry>, String>((ref, String companyId) {
  return ref.read(custodyRepositoryProvider).getOwnLedger(companyId: companyId);
});

final ownStockProvider = FutureProvider.autoDispose
    .family<List<WarehouseStockItem>, String>((ref, String companyId) {
  return ref.read(custodyRepositoryProvider).getOwnStock(companyId);
});

final mainWarehouseStockForRepProvider = FutureProvider.autoDispose
    .family<List<WarehouseStockItem>, String>((ref, String companyId) {
  return ref.read(custodyRepositoryProvider).getMainWarehouseStockForRep(companyId);
});

final myStockRequestsProvider = FutureProvider.autoDispose
    .family<List<StockRequest>, String>((ref, String companyId) {
  return ref.read(custodyRepositoryProvider).getMyStockRequests(companyId);
});
