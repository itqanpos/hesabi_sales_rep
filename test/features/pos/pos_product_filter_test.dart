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

  // قرار محمد: الشاشة تفتح فاضية. الفلتر الخام نفسه بيرجّع فاضي على الاستعلام
  // الفاضي، مش الكتالوج — عشان أي مستدعي جديد مايرجّعش سلوك PR #99.
  test('an empty query returns nothing, not the catalogue', () {
    expect(visibleProducts('', all), isEmpty);
    expect(visibleProducts('   ', all), isEmpty);
    expect(visibleProducts('\u200f', all), isEmpty);
  });

  test('matches name, barcode and sku', () {
    expect(visibleProducts('زيت', all).single.name, 'زيت عافية 1 لتر');
    expect(visibleProducts('6221001', all).single.name, 'زيت عافية 1 لتر');
    expect(visibleProducts('OIL-1', all).single.name, 'زيت عافية 1 لتر');
  });

  test('الأرقام العربية-الهندية واللاتينية بتلاقي نفس الصنف', () {
    // QA 515: البحث بـ«1» رجّع لا يوجد نتائج والأصناف مكتوبة بـ«1».
    expect(visibleProducts('1', all).length, 2);
    expect(visibleProducts('١', all).length, 2);
    expect(visibleProducts('۱', all).length, 2); // فارسية
  });

  test('المسافات الزيادة والتشكيل ما بيمنعوش المطابقة', () {
    expect(visibleProducts('زيت   عافية', all).single.name, 'زيت عافية 1 لتر');
    expect(visibleProducts('زَيْت', all).single.name, 'زيت عافية 1 لتر');
  });

  test('no match is an empty list', () {
    expect(visibleProducts('حاجة مش موجودة', all), isEmpty);
  });

  // ── مصدر الكتالوج: عهدة ولا مخزن ────────────────────────────────────────
  //
  // قرار محمد: مندوب بلا عهدة يبيع من مخزن الفرع مباشرة، بس التسمية والشارة
  // بتفرّق. الباج القديم كان بيعرض كتالوج الفرع تحت «أصناف عهدتك».

  test('the section opens empty until the rep searches', () {
    expect(catalogueSearchResults(query: '', all: all), isEmpty,
        reason: 'الشاشة بتفتح من غير قائمة أصناف');
    expect(catalogueSearchResults(query: '   ', all: all), isEmpty);
    expect(
      catalogueSearchResults(query: 'زيت', all: all).single.name,
      'زيت عافية 1 لتر',
    );
    expect(
      catalogueSearchResults(query: '6221001', all: all).single.name,
      'زيت عافية 1 لتر',
      reason: 'الباركود بيروح لخانة البحث، فالنتيجة تطلع بنفس الطريق',
    );
  });

  test('كتالوج المخزن بيتعرض زي كتالوج العهدة', () {
    // مندوب بلا عهدة بيشوف أصناف المخزن ويبيع منها — البحث مش بيحجبها.
    final List<PosProduct> warehouse = <PosProduct>[
      _p('زيت عافية 1 لتر', barcode: '6221001'),
    ];
    expect(
      catalogueSearchResults(query: 'زيت', all: warehouse).single.name,
      'زيت عافية 1 لتر',
    );
  });

  test('التسمية والشارة بيفرّقوا بين العهدة والمخزن', () {
    expect(isCustodyCatalogue('custody'), isTrue);
    expect(isCustodyCatalogue('branch'), isFalse);
    expect(isCustodyCatalogue('no_custody'), isFalse);
    expect(isCustodyCatalogue(null), isFalse,
        reason: 'مصدر مش معروف بيتعامل كمخزن، مش كعهدة');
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

  // ---------------------------------------------------------------------------
  // المصدر الفعّال: حالة العهدة بتحسم لما الصفوف ما تحملش المصدر
  // ---------------------------------------------------------------------------

  test('مندوب بلا عهدة = كتالوج المخزن مهما كان مصدر الصفوف', () {
    // الحالة اللي Mohamed شافها: كتالوج الفرع وصل من غير عمود المصدر.
    expect(
      effectiveCatalogueSource(serverSource: null, hasCustody: false),
      'branch',
    );
    expect(
      effectiveCatalogueSource(serverSource: 'branch', hasCustody: false),
      'branch',
    );
    // وحتى لو الكاش القديم بيقول عهدة.
    expect(
      effectiveCatalogueSource(serverSource: 'custody', hasCustody: false),
      'branch',
    );
    expect(
      isCustodyCatalogue(
        effectiveCatalogueSource(serverSource: null, hasCustody: false),
      ),
      isFalse,
      reason: 'الشارة لازم تقول «مخزن» مش «عهدة»',
    );
  });

  test('مندوب عليه عهدة: مصدر السيرفر، وnull معناها عهدة', () {
    expect(
      effectiveCatalogueSource(serverSource: 'custody', hasCustody: true),
      'custody',
    );
    expect(
      effectiveCatalogueSource(serverSource: null, hasCustody: true),
      'custody',
      reason: 'نسخة قديمة على الجهاز من غير العمود، والمندوب عنده عهدة',
    );
  });

  test('مستخدم مش مندوب (مصدر مش معروف): ما بنخترعش حالة عهدة', () {
    // null = السؤال مش له معنى أو ما قدرناش نسأله: المدير بيفضل على كتالوج
    // الفرع زي الأول، وبيتعرض باسم «أصناف المخزن».
    expect(
      effectiveCatalogueSource(serverSource: 'branch', hasCustody: null),
      'branch',
    );
    expect(
      effectiveCatalogueSource(serverSource: null, hasCustody: null),
      isNull,
    );
    expect(
      isCustodyCatalogue(
        effectiveCatalogueSource(serverSource: null, hasCustody: null),
      ),
      isFalse,
    );
  });

  test('الهمزات والألف بتتوحّد: «ارز» بيلاقي «أرز»', () {
    final List<PosProduct> products = <PosProduct>[
      _p('أرز مصري 1 كجم'),
      _p('إبريق شاي'),
      _p('آلة حاسبة'),
    ];
    expect(visibleProducts('ارز', products).single.name, 'أرز مصري 1 كجم');
    expect(visibleProducts('ابريق', products).single.name, 'إبريق شاي');
    expect(visibleProducts('اله حاسبة', products).single.name, 'آلة حاسبة');
  });

  test('التاء المربوطة والهاء بتتوحّد', () {
    final List<PosProduct> products = <PosProduct>[_p('علبة شاي')];
    expect(visibleProducts('علبه', products).single.name, 'علبة شاي');
    expect(visibleProducts('علبة', products).single.name, 'علبة شاي');
  });

  test('الياء والألف المقصورة بتتوحّد', () {
    final List<PosProduct> products = <PosProduct>[_p('شاى العروسة')];
    expect(visibleProducts('شاي', products).single.name, 'شاى العروسة');
  });

  test('توحيد الحروف مش بيبوّظ مطابقة الباركود', () {
    final List<PosProduct> products = <PosProduct>[
      _p('أرز', barcode: '6221000100001'),
    ];
    expect(visibleProducts('6221000100001', products).single.name, 'أرز');
    expect(visibleProducts('6221000100002', products), isEmpty);
  });
}
