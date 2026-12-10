// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test --update-goldens test/manual/invoice_totals_render_manual.dart
//
// Renders the shipped InvoiceTotalsCard for a paid invoice and for a credit
// invoice, so the rows can be looked at before anything merges. Sample figures
// only: the previous balance row was removed on purpose, so there is nothing
// here that carries a customer balance.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';
import 'package:hesabi_sales_rep/features/sales/presentation/widgets/invoice_totals_card.dart';

const String _cairoDir = '/tmp/h/assets/fonts';

SaleDetail _sale({
  required String invoice,
  required String customer,
  String? customerId,
  required double total,
  required double paid,
  required String paymentStatus,
}) {
  return SaleDetail(
    id: 'sale-$invoice',
    invoiceNumber: invoice,
    customerId: customerId,
    customerName: customer,
    customerPhone: '01001234567',
    saleDate: DateTime(2026, 12, 10, 9, 47),
    status: 'confirmed',
    paymentStatus: paymentStatus,
    subtotal: total,
    discount: 0,
    taxAmount: 0,
    total: total,
    paidAmount: paid,
    items: const <SaleItemLine>[],
  );
}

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

Widget _app(String title, List<Widget> cards) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: _cairoTheme(),
    locale: const Locale('ar', 'EG'),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFFAFAFA),
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          iconTheme: const IconThemeData(color: Color(0xFF1A1A1A)),
          title: Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 17,
              color: Color(0xFF1A1A1A),
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(height: 1, color: const Color(0xFFE0E0E0)),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          children: <Widget>[
            for (final Widget card in cards)
              Padding(padding: const EdgeInsets.only(bottom: 12), child: card),
          ],
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar', null);
    await _loadFonts();
  });

  testWidgets('فاتورة مدفوعة نقدي',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 1000);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app('INV-2026-0126', <Widget>[
        InvoiceTotalsCard(
          sale: _sale(
            invoice: 'INV-2026-0126',
            customer: 'أحمد محمود السيد',
            customerId: 'c1',
            total: 85.73,
            paid: 85.73,
            paymentStatus: 'paid',
          ),
          payments: const <PaymentEntry>[
            PaymentEntry(method: 'cash', amount: 85.73),
          ],
        ),
      ]),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/rep_invoice_totals_paid.png'),
    );
  });

  testWidgets('فاتورة آجلة — طريقة الدفع آجل والمتبقي كامل', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 1000);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app('INV-2026-0200', <Widget>[
        InvoiceTotalsCard(
          sale: _sale(
            invoice: 'INV-2026-0200',
            customer: 'سامي فؤاد',
            customerId: 'c2',
            total: 157.96,
            paid: 0,
            paymentStatus: 'unpaid',
          ),
          payments: const <PaymentEntry>[],
        ),
      ]),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/rep_invoice_totals_credit.png'),
    );
  });
}
