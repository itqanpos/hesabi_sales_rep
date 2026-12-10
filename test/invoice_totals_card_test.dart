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
  testWidgets('بيعرض الستة سطور بترتيب المطبوع', (WidgetTester tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(
        sale: _sale(),
        previousBalance: 32.35,
        payments: const <PaymentEntry>[
          PaymentEntry(method: 'cash', amount: 118.08),
        ],
      ),
    );

    expect(_texts(tester), <String>[
      'إجمالي الفاتورة', '85.73 ج.م',
      'الرصيد السابق', '32.35 ج.م',
      'المطلوب', '118.08 ج.م',
      'طريقة الدفع', 'نقدي',
      'المدفوع', '118.08 ج.م',
      'الرصيد الجديد', '0.00 ج.م',
    ]);
  });

  testWidgets('من غير رصيد سابق مفيش سطر رصيد سابق',
      (WidgetTester tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(
        sale: _sale(total: 157.96, paid: 0, paymentStatus: 'unpaid'),
        previousBalance: 0,
        payments: const <PaymentEntry>[],
      ),
    );

    expect(find.text('الرصيد السابق'), findsNothing);
    expect(find.text('طريقة الدفع'), findsOneWidget);
    expect(find.text('آجل'), findsOneWidget);
    expect(find.text('157.96 ج.م'), findsNWidgets(3)); // الإجمالي + المطلوب + الرصيد الجديد
    expect(find.text('0.00 ج.م'), findsOneWidget); // المدفوع
    expect(find.text('الرصيد الجديد'), findsOneWidget);
  });

  testWidgets('لو دفعات الفاتورة مش مقروءة مبيخمنش طريقة الدفع',
      (WidgetTester tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(sale: _sale(), previousBalance: 0, payments: null),
    );

    expect(find.text('طريقة الدفع'), findsNothing);
    expect(find.text('آجل'), findsNothing);
    // المدفوع بيرجع لصف الفاتورة
    expect(find.text('85.73 ج.م'), findsNWidgets(3)); // الإجمالي + المطلوب + المدفوع
  });

  testWidgets('لو الرصيد السابق مش متاح بيقول كده صريح',
      (WidgetTester tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(sale: _sale(), previousBalance: null, payments: null),
    );

    expect(find.textContaining('الرصيد السابق مش متاح'), findsOneWidget);
  });

  testWidgets('دفعتين بطريقتين بيظهروا سطر لكل طريقة',
      (WidgetTester tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(
        sale: _sale(total: 100, paid: 100),
        previousBalance: 0,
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
    expect(find.text('100.00 ج.م'), findsNWidgets(3)); // الإجمالي + المطلوب + المدفوع
  });

  testWidgets('عميل نقدي من غير حساب مفيش رصيد جديد',
      (WidgetTester tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(
        sale: _sale(customerId: null, total: 78.50, paid: 78.50),
        previousBalance: null,
        payments: const <PaymentEntry>[
          PaymentEntry(method: 'cash', amount: 78.50),
        ],
      ),
    );

    expect(find.text('الرصيد الجديد'), findsNothing);
    expect(find.text('الرصيد السابق'), findsNothing);
  });
}
