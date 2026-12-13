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

  // ── مصدر الكتالوج: عهدة ولا فرع ─────────────────────────────────────────
  //
  // الباج: السيرفر بيرجّع كتالوج الفرع لمندوب من غير عهدة، والشاشة كانت
  // بتعرضه تحت «أصناف عهدتك» بشارة «متاح» — يعني أرصدة مخزن الفرع باسم العهدة.

  test('a custody catalogue is shown as it came', () {
    expect(
      custodyCatalogueProducts(query: '', all: all, source: 'custody'),
      all,
    );
    expect(
      custodyCatalogueProducts(query: 'زيت', all: all, source: 'custody')
          .single
          .name,
      'زيت عافية 1 لتر',
    );
  });

  test('a branch catalogue is not shown under «أصناف عهدتك»', () {
    expect(
      custodyCatalogueProducts(query: '', all: all, source: 'branch'),
      isEmpty,
      reason: 'مندوب من غير عهدة بياخد كتالوج الفرع من السيرفر',
    );
    expect(
      custodyCatalogueProducts(query: 'زيت', all: all, source: 'branch'),
      isEmpty,
      reason: 'البحث كمان مش بيعرض أصناف الفرع',
    );
  });

  test('a no_custody source behaves like branch', () {
    expect(
      custodyCatalogueProducts(query: '', all: all, source: 'no_custody'),
      isEmpty,
    );
  });

  test('an unknown source keeps the old behaviour', () {
    // نسخة قديمة على الجهاز من غير العمود: مش بنفضّي الشاشة على مندوب عهدته
    // شغالة.
    expect(
      custodyCatalogueProducts(query: '', all: all, source: null),
      all,
    );
    expect(catalogueSourceIsNotCustody(null), isFalse);
    expect(catalogueSourceIsNotCustody('custody'), isFalse);
    expect(catalogueSourceIsNotCustody('branch'), isTrue);
    expect(catalogueSourceIsNotCustody('no_custody'), isTrue);
  });

  test('the row source is read from the RPC payload', () {
    final PosProduct p = PosProduct.fromJson(<String, dynamic>{
      'product_id': 'p1',
      'product_name': 'أرز',
      'default_unit_id': 'u1',
      'default_unit_name': 'شيكارة',
      'default_price': 850,
      'stock_qty': 7,
      'extra_units': <Object?>[],
      'catalogue_source': 'custody',
    });
    expect(p.catalogueSource, 'custody');
    expect(p.stockQty, 7);
  });
}
