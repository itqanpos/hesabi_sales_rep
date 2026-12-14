// test/features/pos/pos_cart_stock_guard_test.dart
//
// حماية المتاح على كمية السطر: المتاح محفوظ بالوحدة الأساسية (قطعة)، والكمية
// على السطر بوحدة البيع (كرتونة). من غير ضرب معامل التحويل، 999999 كرتونة
// كانت بتعدّي على عهدة فيها 22 قطعة.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/presentation/state/pos_cart_state.dart';

void main() {
  late PosCartController cart;

  setUp(() => cart = PosCartController());
  tearDown(() => cart.dispose());

  /// كرتونة = 12 قطعة، والمتاح 22 قطعة.
  void addCarton({double quantity = 1}) => cart.addLine(
        productId: 'p1',
        productName: 'أرز',
        unitId: 'carton',
        unitName: 'كرتونة',
        quantity: quantity,
        unitPrice: 32,
        availableStock: 22,
        conversionFactor: 12,
      );

  test('الحد الأقصى للسطر = المتاح ÷ معامل التحويل', () {
    addCarton();
    expect(cart.value.lines.single.maxQuantity, closeTo(22 / 12, 0.0001));
  });

  test('كتابة 999999 كرتونة بترجع false والسطر مايتغيرش', () {
    addCarton();
    final bool ok = cart.updateQuantity(0, 999999);
    expect(ok, isFalse);
    expect(cart.value.lines.single.quantity, 1);
  });

  test('كتابة كمية جوّه المتاح بتتقبل', () {
    addCarton();
    expect(cart.updateQuantity(0, 1.5), isTrue); // 18 قطعة
    expect(cart.value.lines.single.quantity, 1.5);
  });

  test('إضافة كرتونة تانية على 22 قطعة بترجع false', () {
    addCarton(quantity: 1);
    final bool ok = cart.addLine(
      productId: 'p1',
      productName: 'أرز',
      unitId: 'carton',
      unitName: 'كرتونة',
      quantity: 1,
      unitPrice: 32,
      availableStock: 22,
      conversionFactor: 12,
    );
    // 2 كرتونة = 24 قطعة > 22.
    expect(ok, isFalse);
    expect(cart.value.lines.single.quantity, 1);
  });

  test('من غير متاح معروف مفيش منع', () {
    cart.addLine(
      productId: 'p2',
      productName: 'سكر',
      unitId: 'piece',
      unitName: 'قطعة',
      quantity: 1,
      unitPrice: 10,
    );
    expect(cart.updateQuantity(0, 999999), isTrue);
  });
}
