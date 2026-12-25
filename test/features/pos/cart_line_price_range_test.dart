// test/features/pos/cart_line_price_range_test.dart
//
// شكوى محمد 25/12/2026: «الأسعار مش بتتعدل في حسب الأدنى والأعلى في المندوب».
//
// السبب: خانة السعر كانت بتتفحص مع **كل حرف**. أول رقم بيتكتب في سعر جديد
// (مثلاً «2» في طريق «29») بيكون تحت الحد الأدنى، فالخانة كانت بترجّع السعر
// القديم على طول — يعني كتابة سعر جديد كانت مستحيلة، والرسالة نفسها مكانت
// بتتعرض في أي مكان.
//
// السلوك الجديد زي حسابي بالحرف: الخانة بتتحدد كلها لما تاخد التركيز،
// والقرار بيتاخد عند «تم» أو الخروج من الخانة، والسعر اللي برّه الحدود
// بيترفض برسالة فيها الحد نفسه.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_cart_line_tile.dart';

PosCartLine _line({
  double price = 30,
  double? minPrice = 28,
  double? maxPrice = 36,
}) =>
    PosCartLine(
      productId: 'p1',
      productName: 'أرز مصري',
      unitId: 'u1',
      unitName: 'كيس',
      quantity: 2,
      unitPrice: price,
      minPrice: minPrice,
      maxPrice: maxPrice,
      cataloguePrice: price,
    );

class _Harness extends StatefulWidget {
  const _Harness({required this.line});

  final PosCartLine line;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  late PosCartLine line = widget.line;
  final List<double> prices = <double>[];
  final List<String> messages = <String>[];

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: PosCartLineTile(
          line: line,
          onMessage: messages.add,
          onQuantityChanged: (double q) {
            setState(() => line = line.copyWith(quantity: q));
            return line.quantity;
          },
          onPriceChanged: (double p) {
            prices.add(p);
            setState(() => line = line.copyWith(unitPrice: p));
          },
          onRemove: () {},
        ),
      ),
    );
  }
}

Finder get _priceField => find.byType(TextField).at(1);

String _priceText(WidgetTester tester) =>
    tester.widget<TextField>(_priceField).controller!.text;

void main() {
  testWidgets('سعر جديد داخل الحدود بيتطبق لما المندوب يخلص كتابة',
      (WidgetTester tester) async {
    await tester.pumpWidget(_Harness(line: _line()));
    await tester.pumpAndSettle();

    await tester.enterText(_priceField, '33');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final _HarnessState state = tester.state<_HarnessState>(find.byType(_Harness));
    expect(state.prices, <double>[33],
        reason: 'السعر داخل الحدود لازم يتطبق');
    expect(state.line.unitPrice, 33);
    expect(state.messages, isEmpty, reason: 'مفيش رفض لسعر مسموح');
  });

  testWidgets('الكتابة حرف بحرف ما بترجّعش الخانة (الباج الأصلي)',
      (WidgetTester tester) async {
    await tester.pumpWidget(_Harness(line: _line()));
    await tester.pumpAndSettle();

    // «2» لوحدها أقل من الحد الأدنى (28) — زمان الخانة كانت بترجع لـ30.00
    // هنا على طول، فالمندوب ما كانش يقدر يكمّل «29».
    await tester.enterText(_priceField, '2');
    await tester.pumpAndSettle();
    expect(_priceText(tester), '2',
        reason: 'الخانة بتسيب اللي بيكتبه لحد ما يخلص');

    await tester.enterText(_priceField, '29');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final _HarnessState state = tester.state<_HarnessState>(find.byType(_Harness));
    expect(state.line.unitPrice, 29);
  });

  testWidgets('سعر تحت الحد الأدنى بيترفض برسالة فيها الحد',
      (WidgetTester tester) async {
    await tester.pumpWidget(_Harness(line: _line()));
    await tester.pumpAndSettle();

    await tester.enterText(_priceField, '20');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final _HarnessState state = tester.state<_HarnessState>(find.byType(_Harness));
    expect(state.prices, isEmpty, reason: 'سعر تحت الحد ما يتطبقش');
    expect(state.line.unitPrice, 30, reason: 'السطر بيفضل على سعره');
    expect(_priceText(tester), '30.00', reason: 'الخانة بترجع لسعر السطر');
    expect(state.messages, hasLength(1));
    expect(state.messages.single, contains('28'),
        reason: 'الرسالة بتقول الحد الأدنى نفسه');
  });

  testWidgets('سعر فوق الحد الأعلى بيترفض برسالة فيها الحد',
      (WidgetTester tester) async {
    await tester.pumpWidget(_Harness(line: _line()));
    await tester.pumpAndSettle();

    await tester.enterText(_priceField, '40');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final _HarnessState state = tester.state<_HarnessState>(find.byType(_Harness));
    expect(state.prices, isEmpty);
    expect(state.line.unitPrice, 30);
    expect(state.messages.single, contains('36'));
  });

  testWidgets('الخروج من الخانة بيثبّت السعر زي زر «تم»',
      (WidgetTester tester) async {
    await tester.pumpWidget(_Harness(line: _line()));
    await tester.pumpAndSettle();

    await tester.enterText(_priceField, '31');
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    final _HarnessState state = tester.state<_HarnessState>(find.byType(_Harness));
    expect(state.line.unitPrice, 31);
  });

  testWidgets('حدود السعر بتظهر وقت التعديل',
      (WidgetTester tester) async {
    await tester.pumpWidget(_Harness(line: _line()));
    await tester.pumpAndSettle();

    expect(find.textContaining('أقل سعر'), findsNothing,
        reason: 'الحدود مش بتزحم السطر وهي مش مستخدمة');

    await tester.tap(_priceField, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.textContaining('أقل سعر 28'), findsOneWidget);
    expect(find.textContaining('أعلى سعر 36'), findsOneWidget);
  });

  testWidgets('صنف ملوش حدود سعر: الخانة مقفولة واللمسة بتقول السبب',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _Harness(line: _line(minPrice: null, maxPrice: null)),
    );
    await tester.pumpAndSettle();

    final TextField field = tester.widget<TextField>(_priceField);
    expect(field.readOnly, isTrue, reason: 'السعر بيتعدل من شاشة الصنف');

    await tester.tap(_priceField, warnIfMissed: false);
    await tester.pumpAndSettle();

    final _HarnessState state = tester.state<_HarnessState>(find.byType(_Harness));
    expect(state.messages.single, contains('شاشة الصنف'));
    expect(state.line.unitPrice, 30);
  });
}
