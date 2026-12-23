// test/w6_design_visual_test.dart
//
// معاينات W6 (العهدة والعملاء) على الثيم الحقيقي ببيانات وهمية:
//   DESIGN_GOLDENS=1 flutter test test/w6_design_visual_test.dart --update-goldens

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/features/custody/presentation/pages/my_custody_page.dart';
import 'package:hesabi_sales_rep/features/custody/presentation/pages/stock_request_page.dart';
import 'package:hesabi_sales_rep/features/customers/presentation/pages/customers_page.dart';
import 'package:hesabi_sales_rep/features/customers/presentation/pages/customer_statement_page.dart';

const String _dashboardJson = '''
{"sales_rep_id":"rep1","company_id":"comp","rep_type":"custody","treasury_id":"t1","warehouse_id":"w1",
 "cash_balance":4820.5,"cash_last_movement":"2026-12-21T17:10:00",
 "total_stock_qty":312,"distinct_products":18,"stock_last_movement":"2026-12-22T09:05:00"}
''';

const String _stockJson = '''
[
 {"product_id":"p1","product_name":"أرز مصري فاخر ١ كجم","sku":"RZ1","barcode":"6221001","unit_name":"كيس","quantity_on_hand":24},
 {"product_id":"p2","product_name":"سكر أبيض ١ كجم","sku":"SK1","barcode":"6221002","unit_name":"كيس","quantity_on_hand":40},
 {"product_id":"p3","product_name":"زيت عافية ١ لتر","sku":"ZT1","barcode":"6221003","unit_name":"زجاجة","quantity_on_hand":12}
]
''';

const String _catalogueJson = '''
[
 {"product_id":"p1","product_name":"أرز مصري فاخر ١ كجم","default_unit_id":"u1","default_unit_name":"كيس","default_price":30.0,"min_price":26.0,"max_price":34.0,"barcode":"6221001","sku":"RZ1","stock_qty":24,"extra_units":[],"catalogue_source":"custody"},
 {"product_id":"p2","product_name":"سكر أبيض ١ كجم","default_unit_id":"u1","default_unit_name":"كيس","default_price":22.0,"barcode":"6221002","sku":"SK1","stock_qty":40,"extra_units":[],"catalogue_source":"custody"}
]
''';

const String _customersJson = '''
[
 {"id":"c1","name":"سوبر ماركت الوفاء","phone":"01000000001","balance":1250.5},
 {"id":"c2","name":"شركة الأمانة للتوزيع","phone":"01000000002","balance":3400.0},
 {"id":"c3","name":"بقالة الحاج سيد","phone":null,"balance":-120.0}
]
''';

const String _statementJson = '''
[
 {"entry_type":"sale","entry_id":"s1","entry_date":"2026-12-18T10:20:00","ref_number":"INV-2026-5361","amount":420.0,"paid_amount":200.0,"remaining":220.0,"status":"confirmed"},
 {"entry_type":"payment","entry_id":"pay1","entry_date":"2026-12-19T12:00:00","ref_number":"REC-114","method":"cash","amount":220.0,"status":"confirmed"},
 {"entry_type":"sale","entry_id":"s2","entry_date":"2026-12-21T09:15:00","ref_number":"INV-2026-5375","amount":32.0,"paid_amount":0.0,"remaining":0.0,"status":"confirmed"}
]
''';

http.Client _mock() => MockClient((http.Request request) async {
      final String url = request.url.toString();
      final String body = url.contains('get_rep_custody_dashboard')
          ? _dashboardJson
          : url.contains('get_main_warehouse_stock_for_rep')
              ? _stockJson
              : url.contains('get_rep_own_stock')
                  ? _stockJson
                  : url.contains('get_rep_pos_catalogue')
                      ? _catalogueJson
                  : url.contains('get_pos_customers')
                      ? _customersJson
                      : url.contains('get_customer_statement')
                          ? _statementJson
                          : '[]';
      return http.Response(body, 200,
          headers: <String, String>{'content-type': 'application/json'},
          request: request);
    });

Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final Uint8List bytes = File(path).readAsBytesSync();
    cairo.addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
  }
  await cairo.load();
  final String? root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    final File icon = File(
        '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icon.existsSync()) {
      final Uint8List b = icon.readAsBytesSync();
      final FontLoader l = FontLoader('MaterialIcons')
        ..addFont(Future<ByteData>.value(ByteData.view(b.buffer)));
      await l.load();
    }
  }
}

Widget _wrap(Widget page) => ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light.copyWith(
            textTheme: AppTheme.light.textTheme.apply(fontFamily: 'Cairo')),
        builder: (BuildContext context, Widget? child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink()),
        home: page,
      ),
    );

Future<void> _shoot(WidgetTester tester, Widget page, String name) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_wrap(page));
  await tester.pump();
  await tester.pump(const Duration(seconds: 2));
  await expectLater(find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.png'));
}

final bool _enabled = Platform.environment['DESIGN_GOLDENS'] == '1';

void main() {
  setUpAll(() async {
    await _loadFonts();
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    LocalSnapshots.reset(SnapshotCache(prefs));
    await Supabase.initialize(
      url: 'http://localhost',
      anonKey: 'test-key',
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
      httpClient: _mock(),
    );
  });

  testWidgets('عهدتي', (WidgetTester tester) async {
    await _shoot(tester, const MyCustodyPage(companyId: 'comp', branchId: 'br'),
        'w6_custody');
  }, skip: !_enabled);

  testWidgets('طلب بضاعة', (WidgetTester tester) async {
    await _shoot(tester, const StockRequestPage(companyId: 'comp'), 'w6_stock');
  }, skip: !_enabled);

  testWidgets('العملاء', (WidgetTester tester) async {
    await _shoot(tester, const CustomersPage(companyId: 'comp'), 'w6_customers');
  }, skip: !_enabled);

  testWidgets('كشف حساب', (WidgetTester tester) async {
    await _shoot(
        tester,
        const CustomerStatementPage(
          companyId: 'comp',
          customerId: 'c1',
          customerName: 'سوبر ماركت الوفاء',
          customerPhone: '01000000001',
          customerBalance: 1250.5,
        ),
        'w6_statement');
  }, skip: !_enabled);
}
