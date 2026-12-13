// lib/features/pos/domain/pos_product_filter.dart

import 'pos_models.dart';

/// الأصناف اللي تتعرض في شاشة البيع لخانة بحث معيّنة.
///
/// قبل كده البحث الفاضي كان بيرجّع قائمة فاضية، فالمندوب كان بيفتح الشاشة
/// على سلة فاضية ومفيش كتالوج قدامه، ويحتاج يكتب حرف عشان يشوف حاجة. دلوقتي
/// الفاضي معناه كل أصناف عهدته (الكتالوج اللي جاي من get_rep_pos_catalogue).
///
/// المطابقة بالاسم أو الباركود أو الكود، وبتتجاهل حالة الحروف.
List<PosProduct> visibleProducts(String query, List<PosProduct> all) {
  final String q = query.trim().toLowerCase();
  if (q.isEmpty) return all;
  return all.where((PosProduct p) {
    return p.name.toLowerCase().contains(q) ||
        (p.barcode ?? '').toLowerCase().contains(q) ||
        (p.sku ?? '').toLowerCase().contains(q);
  }).toList();
}
