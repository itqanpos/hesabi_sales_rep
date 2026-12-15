// test/features/custody/stock_request_page_test.dart
//
// صفحة طلب البضاعة: الأصناف المتاحة في المخزن الرئيسي بتظهر بالكمية،
// والمندوب بيزوّد بـ+ وبيقلّل بـ−، والملخص تحت بيعدّ الأصناف والوحدات.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/features/custody/domain/entities/stock_item.dart';
import 'package:hesabi_sales_rep/features/custody/presentation/pages/stock_request_page.dart';
import 'package:hesabi_sales_rep/features/custody/presentation/providers/custody_providers.dart';

CachedResult<List<WarehouseStockItem>> _stock() =>
    CachedResult<List<WarehouseStockItem>>(
      data: const <WarehouseStockItem>[
        WarehouseStockItem(
          productId: 'p1',
          productName: 'أرز مصري 1 كجم',
          barcode: '6221000100001',
          sku: 'RICE-1',
          unitName: 'كجم',
          quantityOnHand: 12,
        ),
        WarehouseStockItem(
          productId: 'p2',
          productName: 'زيت عافية 1 لتر',
          unitName: 'لتر',
          quantityOnHand: 8,
        ),
      ],
      savedAt: DateTime.utc(2026, 12, 14),
      fromCache: false,
    );

Widget _app() => ProviderScope(
      overrides: <Override>[
        mainWarehouseStockForRepProvider('c1')
            .overrideWith((Ref ref) async => _stock()),
      ],
      child: const MaterialApp(home: StockRequestPage(companyId: 'c1')),
    );

void main() {
  testWidgets('the request page lists what the main warehouse has', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    // الاسم بيظهر مرتين: شريحة «الأكثر طلبًا» وسطر الصنف.
    expect(find.text('أرز مصري 1 كجم'), findsWidgets);
    expect(find.text('زيت عافية 1 لتر'), findsWidgets);
    // سطر الصنف بقى نص واحد: «المتاح 12 · كجم · كود RICE-1»، فالبحث بالاحتواء.
    expect(find.textContaining('المتاح 12'), findsOneWidget);
    // ملخص الطلب بقى سطر فوق زرار الإرسال: «0 صنف في الطلب» + «0 وحدة».
    expect(find.textContaining('في الطلب'), findsWidgets);
  });

  testWidgets('adding twice shows one line and two units', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    // الخانة الأولى بعد خانة البحث هي كمية أول صنف. الجدول بقى فيه خانة
    // كمية على كل سطر، مفيش أزرار +/− ولا جملة ملخص في النص.
    await tester.enterText(find.byType(TextField).at(1), '1');
    await tester.pumpAndSettle();
    expect(find.text('صنف واحد في الطلب'), findsOneWidget);
    expect(find.text('وحدة واحدة'), findsOneWidget);

    // نفس الصنف بكمية 2: سطر واحد ووحدتين.
    await tester.enterText(find.byType(TextField).at(1), '2');
    await tester.pumpAndSettle();
    expect(find.text('صنف واحد في الطلب'), findsOneWidget);
    expect(find.text('وحدتين'), findsOneWidget);
  });

  testWidgets('الخانة بتتقصّ على المتاح لما تسيبها', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    // أرز مصري متاح 12: كتابة 20 بتتقصّ لـ12 في الموديل والملخص.
    final Finder field = find.byType(TextField).at(1);
    await tester.enterText(field, '20');
    await tester.pumpAndSettle();
    expect(find.textContaining('بس'), findsWidgets);

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(field).controller?.text, '12');
    expect(find.textContaining('12 وحدة'), findsOneWidget);
  });

  testWidgets('search narrows the list', (WidgetTester tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    // أول خانة هي خانة البحث (خانات الكميات بعدها).
    await tester.enterText(find.byType(TextField).first, 'زيت');
    await tester.pumpAndSettle();

    expect(find.text('زيت عافية 1 لتر'), findsOneWidget);
    expect(find.text('أرز مصري 1 كجم'), findsNothing);
  });

  testWidgets('الباركود والكود يلاقوا الصنف، والبادئة لأ', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    final Finder field = find.byType(TextField).first;

    // باركود كامل → الصنف يظهر.
    await tester.enterText(field, '6221000100001');
    await tester.pumpAndSettle();
    expect(find.text('أرز مصري 1 كجم'), findsOneWidget);
    expect(find.text('زيت عافية 1 لتر'), findsNothing);

    // كود الصنف كامل → الصنف يظهر.
    await tester.enterText(field, 'RICE-1');
    await tester.pumpAndSettle();
    expect(find.text('أرز مصري 1 كجم'), findsOneWidget);

    // بادئة باركود → مفيش نتيجة، ورسالة فيها اللي اتدوّر عليه.
    await tester.enterText(field, '6221');
    await tester.pumpAndSettle();
    expect(find.text('أرز مصري 1 كجم'), findsNothing);
    expect(find.textContaining('الصنف مش موجود'), findsOneWidget);
    // الرسالة نفسها فيها الرقم اللي اتدوّر عليه (مش بس خانة البحث).
    expect(
      find.textContaining('الصنف مش موجود: 6221'),
      findsOneWidget,
    );
  });
}
