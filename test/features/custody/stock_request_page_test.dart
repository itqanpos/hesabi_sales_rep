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
      savedAt: DateTime(2026, 12, 14),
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
    expect(find.text('المتاح 12'), findsOneWidget);
    expect(find.text('0 صنف · 0 وحدة'), findsOneWidget);
  });

  testWidgets('adding twice shows one line and two units', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('+ أضف').first);
    await tester.pumpAndSettle();
    expect(find.text('صنف واحد · وحدة واحدة'), findsOneWidget);

    await tester.tap(find.byTooltip('زوّد الكمية').first);
    await tester.pumpAndSettle();
    expect(find.text('صنف واحد · وحدتين'), findsOneWidget);
  });

  testWidgets('search narrows the list', (WidgetTester tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'زيت');
    await tester.pumpAndSettle();

    expect(find.text('زيت عافية 1 لتر'), findsOneWidget);
    expect(find.text('أرز مصري 1 كجم'), findsNothing);
  });
}
