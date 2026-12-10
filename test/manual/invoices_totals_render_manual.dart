// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test --update-goldens test/manual/invoices_totals_render_manual.dart
//
// The rep app ships no Cairo font, so the harness registers Cairo and renders
// under a Cairo theme; the page, its widgets, colours and layout are the
// shipped ones. The invoices are handed to the page through its preview hook,
// so nothing here talks to Supabase.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';
import 'package:hesabi_sales_rep/features/sales/presentation/pages/sales_history_page.dart';

const String _cairoDir = '/tmp/h/assets/fonts';

SaleSummary _sale({
  required String id,
  required String invoice,
  required String customer,
  required double subtotal,
  double discount = 0,
  required double total,
  required double paid,
  required String paymentStatus,
  String status = 'confirmed',
  required int day,
  required int hour,
  required int minute,
}) {
  return SaleSummary(
    id: id,
    invoiceNumber: invoice,
    customerName: customer,
    saleDate: DateTime(2026, 12, day, hour, minute),
    subtotal: subtotal,
    discount: discount,
    total: total,
    paidAmount: paid,
    paymentStatus: paymentStatus,
    status: status,
    itemCount: 3,
  );
}

final List<SaleSummary> _today = <SaleSummary>[
  _sale(
    id: 's1',
    invoice: 'INV-1042',
    customer: 'أحمد محمود السيد',
    subtotal: 157.96,
    total: 157.96,
    paid: 157.96,
    paymentStatus: 'paid',
    day: 10,
    hour: 8,
    minute: 15,
  ),
  _sale(
    id: 's2',
    invoice: 'INV-1041',
    customer: 'منى عبد الرحمن',
    subtotal: 420,
    discount: 20,
    total: 400,
    paid: 250,
    paymentStatus: 'partial',
    day: 10,
    hour: 7,
    minute: 52,
  ),
  _sale(
    id: 's3',
    invoice: 'INV-1040',
    customer: 'عميل نقدي',
    subtotal: 78.50,
    total: 78.50,
    paid: 78.50,
    paymentStatus: 'paid',
    day: 10,
    hour: 7,
    minute: 30,
  ),
  _sale(
    id: 's4',
    invoice: 'INV-1039',
    customer: 'محمود فتحي',
    subtotal: 1250.75,
    total: 1250.75,
    paid: 0,
    paymentStatus: 'unpaid',
    day: 10,
    hour: 7,
    minute: 5,
  ),
  _sale(
    id: 's5',
    invoice: 'INV-1038',
    customer: 'سارة إبراهيم',
    subtotal: 300,
    total: 300,
    paid: 0,
    paymentStatus: 'unpaid',
    status: 'cancelled',
    day: 10,
    hour: 6,
    minute: 40,
  ),
  _sale(
    id: 's6',
    invoice: 'INV-1037',
    customer: 'خالد سمير',
    subtotal: 96.25,
    total: 96.25,
    paid: 96.25,
    paymentStatus: 'paid',
    day: 9,
    hour: 18,
    minute: 20,
  ),
];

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
    '${Platform.environment['HOME']}/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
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

Widget _app(List<SaleSummary> sales) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: _cairoTheme(),
    locale: const Locale('ar', 'EG'),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: SalesHistoryPage(
        companyId: 'preview-company',
        salesRepId: 'preview-rep',
        previewSales: sales,
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar', null);
    await _loadFonts();
  });

  testWidgets('Rep invoices page — totals over the day',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(_today));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/rep_invoices_totals.png'),
    );
  });

  testWidgets('Rep invoices page — narrow phone, list cut off at 100',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final List<SaleSummary> many = <SaleSummary>[
      for (int i = 0; i < 100; i++)
        _sale(
          id: 'x$i',
          invoice: 'INV-${2000 + i}',
          customer: i.isEven ? 'أحمد محمود السيد' : 'عميل نقدي',
          subtotal: 118.5,
          total: 118.5,
          paid: i % 3 == 0 ? 0 : 118.5,
          paymentStatus: i % 3 == 0 ? 'unpaid' : 'paid',
          day: 10,
          hour: 8,
          minute: 0,
        ),
    ];

    await tester.pumpWidget(_app(many));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/rep_invoices_totals_narrow.png'),
    );
  });
}
