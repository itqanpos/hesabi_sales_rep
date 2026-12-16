// test/invoice_totals_card_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';
import 'package:hesabi_sales_rep/features/sales/presentation/widgets/invoice_totals_card.dart';

SaleDetail _sale({
  String? customerId = 'c1',
  double total = 85.73,
  double? subtotal,
  double discount = 0,
  double taxAmount = 0,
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
    subtotal: subtotal ?? total,
    discount: discount,
    taxAmount: taxAmount,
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
      'المجموع الفرعي', '82.35 ج.م',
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
      'المجموع الفرعي', '85.73 ج.م',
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

    // المجموع الفرعي + الإجمالي + المدفوع
    expect(find.text('82.35 ج.م'), findsNWidgets(3));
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
    expect(find.text('85.73 ج.م'), findsNWidgets(3)); // الفرعي + الإجمالي + المدفوع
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

  testWidgets('فاتورة بخصم: المجموع الفرعي قبل الخصم وسطر الخصم ظاهر',
      (tester) async {
    // INV-2026-5357 اللي الـQA قفشها: بند 2 × 32 = 64، خصم 5، الإجمالي 59.
    await _pump(
      tester,
      InvoiceTotalsCard(
        sale: _sale(
          subtotal: 64,
          discount: 5,
          total: 59,
          paid: 59,
          previousBalance: 0,
          totalRequired: 59,
          paidAtSale: 59,
          newBalance: 0,
        ),
        payments: const <PaymentEntry>[
          PaymentEntry(method: 'cash', amount: 59),
        ],
      ),
    );

    expect(_texts(tester), <String>[
      'المجموع الفرعي', '64.00 ج.م',
      'خصم', '-5.00 ج.م',
      'إجمالي الفاتورة', '59.00 ج.م',
      'طريقة الدفع', 'نقدي',
      'المدفوع', '59.00 ج.م',
      'الرصيد الجديد', '0.00 ج.م',
    ]);
  });

  testWidgets('من غير خصم مفيش سطر خصم', (tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(
        sale: _sale(
          subtotal: 32,
          total: 32,
          paid: 32,
          previousBalance: 0,
          totalRequired: 32,
          paidAtSale: 32,
          newBalance: 0,
        ),
        payments: const <PaymentEntry>[
          PaymentEntry(method: 'cash', amount: 32),
        ],
      ),
    );

    expect(find.text('خصم'), findsNothing);
    expect(find.text('ضريبة'), findsNothing);
    expect(find.text('32.00 ج.م'), findsNWidgets(3));
  });

  testWidgets('الضريبة بتظهر بس لما تكون أكبر من صفر', (tester) async {
    await _pump(
      tester,
      InvoiceTotalsCard(
        sale: _sale(
          subtotal: 100,
          taxAmount: 14,
          total: 114,
          paid: 114,
          previousBalance: 0,
          totalRequired: 114,
          paidAtSale: 114,
          newBalance: 0,
        ),
        payments: const <PaymentEntry>[
          PaymentEntry(method: 'cash', amount: 114),
        ],
      ),
    );

    expect(_texts(tester), <String>[
      'المجموع الفرعي', '100.00 ج.م',
      'ضريبة', '14.00 ج.م',
      'إجمالي الفاتورة', '114.00 ج.م',
      'طريقة الدفع', 'نقدي',
      'المدفوع', '114.00 ج.م',
      'الرصيد الجديد', '0.00 ج.م',
    ]);
  });
}
