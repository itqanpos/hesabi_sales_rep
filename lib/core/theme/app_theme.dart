import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';

/// مقاسات الخط الستة المعتمدة في التطبيق.
///
/// القاعدة: مفيش `fontSize:` جوه أي شاشة. الشاشة بتاخد [TextStyle] جاهز من
/// هنا، فأي تعديل في المقاس بيحصل في مكان واحد. الستة دول بس: عنوان شاشة،
/// عنوان كارت، نص، تسمية، ميتا صغيرة، ورقم KPI.
abstract final class AppType {
  /// عنوان الشاشة (شريط علوي).
  static const TextStyle screen = TextStyle(
      fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.text);

  /// عنوان كارت أو سطر أساسي.
  static const TextStyle card = TextStyle(
      fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.text);

  /// نص عادي.
  static const TextStyle body = TextStyle(
      fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.text);

  /// تسمية (شيب/تاب/عنوان خانة).
  static const TextStyle label = TextStyle(
      fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.text);

  /// ميتا صغيرة (تاريخ، عدد أصناف، ملاحظة).
  static const TextStyle metaS = TextStyle(
      fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textSecondary);

  /// رقم إحصائي كبير.
  static const TextStyle kpi = TextStyle(
      fontSize: 21, fontWeight: FontWeight.w900, color: AppColors.text);

  /// رقم البطل — جوّه حلقة الهدف وبطاقة العمولة.
  static const TextStyle kpiBig = TextStyle(
      fontSize: 34, fontWeight: FontWeight.w900, color: AppColors.text);
}

/// مسافات موحّدة (مضاعفات 4).
abstract final class AppSpace {
  static const double s = 4;
  static const double m = 8;
  static const double l = 12;
  static const double xl = 16;
}

/// أنصاف أقطار موحّدة.
abstract final class AppRadius {
  static const double card = 14;
  static const double sheet = 16;
  static const double pill = 999;
}

class AppTheme {
  /// لون الأكشن الأساسي — نفس تركواز التطبيق الرئيسي (#0F7B6C).
  ///
  /// التطبيقين هوية واحدة: المندوب بيشوف نفس اللون في نقطة البيع وفي طلب
  /// العهدة. قبل كده كان أزرق (#1E88E5)، وشاشة طلب العهدة كانت بتثبّت أزرق
  /// تاني (#2F5BEA) — لونين أزرق مختلفين في نفس التطبيق.
  static const Color primary = AppColors.primary;

  /// خلفية العنصر المحدد بلون الأكشن.
  static const Color actionSurface = AppColors.brandSurface;

  static final ThemeData light = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
    ),
    appBarTheme: const AppBarTheme(
      centerTitle: true,
      elevation: 0,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
      ),
    ),
  );
}
