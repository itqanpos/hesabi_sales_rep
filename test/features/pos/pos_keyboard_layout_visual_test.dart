// test/features/pos/pos_keyboard_layout_visual_test.dart
//
// نقطة البيع والكيبور مفتوح: 390×844 و viewInsets.bottom = 336.
//
// السبب: الكيبور بياكل ثلث الشاشة والفوتر مثبّت فوقه، فالمنطقة اللي في النص
// بتفضل صغيرة. قبل الإصلاح النتائج كانت بتاخد نصيب من مساحة صغيرة، فالسلة
// كانت بتتزنق لصفر أو الصف يتقص.
//
// الاختبار بيرندر نفس التكوين الحقيقي: خانة البحث + المنطقة الوسطى + الفوتر.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/state/pos_cart_state.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_bottom_panel.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_middle_area.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_search_field.dart';

const Size _kSize = Size(390, 844);
const double _kKeyboard = 336;

PosCartLine _line(String id, String name, double qty, double price) =>
    PosCartLine(
      productId: id,
      productName: name,
      unitId: 'u1',
      unitName: 'كيس',
      quantity: qty,
      unitPrice: price,
    );

PosProduct _product(String id, String name, double price, double stock) =>
    PosProduct(
      id: id,
      name: name,
      defaultUnitId: 'u1',
      defaultUnitName: 'كيس',
      defaultPrice: price,
      stockQty: stock,
      extraUnits: const <PosProductUnit>[],
    );

final List<PosCartLine> _cart = <PosCartLine>[
  _line('p1', 'أرز بسمتي', 2, 38.50),
  _line('p2', 'لبن كامل الدسم 1 لتر', 3, 115.50),
];

final List<PosProduct> _results = <PosProduct>[
  _product('r1', 'أرز بسمتي', 42, 2),
  _product('r2', 'سمنة بلدي 1 كجم', 190, 7),
];

Widget _screen({
  required bool searching,
  required List<PosProduct> results,
  required List<PosCartLine> cart,
}) {
  final TextEditingController controller =
      TextEditingController(text: searching ? 'س' : '');
  // نفس إعداد الشاشة الحقيقية: الجسم مش بيتصغّر لوحده مع الكيبور.
  return Scaffold(
    resizeToAvoidBottomInset: false,
    body: Column(
      children: <Widget>[
        PosSearchField(controller: controller, onChanged: (_) {}),
        Expanded(
          child: PosMiddleArea(
            isSearching: searching,
            products: results,
            cartLines: cart,
            catalogueTitle: 'أصناف عهدتك',
            isCustodyCatalogue: true,
            onProductTap: (_) {},
            onQuantityChanged: (int i, double q) => q,
            onPriceChanged: (int i, double p) {},
            onRemove: (int i) {},
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: _kKeyboard),
          child: PosBottomPanel(
            cart: PosCartState(lines: cart),
            onDiscountChanged: (_) {},
            onClearTap: () {},
            onPayTap: () {},
          ),
        ),
      ],
    ),
  );
}

Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = _kSize;
  tester.view.devicePixelRatio = 1.0;
  tester.view.viewInsets = const FakeViewPadding(bottom: _kKeyboard);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, fontFamily: 'Cairo'),
    home: Directionality(textDirection: TextDirection.rtl, child: home),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    final FontLoader loader = FontLoader('Cairo');
    for (final String path in <String>[
      'assets/fonts/Cairo-Regular.ttf',
      'assets/fonts/Cairo-Bold.ttf',
    ]) {
      final Uint8List bytes = File(path).readAsBytesSync();
      loader.addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
    final String? flutterRoot = Platform.environment['FLUTTER_ROOT'];
    if (flutterRoot != null) {
      final File iconFont = File(
          '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
      if (iconFont.existsSync()) {
        final Uint8List iconBytes = iconFont.readAsBytesSync();
        final FontLoader iconLoader = FontLoader('MaterialIcons')
          ..addFont(Future<ByteData>.value(ByteData.view(iconBytes.buffer)));
        await iconLoader.load();
      }
    }
  });

  testWidgets('كيبور مفتوح + نتائج + سلة', (WidgetTester tester) async {
    await _pump(tester, _screen(searching: true, results: _results, cart: _cart));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_keyboard_results_390.png'),
    );
  });

  testWidgets('كيبور مفتوح + سلة بس', (WidgetTester tester) async {
    await _pump(
      tester,
      _screen(searching: false, results: const <PosProduct>[], cart: _cart),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_keyboard_cart_390.png'),
    );
  });

  testWidgets('السلة فيها صنفين لازم يبانوا', (WidgetTester tester) async {
    await _pump(tester, _screen(searching: true, results: _results, cart: _cart));
    expect(find.text('لبن كامل الدسم 1 لتر'), findsOneWidget);
  });

  testWidgets('كيبور مفتوح + بحث بصفر نتائج + سلة فيها صنفين',
      (WidgetTester tester) async {
    await _pump(
      tester,
      _screen(searching: true, results: const <PosProduct>[], cart: _cart),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_keyboard_zero_390.png'),
    );
  });
}
