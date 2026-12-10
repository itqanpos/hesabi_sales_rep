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
  double? previousBalance,
  double? totalRequired,
  double? paidAtSale,
  double? newBalance,
  bool snapshot = true,
}) {
  return SaleDetail(
    id: 's1',
    invoiceNumber: 'INV-2026-0127',
    customerId: customerId,
    customerName: 'أحمد محمود السيد',
    saleDate: DateTime(2026, 12, 10, 8, 37),
    status: 'confirmed',
    paymentStatus: paymentStatus,
    subtotal: total,
    discount: 0,
    taxAmount: 0,
    total: total,
    paidAmount: paid,
    items: const <SaleItemLine>[],
    previousBalance: previousBalance,
    totalRequired: totalRequired,
    paidAtSale: paidAtSale,
    newBalance: newBalance,
    balanceSnapshotAt: snapshot ? DateTime(2026, 12, 10, 8, 37) : null,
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
  testWidgets('رصيد سابق صفر: مفيش سطر رصيد سابق ولا مطلوب', (tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(
        sale: _sale(
          total: 82.35,
          paid: 82.35,
          previousBalance: 0,
          totalRequired: 82.35,
          paidAtSale: 82.35,
          newBalance: 0,
        ),
        payments: const <PaymentEntry>[
          PaymentEntry(method: 'cash', amount: 82.35),
        ],
      ),
    );

    expect(_texts(tester), <String>[
      'إجمالي الفاتورة', '82.35 ج.م',
      'طريقة الدفع', 'نقدي',
      'المدفوع', '82.35 ج.م',
      'الرصيد الجديد', '0.00 ج.م',
    ]);
  });

  testWidgets('رصيد سابق حقيقي: الستة سطور زي المطبوع', (tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(
        sale: _sale(
          total: 85.73,
          paid: 85.73,
          previousBalance: 32.35,
          totalRequired: 118.08,
          paidAtSale: 118.08,
          newBalance: 0,
        ),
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

  testWidgets('الأرقام من الـsnapshot مش من الدفعات الحالية', (tester) async {
    // دفعة اتسجلت بعد البيع بقت 90، لكن الفاتورة متجمّدة على 82.35.
    await _pump(
      tester,
      InvoiceTotalsCard(
        sale: _sale(
          total: 82.35,
          paid: 82.35,
          previousBalance: 0,
          totalRequired: 82.35,
          paidAtSale: 82.35,
          newBalance: 0,
        ),
        payments: const <PaymentEntry>[
          PaymentEntry(method: 'cash', amount: 90),
        ],
      ),
    );

    expect(find.text('82.35 ج.م'), findsNWidgets(2)); // الإجمالي + المدفوع
    expect(find.text('90.00 ج.م'), findsNothing);
  });

  testWidgets('فاتورة قديمة بدون snapshot: أرقام الفاتورة بس + تنبيه',
      (tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(sale: _sale(snapshot: false), payments: null),
    );

    expect(find.text('الرصيد السابق'), findsNothing);
    expect(find.text('المطلوب'), findsNothing);
    expect(find.text('الرصيد الجديد'), findsNothing);
    expect(find.textContaining('مش محفوظة'), findsOneWidget);
    expect(find.text('85.73 ج.م'), findsNWidgets(2)); // الإجمالي + المدفوع
  });

  testWidgets('عميل نقدي بدون snapshot: مفيش تنبيه ولا رصيد جديد',
      (tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(
        sale: _sale(customerId: null, snapshot: false),
        payments: const <PaymentEntry>[
          PaymentEntry(method: 'cash', amount: 85.73),
        ],
      ),
    );

    expect(find.textContaining('مش محفوظة'), findsNothing);
    expect(find.text('الرصيد الجديد'), findsNothing);
    expect(find.text('نقدي'), findsOneWidget);
  });
}
