// lib/core/theme/app_colors.dart
import 'package:flutter/material.dart';

/// توكنز الألوان لتطبيق المندوب.
///
/// قبل كده كان كل ملف فيه `class _C` (أو `_P` / `_R`) بألوان hex مكتوبة صريح:
/// 26 نسخة من نفس الپاليت في 29 ملف، و46 قيمة لون مختلفة في التطبيق كله.
/// كل القيم هنا منقولة **حرفيًا** من اللي كان مكتوب في الملفات، فمفيش أي تغيير
/// بصري — اللي اتغيّر هو إن بقى فيه مصدر واحد بدل 26.
///
/// الريبو فيه عيلتين لون:
/// - **v1** (الغالبة): تركواز 0xFF00897B، نص 0xFF1A1A1A، حدود 0xFFE0E0E0.
/// - **v2** (شاشات العهدة والوردية والمنتجات، من 14 ديسمبر): 0xFF0F7B6C،
///   نص 0xFF1A1D23، حدود 0xFFE3E6EC.
///
/// الاتنين محفوظين بالاسم عشان الدفعة دي تبقى محايدة بصريًا؛ توحيدهم في عيلة
/// واحدة بيتم في باتش لوحده.
abstract final class AppColors {
  // ── الهوية (v1) ────────────────────────────────────────────────────────
  /// لون الأكشن الأساسي في الشاشات القديمة.
  static const Color primary = Color(0xFF00897B);

  /// درجة أغمق من الأساسي — تدرّجات الهيدر.
  static const Color primaryDark = Color(0xFF00695C);

  /// خلفية مختارة/شيب بلون الهوية.
  static const Color primaryLight = Color(0xFFE0F2F1);

  // ── الهوية (v2) ────────────────────────────────────────────────────────
  /// تركواز حسابي — نفس لون `AppTheme.primary`.
  static const Color brand = Color(0xFF0F7B6C);

  /// خلفية العنصر المحدد بلون الأكشن.
  static const Color brandSurface = Color(0xFFEDF7F4);

  /// خلفية سطر «وردية مفتوحة».
  static const Color brandTint = Color(0xFFE8F5F1);

  /// خلفية أكسنت أخف (كارت المنتج).
  static const Color brandAccent = Color(0xFFE6F5EC);

  /// خلفية السطر المختار في الطلب.
  static const Color brandSelected = Color(0xFFF1F7F4);

  // ── النص (v1) ──────────────────────────────────────────────────────────
  static const Color text = Color(0xFF1A1A1A);

  static const Color textSecondary = Color(0xFF757575);

  /// نص أغمق من الأساسي (شيت تسجيل الزيارة).
  static const Color textDark = Color(0xFF212121);

  // ── النص (v2) ──────────────────────────────────────────────────────────
  static const Color ink = Color(0xFF1A1D23);

  static const Color meta = Color(0xFF6B7280);

  // ── الأسطح والحدود (v1) ────────────────────────────────────────────────
  static const Color surface = Colors.white;

  static const Color surfaceGray = Color(0xFFF5F5F5);

  static const Color bg = Color(0xFFFAFAFA);

  static const Color border = Color(0xFFE0E0E0);

  // ── الأسطح والحدود (v2) ────────────────────────────────────────────────
  static const Color canvas = Color(0xFFF7F8FA);

  static const Color line = Color(0xFFE3E6EC);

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
  static const Color success = Color(0xFF2E7D32);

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

  static const Color danger = Color(0xFFC62828);

  static const Color dangerLight = Color(0xFFFFEBEE);

  /// أحمر الأكشن (إلغاء/خطأ) في شاشات v2.
  static const Color dangerStrong = Color(0xFFB91C1C);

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
}
