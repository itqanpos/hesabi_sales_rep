// تحذير الحذف في سلة المندوب + التنبيه عند إضافة صنف موجود.
//
// (1) إدخال كمية صفر أو أقل في خانة الكمية مش بيمسح السطر بصمت — بيسأل
//     بنفس تأكيد الحذف بتاع زر X.
// (2) addLine بيرجّع true لما يدمج صنف موجود، وده اللي الشاشة بتبني عليه
//     التنبيه «الكمية بقت كام».

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/state/pos_cart_state.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_cart_line_tile.dart';

PosCartLine _line({double quantity = 2}) => PosCartLine(
      productId: 'p1',
      productName: 'بن اسبرسو 250 جم',
      unitId: 'u1',
      unitName: 'كيس',
      quantity: quantity,
      unitPrice: 165,
    );

void main() {
  group('PosCartController.addLine', () {
    test('الصنف الموجود بنفس الوحدة بيترجع merged والكمية بتتزاد', () {
      final PosCartController cart = PosCartController();
      expect(
        cart.addLine(
          productId: 'p1',
          productName: 'بن اسبرسو 250 جم',
          unitId: 'u1',
          unitName: 'كيس',
          quantity: 1,
          unitPrice: 165,
        ),
        isFalse,
      );
      final bool merged = cart.addLine(
        productId: 'p1',
        productName: 'بن اسبرسو 250 جم',
        unitId: 'u1',
        unitName: 'كيس',
        quantity: 1,
        unitPrice: 165,
      );
      expect(merged, isTrue);
      expect(cart.value.lines, hasLength(1));
      expect(cart.value.lines.first.quantity, 2);
    });

    test('نفس الصنف بوحدة تانية سطر جديد مش دمج', () {
      final PosCartController cart = PosCartController();
      cart.addLine(
        productId: 'p1',
        productName: 'بن اسبرسو 250 جم',
        unitId: 'u1',
        unitName: 'كيس',
        quantity: 1,
        unitPrice: 165,
      );
      final bool merged = cart.addLine(
        productId: 'p1',
        productName: 'بن اسبرسو 250 جم',
        unitId: 'u2',
        unitName: 'كرتونة',
        quantity: 1,
        unitPrice: 1900,
        conversionFactor: 12,
      );
      expect(merged, isFalse);
      expect(cart.value.lines, hasLength(2));
    });
  });

  testWidgets('كمية صفر في الخانة بتطلب تأكيد الحذف بدل ما تمسح السطر',
      (WidgetTester tester) async {
    int removals = 0;
    final List<double> applied = <double>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PosCartLineTile(
            line: _line(),
            onQuantityChanged: (double q) {
              applied.add(q);
              return q;
            },
            onPriceChanged: (double _) {},
            onRemove: () => removals++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Finder qtyField = find.byType(TextField).first;
    await tester.enterText(qtyField, '0');
    await tester.pumpAndSettle();

    expect(removals, 1, reason: 'الكمية صفر ما طلبتش تأكيد الحذف');
    expect(applied, isNot(contains(0.0)),
        reason: 'الكمية صفر عدّت للسلة — يعني السطر اتمسح بصمت');
    expect(find.text('2'), findsWidgets, reason: 'الخانة ما رجعتش للرقم القديم');
  });
}
