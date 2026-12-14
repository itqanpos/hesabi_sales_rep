import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/sale_payload.dart';

void main() {
  final List<Map<String, Object?>> items = <Map<String, Object?>>[
    <String, Object?>{'product_id': 'p1', 'unit_id': 'u1', 'quantity': 1, 'unit_price': 32.0},
  ];

  test('10 نقدي + 22 بطاقة → رجلين في p_payload', () {
    final Map<String, Object?> payload = buildRepSalePayload(
      customerId: null,
      items: items,
      payments: const <PaymentEntryLeg>[
        PaymentEntryLeg(method: 'cash', amount: 10),
        PaymentEntryLeg(method: 'card', amount: 22),
      ],
      paidAmount: 32,
      discount: 0,
    );

    final List<Object?> legs = payload['payments']! as List<Object?>;
    expect(legs, hasLength(2));
    final Map<String, Object?> cash = (legs[0] as Map).cast<String, Object?>();
    final Map<String, Object?> card = (legs[1] as Map).cast<String, Object?>();
    expect(cash['payment_method'], 'cash');
    expect(cash['amount'], 10.0);
    expect(card['payment_method'], 'card');
    expect(card['amount'], 22.0);
    // الطريقة الواحدة بتفضل موجودة للقاعدة القديمة.
    expect(payload['payment_method'], 'cash');
    expect(payload['paid_amount'], 32);
  });

  test('دفعة واحدة نقدي → رجل واحدة', () {
    final Map<String, Object?> payload = buildRepSalePayload(
      customerId: null,
      items: items,
      payments: const <PaymentEntryLeg>[
        PaymentEntryLeg(method: 'cash', amount: 32),
      ],
      paidAmount: 32,
      discount: 0,
    );
    expect((payload['payments']! as List<Object?>), hasLength(1));
  });

  test('آجل (مفيش أرجل) → مفتاح payments مش موجود', () {
    final Map<String, Object?> payload = buildRepSalePayload(
      customerId: 'c1',
      items: items,
      payments: const <PaymentEntryLeg>[],
      paidAmount: 0,
      discount: 0,
    );
    expect(payload.containsKey('payments'), isFalse);
    expect(payload['payment_method'], isNull);
  });

  test('رجل بصفر بتتشال', () {
    final Map<String, Object?> payload = buildRepSalePayload(
      customerId: null,
      items: items,
      payments: const <PaymentEntryLeg>[
        PaymentEntryLeg(method: 'cash', amount: 0),
        PaymentEntryLeg(method: 'card', amount: 32),
      ],
      paidAmount: 32,
      discount: 0,
    );
    final List<Object?> legs = payload['payments']! as List<Object?>;
    expect(legs, hasLength(1));
    expect((legs.single as Map)['payment_method'], 'card');
  });
}
