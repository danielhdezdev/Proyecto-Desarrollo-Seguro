import 'package:flutter/material.dart';

abstract final class ClinicColors {
  static const pine = Color(0xFF1C6B58);
  static const pineDeep = Color(0xFF12312C);
  static const ink = Color(0xFF1A2C28);
  static const canvas = Color(0xFFF3EFE6);
  static const paper = Color(0xFFFFFCF7);
  static const line = Color(0xFFE4DCD0);
  static const clay = Color(0xFF8D4E34);
}

ThemeData clinicTheme() {
  const pine = ClinicColors.pine;
  const ink = ClinicColors.ink;
  const canvas = ClinicColors.canvas;
  const paper = ClinicColors.paper;
  const line = ClinicColors.line;

  final scheme = ColorScheme.fromSeed(
    seedColor: pine,
    brightness: Brightness.light,
    primary: pine,
    onPrimary: Colors.white,
    primaryContainer: const Color(0xFFD5EFE6),
    onPrimaryContainer: const Color(0xFF08352B),
    secondary: ClinicColors.clay,
    onSecondary: Colors.white,
    secondaryContainer: const Color(0xFFF6E3D6),
    onSecondaryContainer: const Color(0xFF3C1C10),
    surface: paper,
    onSurface: ink,
    onSurfaceVariant: const Color(0xFF5C675F),
    error: const Color(0xFF8E2F2A),
    onError: Colors.white,
    errorContainer: const Color(0xFFF8DCD8),
    onErrorContainer: const Color(0xFF4A1614),
    outline: const Color(0xFFD5CBBE),
    outlineVariant: line,
    surfaceContainerLowest: paper,
    surfaceContainerLow: const Color(0xFFF8F4EE),
    surfaceContainer: const Color(0xFFF1EBE3),
    surfaceContainerHigh: const Color(0xFFE9E2D8),
    surfaceContainerHighest: const Color(0xFFE3DBD0),
  );

  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: line),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: canvas,
    splashFactory: InkRipple.splashFactory,
    textTheme: const TextTheme(
      headlineMedium: TextStyle(
        fontSize: 34,
        height: 1.08,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.9,
      ),
      headlineSmall: TextStyle(
        fontSize: 26,
        height: 1.15,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        height: 1.25,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        height: 1.3,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: TextStyle(fontSize: 16, height: 1.45),
      bodyMedium: TextStyle(fontSize: 14.5, height: 1.45),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      shape: Border(bottom: BorderSide(color: line)),
      titleTextStyle: TextStyle(
        color: ink,
        fontSize: 17,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
    ),
    cardTheme: CardThemeData(
      color: paper,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: line),
      ),
    ),
    dividerTheme: const DividerThemeData(color: line, space: 1, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFFF7F4EE),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      labelStyle: const TextStyle(color: Color(0xFF5C675F)),
      hintStyle: const TextStyle(color: Color(0xFF8A847A)),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: pine, width: 1.6),
      ),
      errorBorder: border.copyWith(
        borderSide: const BorderSide(color: Color(0xFF8E2F2A)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        foregroundColor: ink,
        side: const BorderSide(color: line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: pine,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: pine,
      foregroundColor: Colors.white,
      extendedPadding: const EdgeInsets.symmetric(horizontal: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: pine),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ink,
      contentTextStyle: const TextStyle(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
