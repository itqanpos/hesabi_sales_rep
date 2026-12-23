// lib/core/theme/app_colors.dart
import 'package:flutter/material.dart';

/// توكنز الألوان لتطبيق المندوب — عيلة واحدة، نفس هوية حسابي.
///
/// قبل كده كان كل ملف فيه `class _C` (أو `_P` / `_R`) بألوان hex مكتوبة صريح:
/// 26 نسخة من نفس الپاليت في 29 ملف، و46 قيمة لون مختلفة في التطبيق كله.
/// دلوقتي فيه مصدر واحد، والعيلتين القديمة والجديدة اتوحّدوا على:
///   • الأكشن والبراند #0F7B6C (تباين 5.16 — يعدّي AA على النص الأبيض)
///   • غامق التدرّجات #005D50
///   • النص #1A1D23 والنص الثانوي #6B7280
///   • الحدود #E3E6EC وخلفية الصفحة #F7F8FA
///   • النجاح #0E7440 والخطأ #B91C1C
///
/// الاستثناءات المقصودة: ألوان الطباعة (`receipt*` و`black`) بتاعة الإيصال
/// الحراري مش شاشة، و`warning` لسه بالبرتقالي القديم #E65100 لحد ما يتحوّل في
/// باتش لوحده لأنه فرق لوني محسوس (ΔE00 = 16.7).
abstract final class AppColors {
  // ── الهوية (v1) ────────────────────────────────────────────────────────
  /// لون الأكشن الأساسي في الشاشات القديمة.
  static const Color primary = Color(0xFF0F7B6C);

  /// درجة أغمق من الأساسي — تدرّجات الهيدر.
  static const Color primaryDark = Color(0xFF005D50);

  /// خلفية مختارة/شيب بلون الهوية.
  static const Color primaryLight = Color(0xFFE0F2F1);

  // ── الهوية (v2) ────────────────────────────────────────────────────────

  /// خلفية العنصر المحدد بلون الأكشن.
  static const Color brandSurface = Color(0xFFEDF7F4);

  /// خلفية سطر «وردية مفتوحة».
  static const Color brandTint = Color(0xFFE8F5F1);

  /// خلفية أكسنت أخف (كارت المنتج).
  static const Color brandAccent = Color(0xFFE6F5EC);

  /// خلفية السطر المختار في الطلب.
  static const Color brandSelected = Color(0xFFF1F7F4);

  // ── النص (v1) ──────────────────────────────────────────────────────────
  static const Color text = Color(0xFF1A1D23);

  static const Color textSecondary = Color(0xFF6B7280);

  /// نص أغمق من الأساسي (شيت تسجيل الزيارة).
  static const Color textDark = Color(0xFF212121);

  // ── النص (v2) ──────────────────────────────────────────────────────────


  // ── الأسطح والحدود (v1) ────────────────────────────────────────────────
  static const Color surface = Colors.white;

  static const Color surfaceGray = Color(0xFFF5F5F5);

  static const Color bg = Color(0xFFF7F8FA);

  static const Color border = Color(0xFFE3E6EC);

  // ── الأسطح والحدود (v2) ────────────────────────────────────────────────


  // ── الرمادي المحايد ────────────────────────────────────────────────────
  static const Color grey = Color(0xFF444444);

  static const Color hint = Color(0xFF9E9E9E);

  /// أيقونة معطّلة (سلة فاضية).
  static const Color disabled = Color(0xFFBDBDBD);

  static const Color black = Color(0xFF000000);

  /// فاصل في صورة الإيصال.
  static const Color receiptDivider = Color(0xFFAAAAAA);

  static const Color receiptGrey = Color(0xFF888888);

  static const Color receiptGreyDark = Color(0xFF666666);

  // ── الحالات ────────────────────────────────────────────────────────────
  static const Color success = Color(0xFF0E7440);

  static const Color successLight = Color(0xFFE8F5E9);

  /// نهاية جراديانت الهدف المتحقق.
  static const Color successDark = Color(0xFF1B5E20);

  static const Color warning = Color(0xFFE65100);

  static const Color warningLight = Color(0xFFFFF3E0);

  /// خلفية بانر «مش متصل».
  static const Color warningTint = Color(0xFFFFF4E5);

  /// نص/أيقونة تحذير أغمق (بانر الأوفلاين ونوتات السنابشوت).
  static const Color warningStrong = Color(0xFFB45309);

  /// خلفية نوتة السنابشوت.
  static const Color warningSurface = Color(0xFFFFF7ED);

  static const Color warningBorder = Color(0xFFFDBA74);

  /// نص بانر الأوفلاين على خلفية [warningTint].
  static const Color warningDeep = Color(0xFF8A4B00);

  /// تحذير أغمق في شاشة المتابعات.
  static const Color warningTextStrong = Color(0xFFB23C00);

  static const Color danger = Color(0xFFB91C1C);

  static const Color dangerLight = Color(0xFFFFEBEE);


  /// خلفية سطر «وردية مقفولة».
  static const Color dangerSurface = Color(0xFFFDECEC);

  /// نهاية جراديانت المرتجعات.
  static const Color dangerDark = Color(0xFF8E0000);

  static const Color info = Color(0xFF1565C0);

  /// أزرق أغمق (فرق زيادة في الوردية).
  static const Color infoStrong = Color(0xFF1D4ED8);

  static const Color purple = Color(0xFF6A1B9A);

  static const Color purpleDark = Color(0xFF4A148C);

  static const Color purpleBorder = Color(0xFFC9B3D8);

  static const Color purpleSurface = Color(0xFFFBF7FD);

  // ── شيت الدفع (اعتماد محمد، ٢٣ ديسمبر) ─────────────────────────────────
  //
  // الشيت أبيض، والتركواز محصور في مربع الإجماليات. باقي العناصر (صف العميل،
  // طريقة الدفع، خانة المبلغ، «إضافة طريقة دفع») رمادي محايد بحد رفيع.
  static const Color payTotalsStart = Color(0xFF11A597);

  static const Color payTotalsEnd = Color(0xFF0B7A71);

  /// شريط «المطلوب» جوه المربع — أفتح من الجراديانت اللي تحته.
  static const Color payTotalsBar = Color(0xFF36A59B);

  /// نص التسميات فوق الجراديانت (أبيض مائل).
  static const Color payOnGradientLabel = Color(0xE6FFFFFF);

  /// رقم «المتبقي» جوه المربع.
  static const Color payRemaining = Color(0xFFEFC15F);

  static const Color payFieldFill = Color(0xFFF4F6F8);

  static const Color payFieldBorder = Color(0xFFE2E6EA);

  /// زر «إتمام البيع» — غامق محايد بدل التركواز.
  static const Color payAction = Color(0xFF1A1E2B);
}
