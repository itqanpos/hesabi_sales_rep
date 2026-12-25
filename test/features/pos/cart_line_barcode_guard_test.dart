// test/features/pos/cart_line_barcode_guard_test.dart
//
// QA على build 542: بعد إضافة صنف من الكتالوج التركيز بيروح لخانة الكمية (زي
// ما محمد طلب)، فالمسحة اللي بعدها بتتكتب في الكمية: السطر بقى كمية 44
// وإجمالي 1408 من مسحة واحدة.
//
// الحل: كل خانة نص في الشاشة بتعرف تفرّق المسحة (أرقام بس، 8+). لو مسحة
// وقعت في الكمية أو السعر، الخانة بترجع لقيمتها والأرقام بتتبعت لخانة البحث
// اللي مكانها الحقيقي. الاختبارات دي بتقفل الباب ده.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_cart_line_tile.dart';

const String _barcode = '6221031040115';

// حدود سعر مسجّلة: الصنف اللي مله حدود سعره خانته مقفولة (زي حسابي)،
// والمسحة بتقع على خانة سعر مفتوحة بس — فالسطر هنا لازم يكون له حدود.
PosCartLine _line({double quantity = 2, double price = 32}) => PosCartLine(
      productId: 'p1',
      productName: 'أرز',
      unitId: 'u1',
      unitName: 'كيس',
      quantity: quantity,
      unitPrice: price,
      minPrice: 30,
      maxPrice: 40,
      cataloguePrice: price,
    );

class _Harness extends StatefulWidget {
  const _Harness();

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  late PosCartLine line = _line();
  final ValueNotifier<bool> scannerMode = ValueNotifier<bool>(false);
  final List<String> forwarded = <String>[];
  int quantityCalls = 0;
  int priceCalls = 0;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: PosCartLineTile(
          line: line,
          scannerMode: scannerMode,
          onBarcodeScanned: forwarded.add,
          onQuantityChanged: (double q) {
            quantityCalls++;
            setState(() => line = line.copyWith(quantity: q));
            return line.quantity;
          },
          onPriceChanged: (double p) {
            priceCalls++;
            setState(() => line = line.copyWith(unitPrice: p));
          },
          onRemove: () {},
        ),
      ),
    );
  }
}

void main() {
  testWidgets('مسحة في خانة الكمية: السطر ما بيتغيرش والأرقام بتروح للبحث',
      (WidgetTester tester) async {
    await tester.pumpWidget(const _Harness());
    await tester.pumpAndSettle();

    final Finder qtyField = find.byType(TextField).first;
    await tester.enterText(qtyField, _barcode);
    await tester.pumpAndSettle();

    final _HarnessState state = tester.state<_HarnessState>(find.byType(_Harness));
    expect(state.forwarded, <String>[_barcode],
        reason: 'الأرقام لازم تتبعت لخانة البحث');
    expect(state.line.quantity, 2,
        reason: 'كمية السطر ما تتغيرش بمسحة باركود');
    expect(state.quantityCalls, 0,
        reason: 'ما ينفعش ندّي الكمية 13 رقم ككمية');

    final TextField field = tester.widget<TextField>(qtyField);
    expect(field.controller!.text, '2',
        reason: 'الخانة بترجع لقيمتها عشان الكاشير يشوف الكمية الصح');
  });

  testWidgets('مسحة في خانة السعر: السعر ما بيتغيرش والأرقام بتروح للبحث',
      (WidgetTester tester) async {
    await tester.pumpWidget(const _Harness());
    await tester.pumpAndSettle();

    final Finder priceField = find.byType(TextField).at(1);
    await tester.enterText(priceField, _barcode);
    await tester.pumpAndSettle();

    final _HarnessState state = tester.state<_HarnessState>(find.byType(_Harness));
    expect(state.forwarded, <String>[_barcode]);
    expect(state.line.unitPrice, 32);
    expect(state.priceCalls, 0);
  });

  testWidgets('مسحة شغالة: الخانة بترفض كل حرف والأرقام بتتبعت',
      (WidgetTester tester) async {
    await tester.pumpWidget(const _Harness());
    await tester.pumpAndSettle();

    final _HarnessState state =
        tester.state<_HarnessState>(find.byType(_Harness));
    // الالتقاط من فوق الشاشة عرف إن مسحة شغالة: الخانة بترفض أي إدخال.
    state.scannerMode.value = true;
    await tester.pump();

    final Finder qtyField = find.byType(TextField).first;
    await tester.enterText(qtyField, '26');
    await tester.pump();

    expect(state.forwarded, <String>['6'],
        reason: 'الحرف الجديد بس، مش القيمة كلها');
    expect(state.line.quantity, 2,
        reason: 'الأرقام اللي بتتسرّب أثناء المسحة ما تتراكمش في الكمية');
    expect(tester.widget<TextField>(qtyField).controller!.text, '2');
  });

  testWidgets('رقم قصير في الكمية بيتعامل ككمية عادية مش باركود',
      (WidgetTester tester) async {
    await tester.pumpWidget(const _Harness());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '44');
    await tester.pumpAndSettle();

    final _HarnessState state = tester.state<_HarnessState>(find.byType(_Harness));
    expect(state.forwarded, isEmpty,
        reason: 'الكتابة العادية في الكمية لازم تفضل شغالة');
    expect(state.line.quantity, 44);
  });
}
