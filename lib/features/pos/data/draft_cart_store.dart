// lib/features/pos/data/draft_cart_store.dart

import '../../../core/local/snapshot_cache.dart';
import '../presentation/state/pos_cart_state.dart';
import 'held_cart_store.dart';

/// السلة اللي المندوب لسه شغال عليها في نقطة البيع.
///
/// كانت في ذاكرة شاشة البيع بس: أي خروج منها — تنقّل لتاب تانية، رجوع، قفل
/// التطبيق، أو فتح شاشة تانية فوقها — بيمسحها، والمندوب يرجع يلاقي سلة فاضية
/// ويبدأ يضيف الأصناف من الأول. دلوقتي بتتحفظ على الجهاز مع كل تعديل، وبترجع
/// زي ما هي أول ما شاشة البيع تفتح.
///
/// مفتاحها بالشركة والفرع: مندوب بيشتغل في شركتين مايشوفش سلة شركة في
/// التانية.
class DraftCartStore {
  DraftCartStore(
    this._cache, {
    required this.companyId,
    required this.branchId,
  });

  /// نسخة (v1) جزء من مفتاح الـcache نفسه في [SnapshotCache].
  static String keyFor({required String companyId, required String branchId}) =>
      'pos.draft_cart.$companyId.$branchId';

  final SnapshotCache _cache;
  final String companyId;
  final String branchId;

  String get key => keyFor(companyId: companyId, branchId: branchId);

  /// نفس شكل السلة المعلّقة بالحرف (سطور، عميل، خصم، المتاح، التكلفة)، عشان
  /// اللي يتقرا يرجع زي ما كان — والاختبارات بتثبت الاتنين بنفس الحقول.
  Future<bool> save(PosCartState cart) =>
      _cache.write(key, HeldCartStore.encode(cart));

  /// السلة المحفوظة، أو null لو مفيش، أو لو المحفوظ اتلف (شكل قديم/ناقص).
  Future<PosCartState?> load() async {
    final StoredSnapshot? stored = await _cache.read(key);
    final Object? value = stored?.value;
    if (value is! Map) return null;
    try {
      return HeldCartStore.decode(value.cast<String, dynamic>());
    } on Object {
      // محفوظ مش مفهوم: الشاشة تفتح فاضية بدل ما ترمي.
      await _cache.clear(key);
      return null;
    }
  }

  Future<void> clear() => _cache.clear(key);
}
