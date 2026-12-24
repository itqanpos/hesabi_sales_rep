// test/pos_unit_sheet_visual_test.dart
//
// معاينة شيت «اختر وحدة البيع» في نقطة بيع المندوب على ٣٩٠ بالثيم والخط
// الحقيقيين (Cairo). بتتولّد بأمر يدوي:
//   DESIGN_GOLDENS=1 flutter test test/pos_unit_sheet_visual_test.dart --update-goldens

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_unit_selector_sheet.dart';

ThemeData _theme() {
  final ThemeData base = AppTheme.light;
  return base.copyWith(textTheme: base.textTheme.apply(fontFamily: 'Cairo'));
}

final bool _enabled = Platform.environment['DESIGN_GOLDENS'] == '1';

const PosProduct _rice = PosProduct(
  id: 'p1',
  name: 'أرز مصري',
  defaultUnitId: 'u-kes',
  defaultUnitName: 'كيس',
  defaultPrice: 30,
  stockQty: 5,
  extraUnits: <PosProductUnit>[
    PosProductUnit(
      unitId: 'u-carton',
      unitName: 'كرتونة',
      conversionFactor: 12,
      sellingPrice: 340,
    ),
    PosProductUnit(
      unitId: 'u-shikara',
      unitName: 'شيكارة',
      conversionFactor: 24,
      sellingPrice: 660,
    ),
  ],
);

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

  testWidgets('شيت اختيار وحدة البيع — ٣٩٠', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const Scaffold(
        backgroundColor: AppColors.bg,
        body: Align(
          alignment: Alignment.bottomCenter,
          child: PosUnitSelectorSheet(product: _rice),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('manual/goldens/rep_pos_unit_sheet_390.png'),
    );
  }, skip: !_enabled);
}
