// lib/features/pos/domain/sale_payload.dart

/// رجل دفع زي ما الشاشة بتبنيها.
class PaymentEntryLeg {
  const PaymentEntryLeg({required this.method, required this.amount});
  final String method;
  final double amount;
}

/// بتبني `p_payload` لـ`create_rep_sale`.
///
/// `create_offline_sale` على القاعدة بيلف على `p_payload->'payments'` ويكتب
/// **كل رجل لوحدها**، ولو المصفوفة مش موجودة بيرجع لـ`payment_method` +
/// `paid_amount` كرجل واحدة.
///
/// قبل كده كنا بنبعت `payment_method` (أول طريقة) + الإجمالي بس، فالدفع
/// المقسوم (10 نقدي + 22 بطاقة) كان بيتسجل رجل نقدي واحدة بالإجمالي — وده
/// اللي ضيّع 22 بطاقة في INV-2026-0058/0059.
Map<String, Object?> buildRepSalePayload({
  required String? customerId,
  required List<Map<String, Object?>> items,
  required List<PaymentEntryLeg> payments,
  required double paidAmount,
  required double discount,
  String? notes,
}) {
  final List<Map<String, Object?>> legs = <Map<String, Object?>>[
    for (final PaymentEntryLeg p in payments)
      if (p.amount > 0)
        <String, Object?>{'amount': p.amount, 'payment_method': p.method},
  ];

  return <String, Object?>{
    'customer_id': customerId,
    'items': items,
    // الطريقة الواحدة بتفضل موجودة كـfallback للقاعدة القديمة.
    'payment_method': legs.isEmpty ? null : legs.first['payment_method'],
    'paid_amount': paidAmount,
    'discount': discount,
    'notes': notes,
    // الأرجل كاملة — القاعدة بتستخدمها لو موجودة.
    if (legs.isNotEmpty) 'payments': legs,
  };
}
