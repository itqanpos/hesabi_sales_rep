// test/invoice_totals_card_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';
import 'package:hesabi_sales_rep/features/sales/presentation/widgets/invoice_totals_card.dart';

SaleDetail _sale({
  String? customerId = 'c1',
  double total = 85.73,
  double paid = 85.73,
  String paymentStatus = 'paid',
}) {
  return SaleDetail(
    id: 's1',
    invoiceNumber: 'INV-2026-0126',
    customerId: customerId,
    customerName: 'أحمد محمود السيد',
    saleDate: DateTime(2026, 12, 10, 9, 47),
    status: 'confirmed',
    paymentStatus: paymentStatus,
    subtotal: total,
    discount: 0,
    taxAmount: 0,
    total: total,
    paidAmount: paid,
    items: const <SaleItemLine>[],
  );
}

Future<void> _pump(WidgetTester tester, Widget card) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: card),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<String> _texts(WidgetTester tester) => <String>[
      for (final Element e in find.byType(Text).evaluate())
        (e.widget as Text).data ?? '',
    ];

void main() {
  testWidgets('بيعرض الإجمالي وطريقة الدفع والمدفوع',
      (WidgetTester tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(
        sale: _sale(),
        payments: const <PaymentEntry>[
          PaymentEntry(method: 'cash', amount: 118.08),
        ],
      ),
    );

    expect(_texts(tester), <String>[
      'إجمالي الفاتورة', '85.73 ج.م',
      'طريقة الدفع', 'نقدي',
      'المدفوع', '118.08 ج.م',
    ]);
  });

  testWidgets('فاتورة آجلة بتظهر آجل والمتبقي كامل',
      (WidgetTester tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(
        sale: _sale(total: 157.96, paid: 0, paymentStatus: 'unpaid'),
        payments: const <PaymentEntry>[],
      ),
    );

    expect(find.text('طريقة الدفع'), findsOneWidget);
    expect(find.text('آجل'), findsOneWidget);
    expect(find.text('0.00 ج.م'), findsOneWidget); // المدفوع
    expect(find.text('المتبقي'), findsOneWidget);
    expect(find.text('157.96 ج.م'), findsNWidgets(2)); // الإجمالي + المتبقي
  });

  testWidgets('لو دفعات الفاتورة مش مقروءة مبيخمنش طريقة الدفع',
      (WidgetTester tester) async {
    await _pump(tester, InvoiceTotalsCard(sale: _sale(), payments: null));

    expect(find.text('طريقة الدفع'), findsNothing);
    expect(find.text('آجل'), findsNothing);
    expect(find.text('85.73 ج.م'), findsNWidgets(2)); // الإجمالي + المدفوع
  });

  testWidgets('دفعتين بطريقتين بيظهروا سطر لكل طريقة',
      (WidgetTester tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(
        sale: _sale(total: 100, paid: 100),
        payments: const <PaymentEntry>[
          PaymentEntry(method: 'cash', amount: 60),
          PaymentEntry(method: 'instapay', amount: 40),
        ],
      ),
    );

    expect(find.text('نقدي'), findsOneWidget);
    expect(find.text('إنستاباي'), findsOneWidget);
    expect(find.text('60.00 ج.م'), findsOneWidget);
    expect(find.text('40.00 ج.م'), findsOneWidget);
    expect(find.text('100.00 ج.م'), findsNWidgets(2)); // الإجمالي + المدفوع
    expect(find.text('المتبقي'), findsNothing);
  });

  testWidgets('مفيش سطر رصيد سابق ولا رصيد جديد خالص',
      (WidgetTester tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(
        sale: _sale(),
        payments: const <PaymentEntry>[
          PaymentEntry(method: 'cash', amount: 85.73),
        ],
      ),
    );

    expect(find.text('الرصيد السابق'), findsNothing);
    expect(find.text('المطلوب'), findsNothing);
    expect(find.text('الرصيد الجديد'), findsNothing);
  });
}
