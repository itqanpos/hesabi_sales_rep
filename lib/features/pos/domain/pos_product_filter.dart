// lib/features/pos/domain/pos_product_filter.dart

import '../../../core/text/arabic_search.dart';
import 'pos_models.dart';

/// فهرس بحث جاهز لكتالوج واحد: التطبيع والهيكل بيتحسبوا **مرة واحدة** عند
/// تحميل الأصناف، مش مع كل حرف بيكتبه المندوب.
class ProductSearchIndex {
  ProductSearchIndex(List<PosProduct> products)
      : _names = <String, String>{},
        _skeletons = <String, String>{},
        _codes = <String, String>{},
        _list = products {
    for (final PosProduct p in products) {
      final String n = normalizeArabicForSearch(p.name);
      _names[p.id] = n;
      _skeletons[p.id] = arabicSearchSkeleton(n);
      _codes[p.id] = normalizeArabicForSearch(
        '${p.barcode ?? ''} ${p.sku ?? ''}',
      );
    }
  }

  final List<PosProduct> _list;
  final Map<String, String> _names;
  final Map<String, String> _skeletons;
  final Map<String, String> _codes;

  /// نتيجة بحث واحدة: الصنف وترتيبه (أقل = أول).
  List<PosProduct> search(String query) {
    final String q = normalizeArabicForSearch(query);
    if (q.isEmpty) return _list;
    final String qSkeleton = arabicSearchSkeleton(q);
    final List<(int, int, PosProduct)> scored = <(int, int, PosProduct)>[];
    for (int i = 0; i < _list.length; i++) {
      final PosProduct p = _list[i];
      final String name = _names[p.id] ?? '';
      final String code = _codes[p.id] ?? '';
      int? rank;
      // كود/باركود: تطابق تام — «6221» مش باركود، وبادئة باركود مش باركود.
      if (code.split(' ').contains(q)) {
        rank = 4;
      } else if (name.startsWith(q)) {
        rank = 0;
      } else if (name.split(' ').any((String w) => w.startsWith(q))) {
        rank = 1;
      } else if (name.contains(q)) {
        rank = 2;
      } else if (qSkeleton.isNotEmpty &&
          (_skeletons[p.id] ?? '').contains(qSkeleton)) {
        rank = 3;
      }
      if (rank != null) scored.add((rank, i, p));
    }
    scored.sort(((int, int, PosProduct) a, (int, int, PosProduct) b) {
      final int byRank = a.$1.compareTo(b.$1);
      return byRank != 0 ? byRank : a.$2.compareTo(b.$2);
    });
    return <PosProduct>[for (final (int, int, PosProduct) e in scored) e.$3];
  }
}

/// آخر فهرس اتبني — بيتبني مرة لكل كتالوج، وبيتعاد استخدامه مع كل حرف.
ProductSearchIndex? _cachedIndex;
List<PosProduct>? _cachedFor;

ProductSearchIndex _indexFor(List<PosProduct> all) {
  if (identical(_cachedFor, all) && _cachedIndex != null) return _cachedIndex!;
  _cachedIndex = ProductSearchIndex(all);
  _cachedFor = all;
  return _cachedIndex!;
}

/// الأصناف اللي تتعرض في شاشة البيع لخانة بحث معيّنة.
///
/// قبل كده البحث الفاضي كان بيرجّع قائمة فاضية، فالمندوب كان بيفتح الشاشة
/// على سلة فاضية ومفيش كتالوج قدامه، ويحتاج يكتب حرف عشان يشوف حاجة. دلوقتي
/// الفاضي معناه كل أصناف عهدته (الكتالوج اللي جاي من get_rep_pos_catalogue).
///
/// الترتيب: الاسم من أوله ← أي كلمة من أولها ← الاسم في أي مكان ← الهيكل
/// (بسكوت/بسكويت) ← كود/باركود تام.
List<PosProduct> visibleProducts(String query, List<PosProduct> all) {
  // الاستعلام الفاضي — أو اللي فيه علامات اتجاه بس — بيرجّع قايمة فاضية، مش
  // الكتالوج: قرار محمد إن الشاشة تفتح فاضية. الحارس هنا مش جوه `search`
  // عشان أي مستدعي جديد للفلتر الخام مايرجّعش سلوك PR #99 بالغلط.
  if (normalizeArabicForSearch(query).isEmpty) {
    return const <PosProduct>[];
  }
  return _indexFor(all).search(query);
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
/// الكتالوج اللي على الشاشة كتالوج عهدة؟ أي حاجة تانية (كتالوج المخزن، أو
/// مصدر مش معروف) بتتعرض باسم «أصناف المخزن» وشارة «مخزن».
bool isCustodyCatalogue(String? source) => source == 'custody';

/// مصدر الكتالوج اللي الشاشة بتشتغل بيه فعلاً.
///
/// عمود `catalogue_source` اللي جاي مع الصفوف مش كفاية لوحده. مندوب مالوش
/// عهدة (`rep_type = no_custody`, `warehouse_id = null`) بيرجع له كتالوج
/// الفرع، ولو الصفوف وصلت من غير العمود — دالة قديمة على القاعدة، أو نسخة
/// محفوظة على الجهاز من قبل ما العمود يتضاف — الشاشة كانت بتعرض أرصدة مخزن
/// الفرع تحت «أصناف عهدتك» (حساب d697a429 / مندوب 644c06a0: 7 أصناف مطابقة
/// لـ inventory_balances للفرع رقم برقم).
///
/// حالة العهدة بتيجي من `sales_reps` (عبر `get_rep_custody_dashboard`)، فهي
/// بتحسم الحالة دي مهما كان اللي جاي مع الصفوف. قرار محمد: مندوب بلا عهدة
/// يبيع من المخزن مباشرة، فمصدره 'branch' (كتالوج المخزن) — بس التسمية
/// والشارة بيفرّقوا بين الاتنين على الشاشة.
///
/// `hasCustody == null` معناه السؤال مش له معنى أو ما قدرناش نسأله (مستخدم
/// مش مندوب، قاعدة أقدم من الدالة)، وساعتها بنسيب مصدر السيرفر زي ما هو.
String? effectiveCatalogueSource({
  required String? serverSource,
  required bool? hasCustody,
}) {
  // مندوب بلا عهدة: كتالوج المخزن، حتى لو الصفوف جت من غير مصدر.
  if (hasCustody == false) return 'branch';
  // مندوب عليه عهدة والصفوف من غير مصدر (نسخة قديمة على الجهاز): كتالوج
  // عهدة، لأن ده اللي السيرفر بيرجّعه له.
  if (hasCustody == true && serverSource == null) return 'custody';
  return serverSource;
}

/// نتائج البحث في كتالوج البيع (عهدة المندوب أو مخزن الفرع).
///
/// القسم بيفتح فاضي: من غير كلمة بحث بترجع فاضية، والمندوب بيشوف أصنافه لما
/// يكتب حرف أو يمسح باركود بس (طلب محمد بعد ما شاف النسخة المنشورة).
///
/// المصدر مش بيحجب حاجة هنا: مندوب العهدة بيشوف عهدته، ومندوب بلا عهدة بيشوف
/// مخزن الفرع ويبيع منه مباشرة (قرار محمد). اللي بيفرّق بينهم التسمية والشارة
/// على الشاشة.
List<PosProduct> catalogueSearchResults({
  required String query,
  required List<PosProduct> all,
}) {
  if (query.trim().isEmpty) return const <PosProduct>[];
  return visibleProducts(query, all);
}
