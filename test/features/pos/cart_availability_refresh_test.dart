// test/features/pos/cart_availability_refresh_test.dart
//
// «المتاح» على سطر السلة لازم يتحرك لما الكتالوج يتقرا تاني بعد حركة مخزون من
// برّه الشاشة — وإلا المندوب يفضل شايف رقم قديم ويقدر يبيع أكتر من اللي في
// عهدته فعلاً.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/state/pos_cart_state.dart';

void main() {
  PosCartLine line(String productId, {double? availableStock}) => PosCartLine(
        productId: productId,
        productName: 'صنف $productId',
        unitId: 'u1',
        unitName: 'قطعة',
        quantity: 2,
        unitPrice: 10,
        availableStock: availableStock,
        conversionFactor: 1,
      );

  test('المتاح الجديد بيوصل لسطر السلة من غير ما الكمية والسعر يتلمسوا',
      () {
    final PosCartController cart = PosCartController()
      ..restore(PosCartState(lines: <PosCartLine>[line('p1', availableStock: 10)]));

    cart.refreshAvailability(<String, double>{'p1': 4});

    final PosCartLine updated = cart.state.lines.single;
    expect(updated.availableStock, 4);
    expect(updated.quantity, 2);
    expect(updated.unitPrice, 10);
  });

  test('الصنف اللي خلص من الكتالوج بياخد صفر مش الرقم القديم', () {
    final PosCartController cart = PosCartController()
      ..restore(PosCartState(lines: <PosCartLine>[line('p1', availableStock: 10)]));

    cart.refreshAvailability(<String, double>{});

    expect(cart.state.lines.single.availableStock, 0);
  });

  test('السطر اللي متاحه زي ما هو ما بيعملش تعديل في السلة', () {
    final PosCartController cart = PosCartController()
      ..restore(PosCartState(lines: <PosCartLine>[line('p1', availableStock: 7)]));
    final PosCartState before = cart.state;

    cart.refreshAvailability(<String, double>{'p1': 7});

    // نفس اللقطة بالحرف: مفيش setState ولا إعادة بناء من غير داعي.
    expect(identical(cart.state, before), isTrue);
  });

  test('السلة الفاضية ما بتتأثرش بالكتالوج', () {
    final PosCartController cart = PosCartController();

    cart.refreshAvailability(<String, double>{'p1': 3});

    expect(cart.state.isEmpty, isTrue);
  });
}
