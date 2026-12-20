import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';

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
