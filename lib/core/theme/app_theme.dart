import 'package:flutter/material.dart';
import '../constants/brand.dart';

abstract final class TarazyarTheme {
  static ThemeData light() {
    final colors = ColorScheme.fromSeed(seedColor: Brand.navy).copyWith(
      primary: Brand.navy,
      secondary: Brand.slate,
      surface: Colors.white,
      onSurface: Brand.ink,
      onSurfaceVariant: Brand.slate,
      outlineVariant: Brand.line,
    );
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Brand.line),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      fontFamily: 'Vazirmatn',
      scaffoldBackgroundColor: Brand.canvas,
      dividerColor: Brand.line,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Brand.ink,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: Brand.line),
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: border,
        enabledBorder: border,
        filled: true,
        fillColor: Colors.white,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(44, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}
