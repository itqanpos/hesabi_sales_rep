// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test --update-goldens test/manual/custody_products_render_manual.dart
// بيرندر تبويب العهدة بعد ما «منتجاتي» بقى صفحة جوه التبويب، 390×844.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/features/custody/domain/entities/custody_dashboard.dart';
import 'package:hesabi_sales_rep/features/custody/domain/entities/custody_ledger_entry.dart';
import 'package:hesabi_sales_rep/features/custody/domain/entities/stock_request.dart';
import 'package:hesabi_sales_rep/features/custody/presentation/pages/my_custody_page.dart';
import 'package:hesabi_sales_rep/features/custody/presentation/providers/custody_providers.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/shifts/domain/shift_models.dart';
import 'package:hesabi_sales_rep/features/shifts/presentation/shift_providers.dart';

const String _company = 'c1';
const String _branch = 'b1';

Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String name in <String>['Cairo-Regular.ttf', 'Cairo-Bold.ttf']) {
    final File file = File('assets/fonts/$name');
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
  }
  await cairo.load();

  final File icons = File(
    '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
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

PosProduct _p({
  required String id,
  required String name,
  required String unit,
  required double price,
  required double qty,
  String? barcode,
  String? sku,
  int extraUnits = 0,
}) =>
    PosProduct(
      id: id,
      name: name,
      defaultUnitId: 'u-$id',
      defaultUnitName: unit,
      defaultPrice: price,
      barcode: barcode,
      sku: sku,
      stockQty: qty,
      extraUnits: <PosProductUnit>[
        for (int i = 0; i < extraUnits; i++)
          PosProductUnit(
            unitId: 'u-$id-$i',
            unitName: 'كرتونة',
            conversionFactor: 12,
            sellingPrice: price * 12,
          ),
      ],
      catalogueSource: 'custody',
    );

final List<PosProduct> _products = <PosProduct>[
  _p(
    id: 'p1',
    name: 'أرز مصري فاخر 1 كجم',
    unit: 'كجم',
    price: 34.50,
    qty: 48,
    barcode: '6221000100001',
    sku: 'RICE-1',
    extraUnits: 1,
  ),
  _p(
    id: 'p2',
    name: 'زيت عافية عباد الشمس 1 لتر',
    unit: 'لتر',
    price: 92.00,
    qty: 24,
    barcode: '6221000100002',
    sku: 'OIL-1',
  ),
  _p(
    id: 'p3',
    name: 'سكر ناعم 1 كجم',
    unit: 'كجم',
    price: 41.75,
    qty: 60,
    barcode: '6221000100003',
  ),
  _p(
    id: 'p4',
    name: 'شاي العروسة 250 جم',
    unit: 'علبة',
    price: 78.00,
    qty: 12,
    barcode: '6221000100004',
  ),
  _p(
    id: 'p5',
    name: 'مكرونة إيطالية 400 جم',
    unit: 'كيس',
    price: 19.25,
    qty: 36,
    sku: 'PASTA-400',
  ),
];

CachedResult<List<PosProduct>> _catalogue() => CachedResult<List<PosProduct>>(
      data: _products,
      savedAt: DateTime(2026, 12, 14, 20, 5),
      fromCache: false,
    );

CachedResult<CustodyDashboard?> _dashboard() => CachedResult<CustodyDashboard?>(
      data: CustodyDashboard(
        salesRepId: 'r1',
        companyId: _company,
        repType: 'custody',
        treasuryId: 't1',
        warehouseId: 'w1',
        cashBalance: 1240.50,
        totalStockQty: 180,
        distinctProducts: 5,
      ),
      savedAt: DateTime(2026, 12, 14, 20, 5),
      fromCache: false,
    );

Widget _app() => ProviderScope(
      overrides: <Override>[
        ownCustodyDashboardProvider(_company)
            .overrideWith((Ref ref) async => _dashboard()),
        ownProductsProvider((companyId: _company, branchId: _branch))
            .overrideWith((Ref ref) async => _catalogue()),
        currentShiftProvider(_company)
            .overrideWith((Ref ref) async => CachedResult<Shift?>(
                  data: null,
                  savedAt: DateTime(2026, 12, 14, 20, 5),
                  fromCache: false,
                )),
        myStockRequestsProvider(_company)
            .overrideWith((Ref ref) async => CachedResult<List<StockRequest>>(
                  data: const <StockRequest>[],
                  savedAt: DateTime(2026, 12, 14, 20, 5),
                  fromCache: false,
                )),
        ownCustodyLedgerProvider(_company)
            .overrideWith((Ref ref) async =>
                CachedResult<List<CustodyLedgerEntry>>(
                  data: const <CustodyLedgerEntry>[],
                  savedAt: DateTime(2026, 12, 14, 20, 5),
                  fromCache: false,
                )),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _cairoTheme(),
        locale: const Locale('ar', 'EG'),
        supportedLocales: const <Locale>[Locale('ar', 'EG'), Locale('en', 'US')],
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const MyCustodyPage(companyId: _company, branchId: _branch),
      ),
    );

void main() {
  setUpAll(_loadFonts);

  testWidgets('render custody products tab', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/rep-custody-products-390x844.png'),
    );

    // بحث بالكود: السطر بيفضل واحد.
    await tester.enterText(find.byType(TextField).first, 'OIL-1');
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/rep-custody-products-search-390x844.png'),
    );
  });

  testWidgets('render custody cash tab', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('الخزنة والحركات'));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/rep-custody-cash-390x844.png'),
    );
  });
}
