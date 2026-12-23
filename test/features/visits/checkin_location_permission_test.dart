// زرار «حدد موقعي» في شيت نتيجة الزيارة.
//
// لما إذن الموقع مرفوض، الزرار كان ميت: الخطأ بيتحط في نفس النص الظاهر أصلًا
// («صلاحية الموقع مرفوضة للتطبيق») فالمستخدم بيدوس ومفيش أي رد فعل. الاختبار
// ده بيثبت إن دوسة الزرار بتطلع رسالة ومسار لفتح إعدادات التطبيق.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/features/visits/data/visits_repository.dart';
import 'package:hesabi_sales_rep/features/visits/domain/visit_models.dart';
import 'package:hesabi_sales_rep/features/visits/presentation/widgets/check_in_sheet.dart';

const MethodChannel _geolocator =
    MethodChannel('flutter.baseflow.com/geolocator');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_geolocator, (MethodCall call) async {
      switch (call.method) {
        case 'isLocationServiceEnabled':
          return true;
        case 'checkPermission':
        case 'requestPermission':
          return 0; // denied
        case 'openAppSettings':
          return true;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_geolocator, null);
  });

  testWidgets('إذن مرفوض: دوسة «حدد موقعي» بتطلع رسالة ومسار للإعدادات',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final VisitsRepository repo = VisitsRepository(SupabaseClient(
      'http://localhost',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    ));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: CheckInSheet(
            companyId: 'co-1',
            salesRepId: 'rep-1',
            repo: repo,
            planEntry: const VisitPlanEntry(
              planId: 'p1',
              customerId: 'c-1',
              customerName: 'سوبر ماركت الأمانة',
              phone: '01001234567',
              balance: 122.4,
              source: 'auto',
            ),
          ),
        ),
      ),
    );
    // القراءة الأولى بتحصل مع فتح الشيت، وبتلاقي الإذن مرفوض.
    await tester.pumpAndSettle();

    expect(find.text('إذن الموقع مقفول'), findsOneWidget);

    // نقفل الرسالة وندوس الزرار — لازم تطلع تاني، مش تسكت.
    await tester.tap(find.text('لاحقًا'));
    await tester.pumpAndSettle();
    expect(find.text('إذن الموقع مقفول'), findsNothing);

    await tester.tap(find.text('حدد موقعي'));
    await tester.pumpAndSettle();

    expect(find.text('إذن الموقع مقفول'), findsOneWidget);
    expect(find.text('فتح الإعدادات'), findsOneWidget);
  });
}
