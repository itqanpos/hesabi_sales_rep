// test/held_cart_store_test.dart
//
// «تعليق الفاتورة» كان بيسيب السلة في ذاكرة الشاشة بس، فأي تنقّل أو قفل
// للتطبيق كان بيمسحها والمندوب يشوف «لا توجد سلة معلقة». الاختبارات دي بتثبّت
// إن السلة بتتحفظ على الجهاز، بترجع زي ما هي بالحرف، وبتتمسح لما تترجع.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/features/pos/data/held_cart_store.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/state/pos_cart_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<HeldCartStore> newStore() async =>
      HeldCartStore(SnapshotCache(await SharedPreferences.getInstance()));

  const PosCartState held = PosCartState(
    lines: <PosCartLine>[
      PosCartLine(
        productId: 'p1',
        productName: 'أرز مصري 1 كجم',
        unitId: 'u1',
        unitName: 'كيس',
        quantity: 2,
        unitPrice: 32,
        minPrice: 30,
        maxPrice: 35,
        availableStock: 10,
        conversionFactor: 1,
      ),
      PosCartLine(
        productId: 'p2',
        productName: 'سكر السكر 1 كجم',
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
    discount: 3,
  );

  test('السلة المعلقة بتفضل موجودة لما الشاشة تتقفل وتفتح', () async {
    expect(await (await newStore()).load(), isNull);

    await (await newStore()).save(held);

    // شاشة بيع جديدة على نفس الجهاز: متجر جديد فوق نفس التخزين.
    final PosCartState? loaded = await (await newStore()).load();
    expect(loaded, isNotNull);
    expect(loaded!.lines.length, 2);
    expect(loaded.lines.first.productId, 'p1');
    expect(loaded.lines.first.productName, 'أرز مصري 1 كجم');
    expect(loaded.lines.first.quantity, 2);
    expect(loaded.lines.first.unitPrice, 32);
    expect(loaded.lines.first.minPrice, 30);
    expect(loaded.lines.first.maxPrice, 35);
    expect(loaded.lines.first.availableStock, 10);
    expect(loaded.lines.last.conversionFactor, 12);
    expect(loaded.customer?.id, 'c1');
    expect(loaded.customer?.name, 'أحمد محمود السيد');
    expect(loaded.customer?.balance, 120.5);
    expect(loaded.discount, 3);
    expect(loaded.total, 99);
  });

  test('الاستعادة بتمسح النسخة من الجهاز', () async {
    await (await newStore()).save(held);
    await (await newStore()).clear();
    expect(await (await newStore()).load(), isNull);
  });

  test('محفوظ تالف ما بيكسرش الشاشة', () async {
    await (await newStore())
        .save(held); // نسخة سليمة الأول عشان المفتاح موجود
    final SnapshotCache cache = SnapshotCache(
      await SharedPreferences.getInstance(),
    );
    await cache.write(HeldCartStore.key, <String, Object?>{'lines': 'مش ليستة'});

    expect(await HeldCartStore(cache).load(), isNull);
  });
}
