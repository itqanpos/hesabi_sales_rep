// test/master_data_warmup_test.dart
//
// التحميل المسبق هو اللي بيخلي المندوب قادر يبيع من أول مرة من غير نت: الأصناف
// والعملاء بيتحفظوا على الجهاز أول ما يدخل. الاختبارات دي بتثبت إن التحضير
// بيتأكد إن النسخة اتحفظت فعلًا، وإن فشل جزء ما بيمنعش التاني، وإن النسخة
// القديمة بتتعرف على إنها قديمة.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/local/master_data_warmup.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/features/pos/data/pos_repository.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient _client() => SupabaseClient(
      'http://localhost',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );

/// مستودع بيحاكي القراءة الحقيقية: بيكتب نسخة الجهاز وبيرجعها.
class _FakeRepo extends PosRepository {
  _FakeRepo({
    this.failProducts = false,
    this.failCustomers = false,
    this.offline = false,
  }) : super(_client());

  final bool failProducts;
  final bool failCustomers;
  final bool offline;

  @override
  Future<CachedResult<List<PosProduct>>> loadProducts(
      String companyId, String branchId) async {
    if (failProducts) throw StateError('catalogue down');
    final SnapshotCache cache = await LocalSnapshots.instance();
    if (!offline) {
      await cache.write(PosRepository.catalogueKey(companyId, branchId), <Object>[]);
    }
    return CachedResult<List<PosProduct>>(
      data: <PosProduct>[_product('p1'), _product('p2')],
      savedAt: DateTime.now(),
      fromCache: offline,
    );
  }

  @override
  Future<CachedResult<List<PosCustomer>>> loadCustomers(String companyId) async {
    if (failCustomers) throw StateError('customers down');
    final SnapshotCache cache = await LocalSnapshots.instance();
    if (!offline) {
      await cache.write(PosRepository.customersKey(companyId), <Object>[]);
    }
    return CachedResult<List<PosCustomer>>(
      data: <PosCustomer>[_customer('c1')],
      savedAt: DateTime.now(),
      fromCache: offline,
    );
  }
}

PosProduct _product(String id) => PosProduct(
      id: id,
      name: 'منتج $id',
      defaultUnitId: 'u1',
      defaultUnitName: 'علبة',
      defaultPrice: 10,
      stockQty: 5,
      extraUnits: const <PosProductUnit>[],
    );

PosCustomer _customer(String id) => PosCustomer(
      id: id,
      name: 'عميل $id',
      balance: 0,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    LocalSnapshots.reset(SnapshotCache(prefs));
  });

  test('التحضير بيحفظ الأصناف والعملاء ويتأكد إنهم على الجهاز', () async {
    final WarmupReport report = await MasterDataWarmup.run(
      companyId: 'c1',
      branchId: 'b1',
      repository: _FakeRepo(),
    );

    expect(report.ok, isTrue);
    expect(report.catalogueStored, isTrue);
    expect(report.customersStored, isTrue);
    expect(report.catalogueCount, 2);
    expect(report.customersCount, 1);
    expect(report.error, isNull);

    final SnapshotCache cache = await LocalSnapshots.instance();
    expect(await cache.savedAt(PosRepository.catalogueKey('c1', 'b1')),
        isNotNull);
    expect(await cache.savedAt(PosRepository.customersKey('c1')), isNotNull);
    expect(await MasterDataWarmup.isFresh('c1', 'b1'), isTrue);
  });

  test('فشل الأصناف ما بيمنعش حفظ العملاء', () async {
    final WarmupReport report = await MasterDataWarmup.run(
      companyId: 'c1',
      branchId: 'b1',
      repository: _FakeRepo(failProducts: true),
    );

    expect(report.ok, isFalse);
    expect(report.catalogueStored, isFalse);
    expect(report.customersStored, isTrue);
    expect(report.error, contains('الأصناف'));
  });

  test('فشل العملاء ما بيمنعش حفظ الأصناف', () async {
    final WarmupReport report = await MasterDataWarmup.run(
      companyId: 'c1',
      branchId: 'b1',
      repository: _FakeRepo(failCustomers: true),
    );

    expect(report.catalogueStored, isTrue);
    expect(report.customersStored, isFalse);
    expect(report.error, contains('العملاء'));
  });

  test('قراءة من غير كتابة (النت قاطع) ما بتتحسبش حفظ', () async {
    final WarmupReport report = await MasterDataWarmup.run(
      companyId: 'c1',
      branchId: 'b1',
      repository: _FakeRepo(offline: true),
    );

    expect(report.ok, isFalse);
    expect(report.catalogueStored, isFalse);
    expect(report.customersStored, isFalse);
    expect(await MasterDataWarmup.isFresh('c1', 'b1'), isFalse);
  });

  test('الجلسة بتتفتكر والتحضير بيشتغل عليها', () async {
    expect(await MasterDataWarmup.lastSession(), isNull);

    await MasterDataWarmup.rememberSession(companyId: 'c1', branchId: 'b9');
    final ({String companyId, String branchId})? session =
        await MasterDataWarmup.lastSession();
    expect(session?.companyId, 'c1');
    expect(session?.branchId, 'b9');

    final WarmupReport? report = await MasterDataWarmup.runForLastSession(
      onlyIfStale: false,
      repository: _FakeRepo(),
    );
    expect(report?.ok, isTrue);

    // النسخة بقت جديدة، فالمؤقت مش هيرجع يضرب السيرفر كل دقيقة.
    expect(
      await MasterDataWarmup.runForLastSession(repository: _FakeRepo()),
      isNull,
    );
  });
}
