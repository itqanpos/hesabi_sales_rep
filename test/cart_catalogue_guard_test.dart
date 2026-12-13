import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/pos/domain/cart_catalogue_guard.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';

PosProduct _product({
  String id = 'p1',
  String name = 'صنف',
  double stockQty = 10,
  List<PosProductUnit> extraUnits = const <PosProductUnit>[],
}) {
  return PosProduct(
    id: id,
    name: name,
    defaultUnitId: 'u-base',
    defaultUnitName: 'قطعة',
    defaultPrice: 10,
    stockQty: stockQty,
    extraUnits: extraUnits,
  );
}

PosCartLine _line({
  String productId = 'p1',
  String productName = 'صنف',
  String unitId = 'u-base',
  double quantity = 1,
}) {
  return PosCartLine(
    productId: productId,
    productName: productName,
    unitId: unitId,
    unitName: 'قطعة',
    quantity: quantity,
    unitPrice: 10,
  );
}

void main() {
  test('سطر داخل العهدة مش بيولّد أي مشكلة', () {
    expect(
      cartCatalogueIssues(
        lines: <PosCartLine>[_line(quantity: 3)],
        catalogue: <PosProduct>[_product(stockQty: 10)],
      ),
      isEmpty,
    );
  });

  test('الكمية المساوية للمتاح بتعدي', () {
    expect(
      cartCatalogueIssues(
        lines: <PosCartLine>[_line(quantity: 10)],
        catalogue: <PosProduct>[_product(stockQty: 10)],
      ),
      isEmpty,
    );
  });

  test('صنف مش في الكتالوج بيتمنع برسالة عربية', () {
    final List<CartCatalogueIssue> issues = cartCatalogueIssues(
      lines: <PosCartLine>[_line(productId: 'ghost', productName: 'شيبسي')],
      catalogue: <PosProduct>[_product()],
    );
    expect(issues, hasLength(1));
    expect(issues.single.kind, CartCatalogueIssueKind.notInCatalogue);
    expect(issues.single.productName, 'شيبسي');
    expect(issues.single.message, contains('مش في عهدتك'));
  });

  test('كمية أكبر من المتاح بتتمنع', () {
    final List<CartCatalogueIssue> issues = cartCatalogueIssues(
      lines: <PosCartLine>[_line(quantity: 12)],
      catalogue: <PosProduct>[_product(stockQty: 10)],
    );
    expect(issues, hasLength(1));
    expect(issues.single.kind, CartCatalogueIssueKind.overStock);
    expect(issues.single.message, contains('10'));
    expect(issues.single.message, contains('12'));
  });

  test('سطرين لنفس الصنف بوحدتين بيتجمعوا قبل المقارنة', () {
    // عبوة = 12 قطعة، فعبوة + 1 قطعة = 13 من أصل 10.
    final PosProduct product = _product(
      stockQty: 10,
      extraUnits: const <PosProductUnit>[
        PosProductUnit(
          unitId: 'u-box',
          unitName: 'عبوة',
          conversionFactor: 12,
        ),
      ],
    );
    final List<CartCatalogueIssue> issues = cartCatalogueIssues(
      lines: <PosCartLine>[
        _line(unitId: 'u-box', quantity: 1),
        _line(unitId: 'u-base', quantity: 1),
      ],
      catalogue: <PosProduct>[product],
    );
    expect(issues, hasLength(1));
    expect(issues.single.kind, CartCatalogueIssueKind.overStock);
    expect(issues.single.message, contains('13'));
  });

  test('سطرين لنفس الصنف تحت المتاح مع بعض مش بيتمنعوا', () {
    final PosProduct product = _product(
      stockQty: 10,
      extraUnits: const <PosProductUnit>[
        PosProductUnit(unitId: 'u-box', unitName: 'عبوة', conversionFactor: 6),
      ],
    );
    expect(
      cartCatalogueIssues(
        lines: <PosCartLine>[
          _line(unitId: 'u-box', quantity: 1),
          _line(unitId: 'u-base', quantity: 2),
        ],
        catalogue: <PosProduct>[product],
      ),
      isEmpty,
    );
  });

  test('وحدة مش معروفة على الصنف بتتعامل كوحدة أساسية', () {
    // السلة القديمة ممكن يكون فيها unit_id اتشال من الكتالوج؛ منقارنش بمعامل
    // غلط، بنقارن بالكمية زي ما هي.
    final List<CartCatalogueIssue> issues = cartCatalogueIssues(
      lines: <PosCartLine>[_line(unitId: 'u-old', quantity: 11)],
      catalogue: <PosProduct>[_product(stockQty: 10)],
    );
    expect(issues, hasLength(1));
    expect(issues.single.kind, CartCatalogueIssueKind.overStock);
  });

  test('كل المشاكل بتترجع مع بعض، مش أول واحدة بس', () {
    final List<CartCatalogueIssue> issues = cartCatalogueIssues(
      lines: <PosCartLine>[
        _line(productId: 'ghost', productName: 'شيبسي'),
        _line(quantity: 20),
      ],
      catalogue: <PosProduct>[_product(stockQty: 10)],
    );
    expect(issues, hasLength(2));
  });
}
