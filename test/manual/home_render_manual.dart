// معاينات الرئيسية من التطبيق نفسه (مش موك أب):
//   HOME_GOLDENS=1 flutter test test/manual/home_render_manual.dart --update-goldens
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/features/customers/presentation/pages/customers_page.dart';
import 'package:hesabi_sales_rep/features/home/home_screen.dart';

http.Response _json(Object body, http.Request request) => http.Response(
      jsonEncode(body),
      200,
      headers: <String, String>{'content-type': 'application/json'},
      request: request,
    );

Future<http.Response> _handler(http.Request request) async {
  final String url = request.url.toString();
  if (url.contains('company_members')) {
    return _json(<Map<String, dynamic>>[
      <String, dynamic>{
        'company_id': 'co-1',
        'role': 'rep',
        'companies': <String, dynamic>{'name': 'شركة محمد'},
      },
    ], request);
  }
  if (url.contains('sales_reps')) {
    return _json(<Map<String, dynamic>>[
      <String, dynamic>{'id': 'rep-1', 'branch_id': 'b-1', 'rep_type': 'custody'},
    ], request);
  }
  if (url.contains('get_rep_dashboard')) {
    return _json(<String, dynamic>{
      'today_sales': 12450.0,
      'today_invoices': 27,
      'today_collections': 3180.0,
      'month_sales': 12450.0,
      'monthly_target': 20000.0,
      'recent_sales': <Map<String, dynamic>>[
        <String, dynamic>{'title': '1042', 'amount': 320.0, 'date': '2026-12-22T10:24:00'},
        <String, dynamic>{'title': '1041', 'amount': 780.0, 'date': '2026-12-22T09:31:00'},
        <String, dynamic>{'title': '1040', 'amount': 1240.0, 'date': '2026-12-22T08:47:00'},
      ],
      'recent_payments': <Map<String, dynamic>>[
        <String, dynamic>{'amount': 1500.0, 'date': '2026-12-22T09:58:00', 'customer_name': 'شركة النور'},
        <String, dynamic>{'amount': 640.0, 'date': '2026-12-22T09:12:00', 'customer_name': 'سوبر ماركت الأمانة'},
      ],
    }, request);
  }
  return _json(<dynamic>[], request);
}

SupabaseClient _client() => SupabaseClient(
      'http://localhost',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient(_handler),
    );

User _user() => User.fromJson(<String, dynamic>{
      'id': 'u-1',
      'aud': 'authenticated',
      'role': 'authenticated',
      'email': 'rep@example.com',
      'created_at': '2026-01-01T00:00:00Z',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{'full_name': 'علي'},
    })!;

Future<void> _fonts() async {
  // التطبيق مش بيحدد عائلة خط في الثيم (بيعتمد على خط الجهاز)، فبنحمّل
  // Cairo تحت اسم العائلة الافتراضي كمان — وإلا العربي بيطلع مربعات.
  for (final String family in <String>['Cairo', 'Roboto']) {
    final FontLoader loader = FontLoader(family);
    for (final String p in <String>['assets/fonts/Cairo-Regular.ttf', 'assets/fonts/Cairo-Bold.ttf']) {
      final File f = File(p);
      if (!f.existsSync()) continue;
      loader.addFont(f.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)));
    }
    await loader.load();
  }
  final File icons = File(
      '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final FontLoader mi = FontLoader('MaterialIcons');
    mi.addFont(icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)));
    await mi.load();
  }
}

Future<void> _pumpHome(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        locale: const Locale('ar', 'EG'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: HomeScreen(client: _client(), currentUser: _user()),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  final bool enabled = Platform.environment['HOME_GOLDENS'] == '1';

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await initializeDateFormatting('ar_EG', null);
    await _fonts();
    // بعض الودجتس جوه الرئيسية (جرس الإشعارات، تسخين البيانات) بتقرا
    // الـsingleton مباشرة، فبنهيّئه بنفس الـmock. الجلسة نفسها بتيجي من
    // الحقن في `HomeScreen`.
    await Supabase.initialize(
      url: 'http://localhost',
      anonKey: 'test-key',
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient(_handler),
    );
  });

  testWidgets('390 top + bottom', (WidgetTester tester) async {
    if (!enabled) return;
    await _pumpHome(tester, 390);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/home_390_top.png'));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/home_390_bottom.png'));
  });

  testWidgets('inner screen with back', (WidgetTester tester) async {
    if (!enabled) return;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          locale: const Locale('ar', 'EG'),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: CustomersPage(companyId: 'co-1'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/inner_customers_390.png'));
  });

  testWidgets('360 top', (WidgetTester tester) async {
    if (!enabled) return;
    await _pumpHome(tester, 360);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/home_360_top.png'));
  });
}
