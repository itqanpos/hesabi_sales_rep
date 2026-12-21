// lib/core/theme/app_font_size.dart

/// أحجام الخطوط في التطبيق — مصدر واحد بدل أرقام مكتوبة صريح في 40 ملف.
///
/// القيم هنا **نفس** اللي كانت مكتوبة في الملفات بالحرف (8.5 … 40)، فمفيش أي
/// تغيير بصري: اللي اتغيّر إن الرقم بقى له اسم واحد يتغيّر من مكان واحد.
///
/// الخطوة الجاية (باتش لوحده) هي تقليص الـ25 مقاس دول لمقياس من 8 درجات؛
/// ساعتها الأسماء دي تتحوّل لـ`display` / `title` / `body` / `label`.
abstract final class AppFontSize {
  static const double s85 = 8.5;
  static const double s9 = 9;
  static const double s95 = 9.5;
  static const double s10 = 10;
  static const double s105 = 10.5;
  static const double s11 = 11;
  static const double s115 = 11.5;
  static const double s12 = 12;
  static const double s125 = 12.5;
  static const double s13 = 13;
  static const double s135 = 13.5;
  static const double s14 = 14;
  static const double s145 = 14.5;
  static const double s15 = 15;
  static const double s16 = 16;
  static const double s17 = 17;
  static const double s18 = 18;
  static const double s19 = 19;
  static const double s20 = 20;
  static const double s22 = 22;
  static const double s24 = 24;
  static const double s26 = 26;
  static const double s32 = 32;
  static const double s34 = 34;
  static const double s40 = 40;
}
