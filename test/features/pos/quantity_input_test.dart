import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/quantity_input.dart';

void main() {
  group('resolveQuantityInput', () {
    test('رقم أكبر من المتاح بيتقص على المتاح', () {
      final QuantityInput r =
          resolveQuantityInput(requested: 999999, maxQuantity: 22);
      expect(r.applied, 22);
      expect(r.clamped, isTrue);
    });

    test('23 والمتاح 22 → 22 (مش 2)', () {
      final QuantityInput r =
          resolveQuantityInput(requested: 23, maxQuantity: 22);
      expect(r.applied, 22);
      expect(r.clamped, isTrue);
    });

    test('22 بالظبط بيمر زي ما هو', () {
      final QuantityInput r =
          resolveQuantityInput(requested: 22, maxQuantity: 22);
      expect(r.applied, 22);
      expect(r.clamped, isFalse);
    });

    test('صفر أو أقل بيبقى 1', () {
      expect(resolveQuantityInput(requested: 0, maxQuantity: 22).applied, 1);
      expect(resolveQuantityInput(requested: -3, maxQuantity: 22).applied, 1);
    });

    test('من غير سقف الكمية بتمر زي ما هي', () {
      final QuantityInput r =
          resolveQuantityInput(requested: 7.5, maxQuantity: null);
      expect(r.applied, 7.5);
      expect(r.clamped, isFalse);
    });

    test('كسور أعلى من المتاح بتتقص برضه', () {
      final QuantityInput r =
          resolveQuantityInput(requested: 22.4, maxQuantity: 22);
      expect(r.applied, 22);
      expect(r.clamped, isTrue);
    });
  });
}
