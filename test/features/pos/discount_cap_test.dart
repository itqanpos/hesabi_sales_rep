// سقف الخصم بقى من إعدادات الشركة (`max_discount_percent`) بدل 50% مثبتة
// في الكود. لو الإعداد مش موجود بنرجع 50%.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/presentation/state/pos_cart_state.dart';
import 'package:hesabi_sales_rep/features/sales/data/invoice_settings_repository.dart';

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

  test('من غير إعدادات: السقف 50% زي الأول', () {
    expect(cart.maxDiscountPercent, 50);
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

  test('إعداد الشركة 100% بيرفع السقف لسعر السلة', () {
    cart.maxDiscountPercent = 100;
    expect(cart.discountCap, 32);
    expect(cart.setDiscount(1000), 32);
  });

  test('إعداد الشركة 20% بيقص الخصم عند 6.40', () {
    cart.maxDiscountPercent = 20;
    expect(cart.setDiscount(1000), closeTo(6.4, 0.001));
  });

  test('إعداد خارج المدى بيتحصر في 0..100', () {
    cart.maxDiscountPercent = 500;
    expect(cart.maxDiscountPercent, 100);
    cart.maxDiscountPercent = -10;
    expect(cart.maxDiscountPercent, 0);
    expect(cart.setDiscount(5), 0);
  });

  group('قراءة max_discount_percent من صف الإعدادات', () {
    test('بتقرا الرقم', () {
      final InvoiceSettings s = InvoiceSettings.fromJson(
        <String, dynamic>{'max_discount_percent': 100},
      );
      expect(s.maxDiscountPercent, 100);
    });

    test('بترجع 50 لو الحقل مش موجود أو مش رقم', () {
      expect(
        InvoiceSettings.fromJson(<String, dynamic>{}).maxDiscountPercent,
        50,
      );
      expect(
        InvoiceSettings.fromJson(<String, dynamic>{'max_discount_percent': 'خدعة'})
            .maxDiscountPercent,
        50,
      );
    });

    test('بتحصر القيم الشاذة', () {
      expect(
        InvoiceSettings.fromJson(<String, dynamic>{'max_discount_percent': 250})
            .maxDiscountPercent,
        100,
      );
      expect(
        InvoiceSettings.fromJson(<String, dynamic>{'max_discount_percent': -5})
            .maxDiscountPercent,
        0,
      );
    });
  });
}
