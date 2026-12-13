// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test --update-goldens test/manual/catalogue_issues_dialog_manual.dart
//
// The rep app ships no Cairo font, so the harness registers Cairo and renders
// under a Cairo theme; the widget is the shipped CatalogueIssuesDialog.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/features/pos/domain/cart_catalogue_guard.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/catalogue_issues_dialog.dart';

const String _cairoDir = 'assets/fonts';

Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String name in <String>['Cairo-Regular.ttf', 'Cairo-Bold.ttf']) {
    final File file = File('$_cairoDir/$name');
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
    );
  }
  await cairo.load();

  final File icons = File(
    '${Platform.environment['HOME']}/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
    );
    await materialIcons.load();
  }
}

ThemeData _cairoTheme() {
  final ThemeData base = AppTheme.light;
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Cairo'),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Cairo'),
  );
}

const List<CartCatalogueIssue> _issues = <CartCatalogueIssue>[
  CartCatalogueIssue(
    productName: 'شيبسي عائلي',
    kind: CartCatalogueIssueKind.notInCatalogue,
    message: '«شيبسي عائلي» مش في عهدتك. حدّث الأصناف وشيله من الفاتورة.',
  ),
  CartCatalogueIssue(
    productName: 'جبنة رومي كيلو',
    kind: CartCatalogueIssueKind.overStock,
    message: 'المتاح من «جبنة رومي كيلو» في عهدتك 4 والمطلوب 6.',
  ),
];

Widget _app(Widget child) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: _cairoTheme(),
    locale: const Locale('ar'),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F7F7),
        body: Center(child: child),
      ),
    ),
  );
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('Catalogue issues dialog — blocking the payment',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 900);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(const CatalogueIssuesDialog(issues: _issues)),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/rep_pos_catalogue_issues.png'),
    );
  });
}
