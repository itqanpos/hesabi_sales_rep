/// نتيجة إدخال كمية من الكاشير: القيمة اللي هتتطبق على السطر.
class QuantityInput {
  const QuantityInput({required this.applied, required this.clamped});

  /// الكمية اللي هتتكتب في السلة وفي الخانة.
  final double applied;

  /// `true` لو الرقم اللي اتكتب أكبر من المتاح فاتقصّ عليه.
  final bool clamped;
}

/// بتحوّل اللي الكاشير كتبه لكمية صالحة.
///
/// القاعدة: لو أكبر من المتاح → المتاح نفسه (مش رفض ولا رجوع لأول رقم)،
/// ولو صفر أو أقل → 1. الأرقام اللي مش رقم أصلاً مش بتوصل هنا (الخانة
/// بتسيبها زي ما هي لحد ما يتكتب رقم).
QuantityInput resolveQuantityInput({
  required double requested,
  required double? maxQuantity,
}) {
  if (maxQuantity != null && requested > maxQuantity) {
    return QuantityInput(applied: maxQuantity, clamped: true);
  }
  if (requested <= 0) {
    return QuantityInput(applied: 1, clamped: false);
  }
  return QuantityInput(applied: requested, clamped: false);
}
