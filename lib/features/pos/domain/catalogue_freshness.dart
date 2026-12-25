// lib/features/pos/domain/catalogue_freshness.dart
//
// الأسعار بتيجي من الكتالوج المحفوظ على الجهاز. لو الكتالوج ده قديم، ممكن
// يكون السعر اتغير على السيرفر والمناديب يبيع بسعر قديم — فالبيعة بتتوقف
// وبنطلب نت. القاعدة هنا صريحة عشان تتست لوحدها.
library;

/// أقصى عمر مسموح لكتالوج من الجهاز قبل ما البيعة تتوقف.
const Duration catalogueMaxAge = Duration(hours: 12);

/// هل الكتالوج اللي على الشاشة قديم لدرجة تمنع البيع؟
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
