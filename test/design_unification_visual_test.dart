// test/design_unification_visual_test.dart
//
// معاينات شاشات توحيد التصميم (التحصيلات، المرتجعات، الوردية) على الثيم
// الحقيقي: AppTheme.light + خط Cairo + خط أيقونات Material. الصور دي
// بتتولّد بأمر يدوي (DESIGN_GOLDENS=1 flutter test
// test/design_unification_visual_test.dart --update-goldens) ومش بتتقارن في
// CI، لأن رسم الخطوط بيختلف بين الأجهزة.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/features/collections/data/collections_repository.dart';
import 'package:hesabi_sales_rep/features/collections/presentation/pages/collections_page.dart';
import 'package:hesabi_sales_rep/features/returns/data/returns_repository.dart';
import 'package:hesabi_sales_rep/features/returns/presentation/pages/returns_page.dart';
import 'package:hesabi_sales_rep/features/shifts/data/shifts_repository.dart';
import 'package:hesabi_sales_rep/features/shifts/presentation/pages/shifts_page.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String _collectionsJson = '''
[
 {"id":"c1","customer_id":"u1","customer_name":"سوبر ماركت الوفاء","amount":1250.5,"method":"cash","created_at":"2026-12-22T09:15:00"},
 {"id":"c2","customer_id":"u2","customer_name":"شركة الأمانة للتوزيع","amount":3400.0,"method":"bank_transfer","created_at":"2026-12-22T10:40:00"},
 {"id":"c3","customer_id":"u3","customer_name":"بقالة الحاج سيد","amount":780.25,"method":"instapay","created_at":"2026-12-22T11:05:00"}
]
''';

const String _returnsJson = '''
[
 {"id":"r1","return_number":"RET-0012","return_date":"2026-12-22T09:30:00","total":420.0,"status":"confirmed","refund_method":"cash","customer_name":"سوبر ماركت الوفاء","sale_id":"s1","invoice_number":"1042"},
 {"id":"r2","return_number":"RET-0013","return_date":"2026-12-22T10:10:00","total":150.75,"status":"draft","refund_method":"credit_note","customer_name":"بقالة الحاج سيد"},
 {"id":"r3","return_number":"RET-0014","return_date":"2026-12-22T11:20:00","total":90.0,"status":"confirmed","refund_method":"cash","customer_name":null}
]
''';

const String _shiftsJson = '''
[
 {"id":"sh1","company_id":"comp","status":"open","opened_at":"2026-12-22T08:05:00","user_id":"u1","business_date":"2026-12-22","opening_float":500},
 {"id":"sh0","company_id":"comp","status":"closed","opened_at":"2026-12-21T08:10:00","closed_at":"2026-12-21T20:30:00","user_id":"u1","business_date":"2026-12-21","opening_float":500,"expected_closing_balance":4820.5,"counted_cash":4800,"variance":-20.5},
 {"id":"sh-1","company_id":"comp","status":"closed","opened_at":"2026-12-20T08:15:00","closed_at":"2026-12-20T19:45:00","user_id":"u1","business_date":"2026-12-20","opening_float":400,"expected_closing_balance":3100,"counted_cash":3100,"variance":0}
]
''';

SupabaseClient _client() => SupabaseClient(
      'http://localhost',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((http.Request request) async {
        final String url = request.url.toString();
        final String body = url.contains('get_rep_collections')
            ? _collectionsJson
            : url.contains('get_rep_returns')
                ? _returnsJson
                : url.contains('/shifts')
                    ? _shiftsJson
                    : '[]';
        return http.Response(
          body,
          200,
          headers: <String, String>{'content-type': 'application/json'},
          request: request,
        );
      }),
    );

ThemeData _theme() {
  final ThemeData base = AppTheme.light;
  return base.copyWith(textTheme: base.textTheme.apply(fontFamily: 'Cairo'));
}

final bool _enabled = Platform.environment['DESIGN_GOLDENS'] == '1';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('ar');
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    LocalSnapshots.reset(SnapshotCache(prefs));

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

  Widget _wrap(Widget page) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(),
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: page,
      );

  testWidgets('شاشة التحصيلات', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(CollectionsPage(
      companyId: 'comp',
      salesRepId: 'rep',
      repository: CollectionsRepository(_client()),
    )));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/design_collections.png'),
    );
  }, skip: !_enabled);

  testWidgets('شاشة المرتجعات', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(ReturnsPage(
      companyId: 'comp',
      salesRepId: 'rep',
      repository: ReturnsRepository(_client()),
    )));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/design_returns.png'),
    );
  }, skip: !_enabled);

  testWidgets('شاشة الوردية والخزنة', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(ShiftsPage(
      companyId: 'comp',
      repository: ShiftsRepository(_client()),
      userId: 'u1',
    )));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/design_shifts.png'),
    );
  }, skip: !_enabled);
}
