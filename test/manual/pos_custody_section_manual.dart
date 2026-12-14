// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test --update-goldens test/manual/pos_custody_section_manual.dart
//
// بيرندر قسم الأصناف في شاشة البيع بالودجتس الحقيقية (PosSectionLabel،
// PosSearchField، PosResultsList، CatalogueNoticeCard) على 390×844، في
// الحالتين اللي قرار محمد بيتكلم عنهم:
//   1) مندوب عنده عهدة: «أصناف عهدتك» وشارة «عهدة <رقم>».
//   2) مندوب بلا عهدة: «أصناف المخزن» وشارة «مخزن <رقم>»، وبيبيع من مخزن
//      الفرع مباشرة.
//
// الـharness بيركّب نفس الودجتس بنفس الترتيب اللي الصفحة بتركّبها بيهم، ومش
// بيعيد رسم الصفحة كلها (الصفحة بتفتح اتصال Supabase في initState).

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_product_filter.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_results_list.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_search_field.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_section_label.dart';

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
    '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ).readAsBytesSync();
  final FontLoader icons = FontLoader('MaterialIcons');
  icons.addFont(Future<ByteData>.value(ByteData.view(iconBytes.buffer)));
  await icons.load();
}

PosProduct _p(String name, String unit, double price, double qty, String source) =>
    PosProduct(
      id: name,
      name: name,
      defaultUnitId: 'u-$unit',
      defaultUnitName: unit,
      defaultPrice: price,
      stockQty: qty,
      extraUnits: const <PosProductUnit>[],
      catalogueSource: source,
    );

/// كتالوج عهدة المندوب (أرقام العهدة).
final List<PosProduct> _custodyCatalogue = <PosProduct>[
  _p('أرز مصري 1 كجم', 'كجم', 32, 12, 'custody'),
  _p('زيت عافية 1 لتر', 'لتر', 78.5, 6, 'custody'),
  _p('سكر ناعم 1 كجم', 'كجم', 28, 0, 'custody'),
];

/// كتالوج مخزن الفرع لمندوب بلا عهدة (أرقام المخزن، مختلفة تمامًا).
final List<PosProduct> _warehouseCatalogue = <PosProduct>[
  _p('أرز مصري 1 كجم', 'كجم', 32, 240, 'branch'),
  _p('زيت عافية 1 لتر', 'لتر', 78.5, 96, 'branch'),
  _p('سكر ناعم 1 كجم', 'كجم', 28, 150, 'branch'),
];

Widget _section({
  required String query,
  required List<PosProduct> all,
  required String? serverSource,
  required bool? hasCustody,
}) {
  final String? source = effectiveCatalogueSource(
    serverSource: serverSource,
    hasCustody: hasCustody,
  );
  final bool custody = isCustodyCatalogue(source);
  final List<PosProduct> results =
      catalogueSearchResults(query: query, all: all);

  return Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text('نقطة البيع', style: TextStyle(fontSize: 16)),
      ),
      body: Column(
        children: <Widget>[
          PosSearchField(
            controller: TextEditingController(text: query),
            onChanged: (_) {},
            onSubmitted: (_) {},
            onScannerTap: () {},
            onClear: () {},
          ),
          PosSectionLabel(
            text: custody ? 'أصناف عهدتك' : 'أصناف المخزن',
            icon: Icons.search,
            accent: true,
          ),
          Expanded(
            child: PosResultsList(
              products: results,
              onProductTap: (_) {},
              isCustody: custody,
            ),
          ),
        ],
      ),
    ),
  );
}

void main() {
  testWidgets('render the catalogue section for a custody and a warehouse rep', (
    WidgetTester tester,
  ) async {
    await _loadFonts();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    // 1) مندوب عنده عهدة: «أصناف عهدتك» + شارة «عهدة».
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Cairo'),
      debugShowCheckedModeBanner: false,
      home: _section(
        query: 'ا',
        all: _custodyCatalogue,
        serverSource: 'custody',
        hasCustody: true,
      ),
    ));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/pos-custody-rep-390x844.png'),
    );

    // 2) مندوب بلا عهدة: «أصناف المخزن» + شارة «مخزن»، بيبيع من مخزن الفرع.
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Cairo'),
      debugShowCheckedModeBanner: false,
      home: _section(
        query: 'ا',
        all: _warehouseCatalogue,
        serverSource: null,
        hasCustody: false,
      ),
    ));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/pos-warehouse-rep-390x844.png'),
    );
  });
}
