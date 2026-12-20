// Cart auto-scroll: adding a line must scroll the cart to the new last row.
// (The new row used to be added under the keyboard, out of sight.)

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_cart_list.dart';

PosCartLine _line(int i) => PosCartLine(
      productId: 'p$i',
      productName: 'item $i',
      unitId: 'u1',
      unitName: 'pc',
      quantity: 1,
      unitPrice: 10,
    );

Widget _wrap(List<PosCartLine> lines) => MaterialApp(
      home: Scaffold(
        body: PosCartList(
          lines: lines,
          onQuantityChanged: (int i, double q) => q,
          onPriceChanged: (int i, double p) {},
          onRemove: (int i) {},
        ),
      ),
    );

void main() {
  testWidgets('adding a line scrolls the cart to the last row',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final List<PosCartLine> lines = <PosCartLine>[
      for (int i = 1; i <= 20; i++) _line(i),
    ];

    await tester.pumpWidget(_wrap(lines));
    await tester.pump();
    expect(find.text('item 21'), findsNothing);

    await tester.pumpWidget(_wrap(<PosCartLine>[...lines, _line(21)]));
    await tester.pumpAndSettle();

    expect(find.text('item 21'), findsOneWidget,
        reason: 'cart did not scroll to the new line');
    expect(tester.takeException(), isNull);
  });

  testWidgets('short cart: no scroll, no exception', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final List<PosCartLine> lines = <PosCartLine>[_line(1), _line(2)];
    await tester.pumpWidget(_wrap(lines));
    await tester.pump();
    await tester.pumpWidget(_wrap(<PosCartLine>[...lines, _line(3)]));
    await tester.pumpAndSettle();
    expect(find.text('item 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
