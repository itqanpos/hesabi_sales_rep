// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test --update-goldens test/manual/balance_display_render_manual.dart
//
// The rep app ships no Cairo font, so the harness registers Cairo and renders
// under a Cairo theme; the layout, colours and widgets are the shipped ones.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/features/customers/domain/customer_models.dart';
import 'package:hesabi_sales_rep/features/customers/presentation/pages/customers_page.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/pages/pos_page.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_customer_bar.dart';

const String _cairoDir = '/tmp/h/assets/fonts';

CustomerSummary _summary(String id, String name, double balance,
        {String? phone}) =>
    CustomerSummary(id: id, name: name, phone: phone, balance: balance);

final List<CustomerSummary> _summaries = <CustomerSummary>[
  _summary('1', 'أحمد محمود السيد', 226.03, phone: '01000000001'),
  _summary('2', 'منى عبد الرحمن', -40.00, phone: '01000000002'),
  _summary('3', 'محمود فتحي', 1250.75, phone: '01000000003'),
  _summary('4', 'سارة إبراهيم', 0, phone: '01000000004'),
];

PosCustomer _posCustomer(String id, String name, double balance,
        {String? phone}) =>
    PosCustomer(id: id, name: name, phone: phone, balance: balance);

final List<PosCustomer> _posCustomers = <PosCustomer>[
  _posCustomer('1', 'أحمد محمود السيد', 226.03, phone: '01000000001'),
  _posCustomer('2', 'منى عبد الرحمن', -40.00, phone: '01000000002'),
  _posCustomer('3', 'محمود فتحي', 1250.75, phone: '01000000003'),
  _posCustomer('4', 'سارة إبراهيم', 0, phone: '01000000004'),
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

Widget _app(Widget child) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: _cairoTheme(),
    locale: const Locale('ar'),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F7F7),
        appBar: AppBar(title: const Text('نقطة البيع')),
        body: Column(
          children: <Widget>[
            const SizedBox(height: 8),
            child,
            const Spacer(),
          ],
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('Rep POS customer bar — credit balance',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 480);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        PosCustomerBar(
          customer: _posCustomers[1],
          onTap: () {},
          onClear: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/rep_pos_customer_bar.png'),
    );
  });

  testWidgets('Rep POS customer picker — mixed balances',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 2300);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        Expanded(
          // The sheet paints its own white surface inside a Container; the
          // transparency Material keeps ListTile's debug assertion quiet
          // without changing what is drawn.
          child: Material(
            type: MaterialType.transparency,
            child: CustomerPickerSheet(customers: _posCustomers),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The sheet paints its own surface inside a decorated Container, which
    // trips a debug-only ink-splash assertion. It changes nothing that is
    // drawn, so drain it and keep the render.
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/rep_pos_customer_picker.png'),
    );
  });

  testWidgets('Rep customers list — debit, credit, settled',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 900);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: <Widget>[
              for (final CustomerSummary c in <CustomerSummary>[
                _summaries[0],
                _summaries[1],
                _summaries[3],
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: CustomerTile(customer: c, onTap: () {}),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/rep_customers_list.png'),
    );
  });
}
