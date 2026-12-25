// lib/features/pos/domain/catalogue_freshness.dart
//
// الأسعار بتيجي من الكتالوج المحفوظ على الجهاز. لو الكتالوج ده قديم، ممكن
// يكون السعر اتغير على السيرفر.
//
// **البيع مايتقفلش أبدًا** بسبب عمر الكتالوج (قاعدة hesaby-offline-sync: البيع
// الأوفلاين بيتقبل دايمًا عند المزامنة). القديم معناه: تنبيه للمندوب، وعلامة
// على البيعة (`price_stale` + وقت الكتالوج) عشان المزامنة تحوّلها لقايمة
// «محتاج مراجعة» لو السعر اتغير فعلًا.
library;

/// العمر اللي بعده بنعتبر الكتالوج قديم: بننبّه المندوب وبنعلّم البيعة،
/// ومش بنمنعها.
const Duration catalogueMaxAge = Duration(hours: 12);

/// هل الكتالوج اللي على الشاشة أقدم من [catalogueMaxAge]؟
///
/// بتنادي على المسارين: التنبيه اللي فوق شاشة البيع، وعلامة `price_stale`
/// على البيعة. **مش بتُستخدم لمنع البيع.**
///
/// كتالوج جاي من السيرفر (`fromDevice == false`) طازج دايمًا. كتالوج من
/// الجهاز من غير وقت حفظ معروف بيُعتبر قديم — مش بنخمّن.
bool isCatalogueStale({
  required bool fromDevice,
  required DateTime? savedAt,
  required DateTime now,
  Duration maxAge = catalogueMaxAge,
}) {
  if (!fromDevice) return false;
  if (savedAt == null) return true;
  return now.difference(savedAt) > maxAge;
}

/// آخر وقت اتقرأ فيه الكتالوج ومن فين — بتتسجل عند تحميل الأصناف، وبتقرا
/// وقت بناء البيعة عشان تتعلّم `price_stale` و`catalogue_at` في الـpayload.
abstract final class CatalogueClock {
  static DateTime? savedAt;
  static bool fromDevice = false;

  static void record({required DateTime? savedAt, required bool fromDevice}) {
    CatalogueClock.savedAt = savedAt;
    CatalogueClock.fromDevice = fromDevice;
  }

  static void reset() {
    savedAt = null;
    fromDevice = false;
  }
}
