// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test --update-goldens test/manual/stock_request_quantity_manual.dart
// بيرندر شاشة «طلب بضاعة» بعد ما «+ أضف» بقى خانة كمية تتكتب بالإيد، 390×844.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/features/custody/domain/entities/stock_item.dart';
import 'package:hesabi_sales_rep/features/custody/presentation/pages/stock_request_page.dart';
import 'package:hesabi_sales_rep/features/custody/presentation/providers/custody_providers.dart';

Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String name in <String>['Cairo-Regular.ttf', 'Cairo-Bold.ttf']) {
    final File file = File('/tmp/h/assets/fonts/$name');
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
  }
  await cairo.load();

  final File icons = File(
    '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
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

CachedResult<List<WarehouseStockItem>> _stock() =>
    CachedResult<List<WarehouseStockItem>>(
      data: const <WarehouseStockItem>[
        WarehouseStockItem(
          productId: 'p1',
          productName: 'أرز مصري 1 كجم',
          barcode: '6221000100001',
          sku: 'RICE-1',
          unitName: 'كجم',
          quantityOnHand: 12,
        ),
        WarehouseStockItem(
          productId: 'p2',
          productName: 'زيت عافية 1 لتر',
          unitName: 'لتر',
          quantityOnHand: 8,
        ),
        WarehouseStockItem(
          productId: 'p3',
          productName: 'سكر ناعم 1 كجم',
          unitName: 'كجم',
          quantityOnHand: 24,
        ),
      ],
      savedAt: DateTime.utc(2026, 12, 14),
      fromCache: false,
    );

void main() {
  setUpAll(_loadFonts);

  testWidgets('render stock request quantity field', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          mainWarehouseStockForRepProvider('c1')
              .overrideWith((Ref ref) async => _stock()),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: _cairoTheme(),
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar')],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const StockRequestPage(companyId: 'c1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '/downloads/rep-stock-request-empty-390x844.png',
      ),
    );

    final Finder fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '5');
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(2), '3');
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '/downloads/rep-stock-request-filled-390x844.png',
      ),
    );
  });
}
