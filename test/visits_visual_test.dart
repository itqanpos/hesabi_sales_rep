// test/visits_visual_test.dart
//
// سكرين شوتس للشيتات المتغيرة (نتيجة الزيارة، اختيار العميل، المتابعة)
// عشان تتشاف بالعين قبل ما تتبعت. مش بيتشغل في CI العادي إلا بـ
// --update-goldens أو لمقارنة.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/visits/data/visits_repository.dart';
import 'package:hesabi_sales_rep/features/visits/domain/visit_models.dart';
import 'package:hesabi_sales_rep/features/visits/presentation/pages/visit_followups_page.dart';
import 'package:hesabi_sales_rep/features/visits/presentation/widgets/check_in_sheet.dart';
import 'package:hesabi_sales_rep/features/visits/presentation/widgets/visit_customer_picker.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String _customersJson = '''
[
 {"id":"c1","name":"سوبر ماركت الوفاء","phone":"01044445555","balance":122.4},
 {"id":"c2","name":"شركة الأمانة للتوزيع","phone":"01188889999","balance":112.8},
 {"id":"c3","name":"بقالة الحاج سيد","phone":"01233334444","balance":38.7}
]
''';

VisitsRepository _repo(String body) => VisitsRepository(
      SupabaseClient(
        'http://localhost',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient(
          (http.Request request) async => http.Response(
            body,
            200,
            headers: <String, String>{'content-type': 'application/json'},
            request: request,
          ),
        ),
      ),
    );

ThemeData _theme() => ThemeData(
      fontFamily: 'Cairo',
      useMaterial3: false,
      scaffoldBackgroundColor: const Color(0xFFFAFAFA),
    );

/// السكرين شوتس دي بتتولّد بأمر يدوي (VISITS_GOLDENS=1 flutter test
/// test/visits_visual_test.dart --update-goldens)، ومش بتتقارن في CI عشان
/// اختلاف رسم الخطوط بين الأجهزة ما يوقّفش البايبلاين.
final bool _goldensEnabled = Platform.environment['VISITS_GOLDENS'] == '1';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final FontLoader loader = FontLoader('Cairo');
    for (final String path in <String>[
      'assets/fonts/Cairo-Regular.ttf',
      'assets/fonts/Cairo-Bold.ttf',
    ]) {
      final Uint8List bytes = File(path).readAsBytesSync();
      loader.addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();

    // خط أيقونات Material بيتحمّل من الـSDK نفسه. `flutter test` بيحدد
    // FLUTTER_ROOT تلقائيًا، فمفيش أي خطوة يدوية على أي جهاز أو في الـCI.
    // من غيره الأيقونات بتطلع مربعات فاضية في الصور.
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

  testWidgets('شيت نتيجة الزيارة بدون موقع', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: Scaffold(
          body: CheckInSheet(
            companyId: 'comp',
            salesRepId: 'rep',
            repo: _repo('[]'),
            planEntry: const VisitPlanEntry(
              planId: 'p1',
              customerId: 'c1',
              customerName: 'سوبر ماركت الوفاء',
              phone: '01044445555',
              balance: 122.4,
              source: 'auto',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 25));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/checkin_no_location.png'),
    );
  }, skip: !_goldensEnabled);

  testWidgets('اختيار عميل مع علامة «في الخطة»', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext ctx) => Center(
              child: ElevatedButton(
                onPressed: () => showVisitCustomerPicker(
                  ctx,
                  companyId: 'comp',
                  repo: _repo(_customersJson),
                  title: 'أضف عميل لخطة النهاردة',
                  plannedCustomerIds: const <String>{'c1'},
                ),
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/picker_planned.png'),
    );
  }, skip: !_goldensEnabled);

  testWidgets('صفحة المتابعة وسطر التوضيح', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: VisitFollowupsPage(
          companyId: 'comp',
          salesRepId: 'rep',
          repo: _repo('[]'),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/followups_note.png'),
    );
  }, skip: !_goldensEnabled);
}
