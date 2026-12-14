// الباركود الكامل بيضيف الصنف لوحده، والنص الجزئي بيسيب نتايج البحث.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';

PosProduct _p(String id, {String? barcode, String? sku}) => PosProduct(
      id: id,
      name: 'صنف $id',
      defaultUnitId: 'u1',
      defaultUnitName: 'كيلو',
      defaultPrice: 10,
      barcode: barcode,
      sku: sku,
      stockQty: 10,
      extraUnits: const <PosProductUnit>[],
    );

/// نفس شرط الإضافة التلقائية في الشاشة: تطابق كامل مع صنف واحد بالظبط.
List<PosProduct> exactMatches(List<PosProduct> all, String raw) {
  final String value = raw.trim();
  if (value.isEmpty) return const <PosProduct>[];
  return all
      .where((PosProduct p) =>
          (p.barcode ?? '').trim() == value || (p.sku ?? '').trim() == value)
      .toList(growable: false);
}

void main() {
  final List<PosProduct> all = <PosProduct>[
    _p('1', barcode: '6221031001234'),
    _p('2', barcode: '6221031009999'),
    _p('3', sku: 'SKU-7'),
  ];

  test('باركود كامل بيطابق صنف واحد', () {
    expect(exactMatches(all, '6221031001234').single.id, '1');
  });

  test('باركود جزئي ما بيضيفش', () {
    expect(exactMatches(all, '6221031'), isEmpty);
  });

  test('كود الصنف (SKU) بيتعامل زي الباركود', () {
    expect(exactMatches(all, 'SKU-7').single.id, '3');
  });

  test('مسافات حوالين الباركود ما تمنعش الإضافة', () {
    expect(exactMatches(all, '  6221031009999 ').single.id, '2');
  });

  test('نص فاضي ما بيعملش حاجة', () {
    expect(exactMatches(all, '   '), isEmpty);
  });
}
