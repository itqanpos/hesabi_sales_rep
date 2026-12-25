// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test --update-goldens test/manual/pos_price_edit_manual.dart
//
// بيرندر سطر السلة في نقطة البيع بالودجت الحقيقية (PosCartLineTile) على 390،
// في التلات حالات اللي شكوى محمد 25/12 بتتكلم عنها:
//   1) سطر عادي: السعر داخل الحدود ومفيش تعديل جاري.
//   2) وقت التعديل: الخانة عليها تركيز، وسطر الحدود («أقل سعر 28 وأعلى سعر
//      36») ظاهر تحت اسم الصنف.
//   3) سعر مرفوض: «20» أقل من الحد الأدنى، فالرسالة الحمراء ظاهرة والخانة
//      رجعت لسعر السطر.
//   4) صنف ملوش حدود سعر: الخانة مقفولة.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_cart_line_tile.dart';

Future<void> _loadFonts() async {
  final FontLoader loader = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final ByteData data = await rootBundle.load(path);
    loader.addFont(Future<ByteData>.value(data));
  }
  await loader.load();

  final Uint8List iconBytes = File(
    '/tmp/sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ).readAsBytesSync();
  final FontLoader icons = FontLoader('MaterialIcons');
  icons.addFont(Future<ByteData>.value(ByteData.view(iconBytes.buffer)));
  await icons.load();
}

PosCartLine _line({double? minPrice = 28, double? maxPrice = 36}) => PosCartLine(
      productId: 'p1',
      productName: 'أرز مصري 1 كجم',
      unitId: 'u1',
      unitName: 'كجم',
      quantity: 2,
      unitPrice: 30,
      minPrice: minPrice,
      maxPrice: maxPrice,
      cataloguePrice: 30,
    );

class _Harness extends StatefulWidget {
  const _Harness({super.key, required this.line});

  final PosCartLine line;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  late PosCartLine line = widget.line;
  final List<String> messages = <String>[];
  final GlobalKey<ScaffoldMessengerState> messenger =
      GlobalKey<ScaffoldMessengerState>();

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ScaffoldMessenger(
        key: messenger,
        child: Scaffold(
        backgroundColor: const Color(0xFFFAFAFA),
        body: Padding(
          padding: const EdgeInsets.all(8),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: PosCartLineTile(
              line: line,
              onMessage: (String m) {
                messages.add(m);
                messenger.currentState
                  ?..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(
                    content: Text(m, style: const TextStyle(fontSize: 12)),
                    duration: const Duration(minutes: 5),
                  ));
              },
              onQuantityChanged: (double q) {
                setState(() => line = line.copyWith(quantity: q));
                return line.quantity;
              },
              onPriceChanged: (double p) {
                setState(() => line = line.copyWith(unitPrice: p));
              },
              onRemove: () {},
            ),
          ),
        ),
        ),
      ),
    );
  }
}

Future<void> _capture(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('/downloads/$name'),
  );
}

void main() {
  testWidgets('render the cart line price edit states', (
    WidgetTester tester,
  ) async {
    await _loadFonts();
    tester.view.physicalSize = const Size(390 * 3, 120 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    // 1) سطر عادي.
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Cairo'),
      debugShowCheckedModeBanner: false,
      home: _Harness(line: _line()),
    ));
    await _capture(tester, 'pos-price-1-normal.png');

    // 2) وقت التعديل: الخانة عليها تركيز + سطر الحدود.
    await tester.tap(find.byType(TextField).at(1));
    await _capture(tester, 'pos-price-2-editing.png');

    // 3) سعر مرفوض: 20 أقل من الحد الأدنى 28.
    await tester.enterText(find.byType(TextField).at(1), '20');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _capture(tester, 'pos-price-3-refused.png');

    // 4) صنف ملوش حدود سعر: الخانة مقفولة.
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Cairo'),
      debugShowCheckedModeBanner: false,
      home: _Harness(
        key: const ValueKey<String>('locked'),
        line: _line(minPrice: null, maxPrice: null),
      ),
    ));
    await tester.tap(find.byType(TextField).at(1), warnIfMissed: false);
    await _capture(tester, 'pos-price-4-locked.png');
  });
}
