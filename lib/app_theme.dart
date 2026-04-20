import 'package:flutter/material.dart';

class AppTheme {
  static const Color obsidian = Color(0xFF080808);
  static const Color coal = Color(0xFF121212);
  static const Color graphite = Color(0xFF1A1A1A);
  static const Color slate = Color(0xFF222222);
  static const Color fog = Color(0xFF9A9A9A);
  static const Color pearl = Color(0xFFF2EEE8);
  static const Color gold = Color(0xFFD4AF6A);
  static const Color brass = Color(0xFF8E6C34);
  static const Color champagne = Color(0xFFE8D6B0);
  static const Color ruby = Color(0xFFC86A5A);

  static ThemeData get lightTheme {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: const ColorScheme.dark(
        primary: gold,
        secondary: champagne,
        tertiary: ruby,
        surface: graphite,
        onPrimary: obsidian,
        onSecondary: obsidian,
        onSurface: pearl,
      ),
      scaffoldBackgroundColor: obsidian,
      brightness: Brightness.dark,
    );

    final rounded = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
    );

    return base.copyWith(
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: pearl,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: pearl,
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: graphite,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: rounded,
        shadowColor: gold.withValues(alpha: 0.06),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: gold,
          foregroundColor: obsidian,
          minimumSize: const Size(0, 54),
          elevation: 0,
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 54),
          foregroundColor: champagne,
          side: BorderSide(color: gold.withValues(alpha: 0.28)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: gold,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: slate,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 18,
        ),
        hintStyle: const TextStyle(color: fog),
        labelStyle: const TextStyle(color: fog),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide(color: gold.withValues(alpha: 0.08)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: const BorderSide(color: gold, width: 1.2),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: slate,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: BorderSide(color: gold.withValues(alpha: 0.08)),
        selectedColor: gold,
        secondarySelectedColor: gold,
        labelStyle: const TextStyle(color: pearl, fontWeight: FontWeight.w600),
        secondaryLabelStyle: const TextStyle(
          color: obsidian,
          fontWeight: FontWeight.w800,
        ),
      ),
      dividerColor: gold.withValues(alpha: 0.08),
      dividerTheme: DividerThemeData(
        color: gold.withValues(alpha: 0.08),
        thickness: 0.8,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: slate,
        contentTextStyle: const TextStyle(color: pearl),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: coal,
        selectedItemColor: gold,
        unselectedItemColor: fog,
        selectedLabelStyle: TextStyle(fontWeight: FontWeight.w700),
        unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w600),
        showUnselectedLabels: true,
        type: BottomNavigationBarType.fixed,
        elevation: 10,
      ),
      textTheme: base.textTheme.copyWith(
        headlineLarge: const TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w900,
          color: pearl,
          letterSpacing: -1,
        ),
        headlineMedium: const TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w800,
          color: pearl,
          letterSpacing: -0.8,
        ),
        headlineSmall: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          color: pearl,
          letterSpacing: -0.4,
        ),
        titleLarge: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: pearl,
        ),
        titleMedium: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: pearl,
        ),
        bodyLarge: const TextStyle(fontSize: 15, color: pearl, height: 1.45),
        bodyMedium: const TextStyle(fontSize: 14, color: fog, height: 1.38),
      ),
    );
  }
}
