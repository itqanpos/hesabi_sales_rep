// test/offline_banner_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/local/connection_status.dart';
import 'package:hesabi_sales_rep/core/local/presentation/offline_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ConnectionStatus.instance.reset();
  });

  Future<void> pumpBanner(WidgetTester tester, {DateTime? savedAt}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: OfflineBanner(dataSavedAt: savedAt)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('بيختفي والتطبيق متصل ومفيش عمليات مستنية',
      (WidgetTester tester) async {
    await pumpBanner(tester);
    expect(find.textContaining('مفيش نت'), findsNothing);
    expect(find.textContaining('مستنية الإرسال'), findsNothing);
  });

  testWidgets('بيقول إن البيع شغال من غير نت', (WidgetTester tester) async {
    await pumpBanner(tester);
    ConnectionStatus.instance.markUnreachable();
    await tester.pumpAndSettle();

    expect(find.textContaining('مفيش نت'), findsOneWidget);
    expect(find.textContaining('البيع والطباعة شغالين'), findsOneWidget);
  });

  testWidgets('بيوري تاريخ آخر تحديث للبيانات', (WidgetTester tester) async {
    await pumpBanner(
      tester,
      // savedAt مخزّن UTC، والعرض بيتحسب بتوقيت الشركة (القاهرة +2 شتاءً).
      savedAt: DateTime.utc(2026, 12, 11, 9, 5),
    );
    ConnectionStatus.instance.markUnreachable();
    await tester.pumpAndSettle();

    expect(find.textContaining('11:05'), findsOneWidget);
  });
}
