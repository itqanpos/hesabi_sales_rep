// lib/core/text/arabic_search.dart

/// تطبيع نص عربي للبحث: الهمزات والألف والتاء المربوطة والياء والتشكيل
/// والتطويل بتتوحّد، عشان «ارز» تلاقي «أرز» و«فطيره» تلاقي «فطيرة».
///
/// البحث العادي بـ`contains` بيقارن الحروف حرفيًا، فأي اختلاف في الهمزة أو
/// التاء المربوطة بيخلّي النتيجة صفر — والمستخدم مش بيكتب بالرسم اللي في
/// قاعدة البيانات.
///
/// كمان الأرقام العربية-الهندية (٠-٩) والفارسية (۰-۹) بتتحوّل لاتينية، لأن
/// المندوب بيكتب «1» والصنف ممكن يكون «١».
String normalizeArabicForSearch(String input) {
  final StringBuffer out = StringBuffer();
  for (final int rune in input.toLowerCase().runes) {
    switch (rune) {
      // أ إ آ ٱ ا → ا
      case 0x0623 || 0x0625 || 0x0622 || 0x0671 || 0x0627:
        out.writeCharCode(0x0627);
      // ى ي → ي
      case 0x0649 || 0x064A:
        out.writeCharCode(0x064A);
      // ة ه → ه
      case 0x0629 || 0x0647:
        out.writeCharCode(0x0647);
      // التطويل
      case 0x0640:
        break;
      // التشكيل (فتحة، ضمة، كسرة، سكون، شدة، تنوين، همزات فوق/تحت)
      case >= 0x064B && <= 0x0655:
        break;
      // ٠..٩ → 0..9
      case >= 0x0660 && <= 0x0669:
        out.writeCharCode(0x30 + (rune - 0x0660));
      // ۰..۹ → 0..9
      case >= 0x06F0 && <= 0x06F9:
        out.writeCharCode(0x30 + (rune - 0x06F0));
      default:
        out.writeCharCode(rune);
    }
  }
  return out.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// «هيكل» الكلمة: نفس التطبيع بعد شيل حروف العلة (ا و ي ه).
///
/// «بسكوت» و«بسكويت» بيختلفوا في الواو بس، فالمطابقة الحرفية بتفشل. الهيكل
/// بيخلّي الاتنين «بسكت» — ده اللي بيخلّي المندوب يلاقي الصنف وهو بيكتب
/// بالطريقة اللي في دماغه مش اللي في القاعدة.
String arabicSearchSkeleton(String normalized) {
  final StringBuffer out = StringBuffer();
  for (final int rune in normalized.runes) {
    if (rune == 0x0627 || rune == 0x0648 || rune == 0x064A || rune == 0x0647) {
      continue;
    }
    out.writeCharCode(rune);
  }
  return out.toString();
}
