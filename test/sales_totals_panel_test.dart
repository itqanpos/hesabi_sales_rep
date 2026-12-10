// test/sales_totals_panel_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';
import 'package:hesabi_sales_rep/features/sales/presentation/widgets/sales_totals_panel.dart';

SaleSummary _sale({
  String id = 's1',
  double subtotal = 100,
  double discount = 0,
  double total = 100,
  double paid = 100,
  String paymentStatus = 'paid',
  String status = 'confirmed',
}) {
  return SaleSummary(
    id: id,
    invoiceNumber: 'INV-$id',
    customerName: 'أحمد محمود',
    saleDate: DateTime(2026, 12, 10, 9),
    subtotal: subtotal,
    discount: discount,
    total: total,
    paidAmount: paid,
    paymentStatus: paymentStatus,
    status: status,
    itemCount: 2,
  );
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('بيجمع الفواتير ويستبعد الملغاة', (WidgetTester tester) async {
    await _pump(
      tester,
      SalesTotalsPanel(
        sales: <SaleSummary>[
          _sale(id: '1', subtotal: 157.96, total: 157.96, paid: 157.96),
          _sale(
            id: '2',
            subtotal: 420,
            discount: 20,
            total: 400,
            paid: 250,
            paymentStatus: 'partial',
          ),
          _sale(
            id: '3',
            subtotal: 300,
            total: 300,
            paid: 0,
            paymentStatus: 'unpaid',
            status: 'cancelled',
          ),
        ],
      ),
    );

    expect(find.text('فاتورتين'), findsOneWidget);
    expect(find.text('577.96 ج.م'), findsOneWidget); // المجموع الفرعي
    expect(find.text('20.00 ج.م'), findsOneWidget); // الخصم
    expect(find.text('557.96 ج.م'), findsOneWidget); // الإجمالي
    expect(find.text('407.96 ج.م'), findsOneWidget); // المدفوع
    expect(find.text('150.00 ج.م'), findsOneWidget); // المتبقي
    // الملغاة مش داخلة في أي رقم
    expect(find.text('300.00 ج.م'), findsNothing);
  });

  testWidgets('مفيش سطر خصم ولا مجموع فرعي لو مفيش خصم',
      (WidgetTester tester) async {
    await _pump(
      tester,
      SalesTotalsPanel(
        sales: <SaleSummary>[
          _sale(id: '1', subtotal: 118.50, total: 118.50, paid: 118.50),
        ],
      ),
    );

    expect(find.text('فاتورة واحدة'), findsOneWidget);
    expect(find.text('الخصم'), findsNothing);
    expect(find.text('المجموع الفرعي'), findsNothing);
    expect(find.text('118.50 ج.م'), findsNWidgets(2)); // الإجمالي والمدفوع
    expect(find.text('0.00 ج.م'), findsOneWidget); // المتبقي
  });

  testWidgets('بيقول إن الإجماليات على جزء من الفترة لما القائمة تتقطع',
      (WidgetTester tester) async {
    await _pump(
      tester,
      SalesTotalsPanel(
        sales: <SaleSummary>[_sale(id: '1')],
        truncatedAt: 100,
      ),
    );

    expect(
      find.textContaining('آخر 100 فاتورة فقط'),
      findsOneWidget,
    );
  });

  testWidgets('مايعرضش حاجة لما كل الفواتير ملغاة', (WidgetTester tester) async {
    await _pump(
      tester,
      SalesTotalsPanel(
        sales: <SaleSummary>[_sale(id: '1', status: 'cancelled')],
      ),
    );

    expect(find.text('الإجماليات'), findsNothing);
  });

  testWidgets('المدفوع زيادة عن الإجمالي بيظهر كرصيد للعميل',
      (WidgetTester tester) async {
    await _pump(
      tester,
      SalesTotalsPanel(
        sales: <SaleSummary>[
          _sale(id: '1', subtotal: 100, total: 100, paid: 130),
        ],
      ),
    );

    expect(find.text('مدفوع زيادة'), findsOneWidget);
    expect(find.text('30.00 ج.م'), findsOneWidget);
  });
}
