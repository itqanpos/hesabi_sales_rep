// test/features/pos/draft_cart_store_test.dart
//
// السلة اللي المندوب لسه شغال عليها كانت في ذاكرة شاشة البيع: أي خروج منها
// (تاب تانية، رجوع، قفل التطبيق) كان بيمسحها. الاختبارات دي بتثبّت إنها بتتحفظ
// على الجهاز، بترجع زي ما هي بالحرف، ومش بتتسرّب بين شركتين.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/features/pos/data/draft_cart_store.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/state/pos_cart_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<DraftCartStore> store({
    String companyId = 'company-a',
    String branchId = 'branch-1',
  }) async => DraftCartStore(
        SnapshotCache(await SharedPreferences.getInstance()),
        companyId: companyId,
        branchId: branchId,
      );

  const PosCartState draft = PosCartState(
    lines: <PosCartLine>[
      PosCartLine(
        productId: 'p1',
        productName: 'أرز مصري 1 كجم',
        unitId: 'u1',
        unitName: 'كيس',
        quantity: 3,
        unitPrice: 32,
        minPrice: 30,
        maxPrice: 35,
        unitCost: 27,
        availableStock: 10,
        conversionFactor: 1,
      ),
      PosCartLine(
        productId: 'p2',
        productName: 'سكر 1 كجم',
        unitId: 'u2',
        unitName: 'كرتونة',
        quantity: 1,
        unitPrice: 38,
        availableStock: 24,
        conversionFactor: 12,
      ),
    ],
    customer: PosCustomer(
      id: 'c1',
      name: 'أحمد محمود السيد',
      phone: '01000000000',
      balance: 120.5,
    ),
    discount: 5,
  );

  test('السلة ترجع زي ما هي بعد ما الشاشة تتقفل وتفتح', () async {
    expect(await (await store()).load(), isNull);

    await (await store()).save(draft);

    // شاشة بيع جديدة على نفس الجهاز: متجر جديد فوق نفس التخزين.
    final PosCartState? loaded = await (await store()).load();
    expect(loaded, isNotNull);
    expect(loaded!.lines.length, 2);
    expect(loaded.lines.first.productId, 'p1');
    expect(loaded.lines.first.quantity, 3);
    expect(loaded.lines.first.unitPrice, 32);
    expect(loaded.lines.first.unitCost, 27);
    expect(loaded.lines.first.availableStock, 10);
    expect(loaded.lines.last.conversionFactor, 12);
    expect(loaded.customer?.id, 'c1');
    expect(loaded.customer?.balance, 120.5);
    expect(loaded.discount, 5);
    expect(loaded.total, draft.total);
  });

  test('سلة شركة تانية ما بتظهرش على نفس الفرع', () async {
    await (await store(companyId: 'company-a')).save(draft);

    expect(await (await store(companyId: 'company-b')).load(), isNull);
  });

  test('سلة فرع تاني ما بتظهرش على نفس الشركة', () async {
    await (await store(branchId: 'branch-1')).save(draft);

    expect(await (await store(branchId: 'branch-2')).load(), isNull);
  });

  test('السلة الفاضية بتتمسح من الجهاز', () async {
    await (await store()).save(draft);
    await (await store()).clear();

    expect(await (await store()).load(), isNull);
  });

  test('محفوظ تالف ما بيكسرش الشاشة', () async {
    final SnapshotCache cache = SnapshotCache(
      await SharedPreferences.getInstance(),
    );
    await cache.write(
      DraftCartStore.keyFor(companyId: 'company-a', branchId: 'branch-1'),
      <String, Object?>{'lines': 'مش ليستة'},
    );

    final DraftCartStore broken = DraftCartStore(
      cache,
      companyId: 'company-a',
      branchId: 'branch-1',
    );
    expect(await broken.load(), isNull);
    // والنسخة التالفة اتشالت، فالشاشة ما تحاولش تقراها تاني.
    expect(await cache.read(broken.key), isNull);
  });
}
