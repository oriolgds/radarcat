import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  static const Color primaryBlue = Color(0xFF0084FF);
  static const Color accentCyan = Color(0xFF00D4FF);
  static const Color backgroundDark = Color(0xFF12161A);
  static const Color surfaceDark = Color(0xFF1E242B);
  static const Color cardDark = Color(0xEB1E242B);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFF9EAAB7);
  static const Color borderLight = Color(0x33FFFFFF);

  static const Color cupertinoBlue = Color(0xFF007AFF);
  static const Color cupertinoGlassFill = Color(0x40162232);
  static const Color cupertinoGlassBorder = Color(0x40FFFFFF);
  static const Color liquidBlueGlow = Color(0x55007AFF);
  static const Color liquidCyanGlow = Color(0x5500D4FF);
  static const Color liquidPurpleGlow = Color(0x55A855F7);

  static const LinearGradient liquidGlassBorderGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0x66FFFFFF),
      Color(0x14FFFFFF),
    ],
  );

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: backgroundDark,
      colorScheme: const ColorScheme.dark(
        primary: primaryBlue,
        secondary: accentCyan,
        surface: surfaceDark,
        onSurface: textPrimary,
      ),
      cardTheme: CardThemeData(
        color: surfaceDark,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: borderLight, width: 0.8),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: cupertinoBlue,
        inactiveTrackColor: Colors.white24,
        thumbColor: Colors.white,
        overlayColor: cupertinoBlue.withAlpha(50),
        trackHeight: 5,
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 11,
          pressedElevation: 4,
        ),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 22),
      ),
      iconTheme: const IconThemeData(color: Colors.white70),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: const Color(0xF21E2530),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: const Color(0xFF5BA7FF),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Colors.white24, width: 0.8),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
