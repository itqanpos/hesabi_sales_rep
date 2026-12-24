import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase, SupabaseClient;

import '../../../../core/local/snapshot_cache.dart';

import '../../../pos/data/pos_repository.dart';
import '../../../pos/domain/pos_models.dart';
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
    .family<CachedResult<CustodyDashboard?>, String>((ref, String companyId) {
  return ref.read(custodyRepositoryProvider).getOwnDashboard(companyId);
});

final ownCustodyLedgerProvider = FutureProvider.autoDispose
    .family<CachedResult<List<CustodyLedgerEntry>>, String>(
        (ref, String companyId) {
  return ref.read(custodyRepositoryProvider).getOwnLedger(companyId: companyId);
});

final ownStockProvider = FutureProvider.autoDispose
    .family<CachedResult<List<WarehouseStockItem>>, String>(
        (ref, String companyId) {
  return ref.read(custodyRepositoryProvider).getOwnStock(companyId);
});

final mainWarehouseStockForRepProvider = FutureProvider.autoDispose
    .family<CachedResult<List<WarehouseStockItem>>, String>(
        (ref, String companyId) {
  return ref.read(custodyRepositoryProvider).getMainWarehouseStockForRep(companyId);
});

final myStockRequestsProvider = FutureProvider.autoDispose
    .family<CachedResult<List<StockRequest>>, String>(
        (ref, String companyId) {
  return ref.read(custodyRepositoryProvider).getMyStockRequests(companyId);
});

/// بضاعة المندوب اللي معاه دلوقتي، لصفحة «منتجاتي» جوّه تبويب العهدة.
///
/// بتيجي من نفس كتالوج نقطة البيع (`get_rep_pos_catalogue`) — يعني رصيد
/// عهدة المندوب هو نفسه اللي بيبيع منه، وفيه السعر والوحدة والباركود. مفيش
/// نداء جديد للسيرفر ولا دالة قاعدة جديدة.
final ownProductsProvider = FutureProvider.autoDispose.family<
    CachedResult<List<PosProduct>>, ({String companyId, String branchId})>(
  (ref, ({String companyId, String branchId}) key) {
    SupabaseClient? client;
    try {
      client = Supabase.instance.client;
    } on Object {
      client = null;
    }
    if (client == null) {
      throw const CustodyException(message: 'تعذّر الاتصال بالخادم');
    }
    return PosRepository(client).loadProducts(key.companyId, key.branchId);
  },
);

/// بيبطّل كل مزوّد أرقامه بتتغيّر لما مخزون المندوب أو رصيد عميل يتحرك من أي
/// مكان: فاتورة في المحل، تسليم عهدة، مرتجع، تسوية جرد، أو تحصيل.
///
/// الشاشات دي بتقرا مرة واحدة وقت الفتح (`autoDispose` بس مش بتعيد القراءة
/// وهي مفتوحة)، فمن غير الإبطال ده الصفحة تفضل بأرقام ما قبل الحركة لحد ما
/// المندوب يعمل سحب للتحديث بإيده.
void invalidateCustodyData(
  void Function(ProviderOrFamily) invalidate, {
  required String companyId,
  required String branchId,
}) {
  invalidate(ownCustodyDashboardProvider(companyId));
  invalidate(ownCustodyLedgerProvider(companyId));
  invalidate(ownStockProvider(companyId));
  invalidate(mainWarehouseStockForRepProvider(companyId));
  invalidate(myStockRequestsProvider(companyId));
  invalidate(
    ownProductsProvider((companyId: companyId, branchId: branchId)),
  );
}
