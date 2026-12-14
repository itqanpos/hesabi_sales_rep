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

/// الكتالوج اللي السيرفر رجّعه مش عهدة المندوب.
///
/// `get_rep_pos_catalogue` بترجّع كتالوج الفرع لمندوب `warehouse_id` بتاعه
/// فاضي (`no_custody`)، وملف الـSQL المرافق بيخلّي الحالة دي ترجّع صفر أصناف
/// و مصدر `no_custody`. الاتنين معناهم واحد على الشاشة: مفيش عهدة، فمفيش
/// أصناف تتعرض تحت «أصناف عهدتك».
///
/// `null` (مصدر مش معروف) مش منها: ده كتالوج على الجهاز من نسخة قديمة، وبنعامله
/// زي الأول عشان ما نفضّيش الشاشة على مندوب عهدته شغالة.
bool catalogueSourceIsNotCustody(String? source) =>
    source == 'branch' || source == 'no_custody';

/// أصناف عهدة المندوب اللي تتعرض في شاشة البيع.
///
/// البحث الفاضي معناه كل أصناف العهدة: المندوب بيفتح الشاشة فيشوف اللي معاه
/// على طول، بدل ما يكتب حرف الأول عشان يعرف عنده إيه. البحث بيفلتر نفس
/// القائمة.
///
/// (كانت الفاضي بترجّع قائمة فاضية لفترة، والشاشة كانت بتعرض سطر «أصناف عهدتك
/// هتظهر هنا لما تبحث»؛ ده اتشال بقرار إن الشاشة لازم تعرض العهدة من أول
/// فتحة.)
///
/// وبترجع فاضية لما الكتالوج جاي من الفرع: القسم اسمه عهدة، والرصيد اللي
/// بيتعرض جنب كل صنف لازم يكون رصيد العهدة، مش رصيد مخزن الفرع.
List<PosProduct> custodySearchResults({
  required String query,
  required List<PosProduct> all,
  required String? source,
}) {
  if (catalogueSourceIsNotCustody(source)) return const <PosProduct>[];
  return visibleProducts(query, all);
}
