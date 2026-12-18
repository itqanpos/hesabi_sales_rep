import 'package:flutter/material.dart';

class AppTheme {
  /// لون الأكشن الأساسي — نفس تركواز التطبيق الرئيسي (#0F7B6C).
  ///
  /// التطبيقين هوية واحدة: المندوب بيشوف نفس اللون في نقطة البيع وفي طلب
  /// العهدة. قبل كده كان أزرق (#1E88E5)، وشاشة طلب العهدة كانت بتثبّت أزرق
  /// تاني (#2F5BEA) — لونين أزرق مختلفين في نفس التطبيق.
  static const Color primary = Color(0xFF0F7B6C);

  /// خلفية العنصر المحدد بلون الأكشن.
  static const Color actionSurface = Color(0xFFEDF7F4);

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
