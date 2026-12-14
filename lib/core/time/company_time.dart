// lib/core/time/company_time.dart

import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// توقيت الشركة — مصدر واحد لأي وقت بيتعرض أو بيتطبع.
///
/// **ليه الملف ده موجود**
/// ----------------------
/// التواريخ اللي بتيجي من Supabase بتيجي `timestamptz`، وDart بيقراها
/// `DateTime` بـ`isUtc = true`. أي `DateFormat.format()` على القيمة دي
/// بيطبع **UTC** مش توقيت الفرع. النتيجة اللي المستخدم شافها: بيعة
/// 3:31 م القاهرة طلعت على إيصال المندوب «1:31 م»، وقائمة الفواتير
/// بتعرض فرق ساعتين ثابت.
///
/// `toLocal()` مش حل: بياخد توقيت **الجهاز**، وجهاز الكاشير ممكن يكون
/// مضبوط غلط أو UTC في الإيمولاتور. التوقيت الصح هو توقيت **الشركة**
/// (`companies.timezone`)، وده اللي بيتحسب هنا.
abstract final class CompanyTime {
  static const String fallbackZone = 'Africa/Cairo';

  static bool _databaseReady = false;
  static tz.Location _location = tz.UTC;

  /// اسم المنطقة الحالي (للتشخيص والاختبار).
  static String get zoneName => _location.name;

  /// بتتنادى مرة عند بدء التطبيق، وكل ما توقيت الشركة يتغيّر.
  ///
  /// أي اسم منطقة غير معروف بيرجع لـ[fallbackZone] بدل ما يرمي: إعداد
  /// توقيت غلط في شركة ما ينفعش يوقف الإيصالات.
  static void use(String? zoneName) {
    if (!_databaseReady) {
      tzdata.initializeTimeZones();
      _databaseReady = true;
    }
    final String name = (zoneName ?? '').trim();
    if (name.isEmpty) {
      _location = tz.getLocation(fallbackZone);
      return;
    }
    try {
      _location = tz.getLocation(name);
    } on Object {
      _location = tz.getLocation(fallbackZone);
    }
  }

  /// بيحوّل أي لحظة لتوقيت الشركة.
  static DateTime of(DateTime value) {
    if (!_databaseReady) {
      tzdata.initializeTimeZones();
      _databaseReady = true;
      _location = tz.getLocation(fallbackZone);
    }
    // القيمة اللي جاية من السيرفر UTC؛ لو جاية محلية بالفعل بنسيبها زي ما هي.
    final DateTime utc = value.isUtc ? value : value.toUtc();
    return tz.TZDateTime.from(utc, _location);
  }

  /// `DateFormat` جاهز على توقيت الشركة.
  static String format(DateTime value, String pattern, {String locale = 'ar'}) {
    return DateFormat(pattern, locale).format(of(value));
  }
}
