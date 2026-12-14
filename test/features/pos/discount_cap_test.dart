import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/presentation/state/pos_cart_state.dart';

void main() {
  late PosCartController cart;

  setUp(() {
    cart = PosCartController();
    cart.addLine(
      productId: 'p1',
      productName: 'أرز',
      unitId: 'u1',
      unitName: 'كيلو',
      quantity: 1,
      unitPrice: 32,
    );
  });

  tearDown(() => cart.dispose());

  test('خصم 1000 على سلة 32 بيترجع مقصوص على 16 (50%)', () {
    expect(cart.discountCap, 16);
    expect(cart.setDiscount(1000), 16);
    expect(cart.value.discount, 16);
  });

  test('خصم تحت السقف بيتطبق زي ما هو', () {
    expect(cart.setDiscount(10), 10);
    expect(cart.value.discount, 10);
  });

  test('خصم سالب بيبقى صفر', () {
    expect(cart.setDiscount(-5), 0);
  });
}
