// test/sale_payload_test.dart
//
// الأرجل اللي بتتبعت للقاعدة لازم تساوي إجمالي الفاتورة على الأكثر: أي زيادة
// عليها هي سداد رصيد قديم وبيتسجل كدفعة رصيد لوحدها. لما كانت بتتبعت بمبالغها
// الكاملة، الجزء الزايد اتسجل مرتين في الكاش (INV-2026-0148: 413.50 + 78.98).

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/pos/domain/sale_payload.dart';

Map<String, Object?> payload({
  required List<PaymentEntryLeg> payments,
  required double paidAmount,
}) =>
    buildRepSalePayload(
      customerId: 'c1',
      items: <Map<String, Object?>>[
        <String, Object?>{
          'product_id': 'p1',
          'unit_id': 'u1',
          'quantity': 1,
          'unit_price': paidAmount,
        },
      ],
      payments: payments,
      paidAmount: paidAmount,
      discount: 0,
    );

List<Map<String, Object?>> legsOf(Map<String, Object?> p) =>
    (p['payments'] as List<dynamic>).cast<Map<String, Object?>>();

double legsTotal(Map<String, Object?> p) =>
    legsOf(p).fold<double>(0, (s, l) => s + (l['amount'] as double));

void main() {
  test('دفعة أكبر من الفاتورة بتتسقف عند إجماليها (رصيد قديم 78.98)', () {
    final Map<String, Object?> p = payload(
      payments: <PaymentEntryLeg>[
        const PaymentEntryLeg(method: 'cash', amount: 413.50),
      ],
      paidAmount: 334.52,
    );

    expect(legsOf(p).length, 1);
    expect(legsOf(p).single['amount'] as double, closeTo(334.52, 0.001));
    expect(legsOf(p).single['payment_method'], 'cash');
    expect(legsTotal(p), closeTo(334.52, 0.001));
    expect(p['paid_amount'], 334.52);
  });

  test('الدفع المقسوم بيتوزّع بالترتيب وآخر رجل تاخد الباقي', () {
    final Map<String, Object?> p = payload(
      payments: <PaymentEntryLeg>[
        const PaymentEntryLeg(method: 'cash', amount: 200),
        const PaymentEntryLeg(method: 'card', amount: 213.50),
      ],
      paidAmount: 334.52,
    );

    final List<double> amounts =
        legsOf(p).map((l) => l['amount'] as double).toList();
    expect(amounts.length, 2);
    expect(amounts[0], closeTo(200, 0.001));
    // آخر رجل بتاخد الباقي: 334.52 - 200. الجمع العشري في Dart بيطلع فروق
    // 1e-14، وده مش فرق في الفلوس.
    expect(amounts[1], closeTo(134.52, 0.001));
    expect(legsOf(p).map((l) => l['payment_method']).toList(),
        <String>['cash', 'card']);
    expect(legsTotal(p), closeTo(334.52, 0.001));
  });

  test('دفعة مطابقة للفاتورة بتفضل زي ما هي', () {
    final Map<String, Object?> p = payload(
      payments: <PaymentEntryLeg>[
        const PaymentEntryLeg(method: 'cash', amount: 100),
        const PaymentEntryLeg(method: 'instapay', amount: 50),
      ],
      paidAmount: 150,
    );

    expect(legsOf(p).map((l) => l['amount'] as double).toList(),
        <double>[100, 50]);
    expect(p['payment_method'], 'cash');
  });

  test('بيعة آجلة: مفيش أرجل ومفيش طريقة دفع', () {
    final Map<String, Object?> p = payload(
      payments: const <PaymentEntryLeg>[],
      paidAmount: 0,
    );

    expect(p.containsKey('payments'), isFalse);
    expect(p['payment_method'], isNull);
    expect(p['paid_amount'], 0);
  });

  test('رجل بمبلغ صفر بتتشال ومش بتوقف اللي بعدها', () {
    final Map<String, Object?> p = payload(
      payments: <PaymentEntryLeg>[
        const PaymentEntryLeg(method: 'cash', amount: 0),
        const PaymentEntryLeg(method: 'card', amount: 90),
      ],
      paidAmount: 90,
    );

    expect(legsOf(p).length, 1);
    expect(legsOf(p).single['payment_method'], 'card');
    expect(legsOf(p).single['amount'], 90);
  });
}
