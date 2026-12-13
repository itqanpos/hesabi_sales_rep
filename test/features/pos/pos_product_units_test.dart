// test/features/pos/pos_product_units_test.dart
//
// وحدة البيع: منتج بوحدة واحدة بيتضاف للسلة على طول من غير شيت اختيار،
// ومنتج بأكتر من وحدة بيفضل يفتح الشيت.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';

PosProduct _product({List<PosProductUnit> extra = const <PosProductUnit>[]}) =>
    PosProduct(
      id: 'p1',
      name: 'أرز',
      defaultUnitId: 'u1',
      defaultUnitName: 'كيس',
      defaultPrice: 850,
      minPrice: 800,
      maxPrice: 900,
      barcode: '6221001',
      sku: 'RICE-1',
      stockQty: 7,
      extraUnits: extra,
    );

void main() {
  test('a product with one unit has a single unit to add directly', () {
    final PosProduct p = _product();
    expect(p.hasMultipleUnits, isFalse);

    final PosProductUnit? unit = p.singleUnit;
    expect(unit, isNotNull);
    expect(unit!.unitId, 'u1');
    expect(unit.unitName, 'كيس');
    expect(unit.isBase, isTrue);
    expect(unit.effectivePrice(p.defaultPrice), 850);
    expect(unit.effectiveMin(p.minPrice), 800);
    expect(unit.effectiveMax(p.maxPrice), 900);
  });

  test('a product with an extra unit still asks which unit', () {
    final PosProduct p = _product(extra: <PosProductUnit>[
      const PosProductUnit(
        unitId: 'u2',
        unitName: 'كرتونة',
        conversionFactor: 10,
        sellingPrice: 8000,
      ),
    ]);
    expect(p.hasMultipleUnits, isTrue);
    expect(p.singleUnit, isNull, reason: 'الشيت بيفضل يظهر');

    // والوحدة الأساسية لسه أول واحدة في الشيت.
    expect(p.allUnits, hasLength(2));
    expect(p.allUnits.first.isBase, isTrue);
    expect(p.allUnits.first.unitId, 'u1');
    expect(p.allUnits.last.effectivePrice(p.defaultPrice), 8000);
  });

  test('the single unit is the base unit read from the RPC payload', () {
    final PosProduct p = PosProduct.fromJson(<String, dynamic>{
      'product_id': 'p2',
      'product_name': 'سكر',
      'default_unit_id': 'u9',
      'default_unit_name': 'شيكارة',
      'default_price': 1200,
      'stock_qty': 3,
      'extra_units': <Object?>[],
      'catalogue_source': 'custody',
    });
    expect(p.singleUnit?.unitId, 'u9');
    expect(p.singleUnit?.effectivePrice(p.defaultPrice), 1200);
  });
}
