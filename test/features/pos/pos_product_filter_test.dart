// test/features/pos/pos_product_filter_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_product_filter.dart';

PosProduct _p(String name, {String? barcode, String? sku}) => PosProduct(
      id: name,
      name: name,
      defaultUnitId: 'u1',
      defaultUnitName: 'قطعة',
      defaultPrice: 10,
      minPrice: null,
      maxPrice: null,
      barcode: barcode,
      sku: sku,
      stockQty: 5,
      extraUnits: const <PosProductUnit>[],
    );

void main() {
  final List<PosProduct> all = <PosProduct>[
    _p('زيت عافية 1 لتر', barcode: '6221001', sku: 'OIL-1'),
    _p('سكر السكر 1 كجم'),
  ];

  test('an empty query shows the whole custody catalogue', () {
    expect(visibleProducts('', all), all);
    expect(visibleProducts('   ', all), all);
  });

  test('matches name, barcode and sku', () {
    expect(visibleProducts('زيت', all).single.name, 'زيت عافية 1 لتر');
    expect(visibleProducts('6221', all).single.name, 'زيت عافية 1 لتر');
    expect(visibleProducts('oil-1', all).single.name, 'زيت عافية 1 لتر');
  });

  test('no match is an empty list', () {
    expect(visibleProducts('حاجة مش موجودة', all), isEmpty);
  });
}
