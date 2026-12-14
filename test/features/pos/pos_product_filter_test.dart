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

  test('the raw filter matches everything on an empty query', () {
    expect(visibleProducts('', all), all);
    expect(visibleProducts('   ', all), all);
  });

  test('matches name, barcode and sku', () {
    expect(visibleProducts('زيت', all).single.name, 'زيت عافية 1 لتر');
    expect(visibleProducts('6221001', all).single.name, 'زيت عافية 1 لتر');
    expect(visibleProducts('OIL-1', all).single.name, 'زيت عافية 1 لتر');
  });

  test('no match is an empty list', () {
    expect(visibleProducts('حاجة مش موجودة', all), isEmpty);
  });

  // ── مصدر الكتالوج: عهدة ولا فرع ─────────────────────────────────────────
  //
  // الباج: السيرفر بيرجّع كتالوج الفرع لمندوب من غير عهدة، والشاشة كانت
  // بتعرضه تحت «أصناف عهدتك» بشارة «متاح» — يعني أرصدة مخزن الفرع باسم العهدة.

  test('the section opens empty until the rep searches', () {
    expect(
      custodySearchResults(query: '', all: all, source: 'custody'),
      isEmpty,
      reason: 'الشاشة بتفتح من غير قائمة أصناف',
    );
    expect(
      custodySearchResults(query: '   ', all: all, source: 'custody'),
      isEmpty,
    );
    expect(
      custodySearchResults(query: 'زيت', all: all, source: 'custody')
          .single
          .name,
      'زيت عافية 1 لتر',
    );
    expect(
      custodySearchResults(query: '6221001', all: all, source: 'custody')
          .single
          .name,
      'زيت عافية 1 لتر',
      reason: 'الباركود بيروح لخانة البحث، فالنتيجة تطلع بنفس الطريق',
    );
  });

  test('a branch catalogue is not shown under the search', () {
    expect(
      custodySearchResults(query: 'زيت', all: all, source: 'branch'),
      isEmpty,
      reason: 'مندوب من غير عهدة بياخد كتالوج الفرع من السيرفر',
    );
    expect(
      custodySearchResults(query: '6221001', all: all, source: 'branch'),
      isEmpty,
    );
  });

  test('a no_custody source behaves like branch', () {
    expect(
      custodySearchResults(query: 'زيت', all: all, source: 'no_custody'),
      isEmpty,
    );
  });

  test('an unknown source still searches the rep catalogue', () {
    // نسخة قديمة على الجهاز من غير العمود: البحث بيفضل شغال على كتالوج
    // المندوب زي الأول.
    expect(
      custodySearchResults(query: 'زيت', all: all, source: null).single.name,
      'زيت عافية 1 لتر',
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

  test('الباركود والكود تطابق تام، الاسم احتواء', () {
    // بادئة باركود مش باركود: لازم ما ترجّعش حاجة عشان ما نضيفش صنف غلط.
    expect(visibleProducts('6221', all), isEmpty);
    expect(visibleProducts('OIL', all), isEmpty);
    // الاسم بيتطابق بالاحتواء زي الأول.
    expect(visibleProducts('عافية', all).single.name, 'زيت عافية 1 لتر');
  });
}
