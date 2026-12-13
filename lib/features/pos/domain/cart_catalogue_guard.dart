// lib/features/pos/domain/cart_catalogue_guard.dart

import 'pos_models.dart';

/// سبب واحد يمنع إتمام البيعة من الكتالوج اللي على الجهاز.
class CartCatalogueIssue {
  const CartCatalogueIssue({
    required this.productName,
    required this.kind,
    required this.message,
  });

  final String productName;
  final CartCatalogueIssueKind kind;

  /// نص جاهز للعرض على المندوب.
  final String message;
}

enum CartCatalogueIssueKind {
  /// الصنف مش في الكتالوج المحفوظ أصلًا (عهدة اتغيرت، أو كتالوج قديم).
  notInCatalogue,

  /// الكمية المطلوبة أكبر من المتاح في العهدة.
  overStock,
}

/// يفحص سلة قبل الدفع مقابل الكتالوج اللي على الجهاز.
///
/// الكتالوج بقى أصناف عهدة المندوب، والبيع الأوفلاين ممنوع يعتمد على السيرفر
/// إنه يرفض: لو المندوب باع صنف مش في عهدته، الفاتورة بتترفض وقت المزامنة
/// والفلوس تكون اتقبضت في الميدان. الفحص ده بيمنعها قبل ما تتحوّل لفاتورة.
///
/// الأصناف اللي في الكتالوج بتيجي بكمية العهدة بالوحدة الأساسية، والكمية في
/// السلة بالوحدة اللي المندوب اختارها، فبنحوّل الأول بالمعامل قبل المقارنة.
List<CartCatalogueIssue> cartCatalogueIssues({
  required List<PosCartLine> lines,
  required List<PosProduct> catalogue,
}) {
  final Map<String, PosProduct> byId = <String, PosProduct>{
    for (final PosProduct p in catalogue) p.id: p,
  };

  final List<CartCatalogueIssue> issues = <CartCatalogueIssue>[];
  // مجموع الكمية المطلوبة لكل صنف بالوحدة الأساسية: سطرين لنفس الصنف
  // بوحدتين مختلفتين لازم يتجمعوا قبل المقارنة بالمتاح.
  final Map<String, double> requestedBase = <String, double>{};

  for (final PosCartLine line in lines) {
    final PosProduct? product = byId[line.productId];
    if (product == null) {
      issues.add(CartCatalogueIssue(
        productName: line.productName,
        kind: CartCatalogueIssueKind.notInCatalogue,
        message: '«${line.productName}» مش في عهدتك. حدّث الأصناف وشيله من الفاتورة.',
      ));
      continue;
    }
    final double factor = _factorFor(product, line.unitId);
    requestedBase[product.id] =
        (requestedBase[product.id] ?? 0) + line.quantity * factor;
  }

  for (final MapEntry<String, double> entry in requestedBase.entries) {
    final PosProduct product = byId[entry.key]!;
    if (entry.value > product.stockQty + 0.0001) {
      issues.add(CartCatalogueIssue(
        productName: product.name,
        kind: CartCatalogueIssueKind.overStock,
        message: 'المتاح من «${product.name}» في عهدتك ${_fmt(product.stockQty)} '
            'والمطلوب ${_fmt(entry.value)}.',
      ));
    }
  }

  return issues;
}

/// معامل التحويل لوحدة السطر (1 للوحدة الأساسية).
double _factorFor(PosProduct product, String unitId) {
  for (final PosProductUnit unit in product.allUnits) {
    if (unit.unitId == unitId) {
      return unit.conversionFactor <= 0 ? 1 : unit.conversionFactor;
    }
  }
  return 1;
}

String _fmt(double value) {
  if (value == value.roundToDouble()) return value.toStringAsFixed(0);
  return value.toStringAsFixed(2);
}
