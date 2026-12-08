import 'package:material_ui/material_ui.dart';

import '../../presentation/widgets/cupertino_glass.dart';

/// Base Material theme. The crystal UI lives in [AppGlassTheme]; this theme
/// exists so any straggler Material widget (dialogs, menus, text selection)
/// inherits Apple-consistent colors instead of M3 defaults. Surfaces are
/// translucent crystal tints, never murky charcoal.
class AppTheme {
  AppTheme._();

  // Unified accents: one blue, one cyan, everywhere (iOS system blue).
  static const Color primaryBlue = Color(0xFF007AFF);
  static const Color accentCyan = Color(0xFF00C7FF);
  static const Color backgroundDark = Color(0xFF12161A);
  static const Color surfaceDark = Color(0xFF1E242B);
  static const Color cardDark = Color(0x30182438);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFF9EAAB7);
  static const Color borderLight = Color(0x33FFFFFF);

  static const Color cupertinoBlue = Color(0xFF007AFF);
  static const Color cupertinoGlassFill = Color(0x40162232);
  static const Color cupertinoGlassBorder = Color(0x40FFFFFF);
  static const Color liquidBlueGlow = Color(0x55007AFF);
  static const Color liquidCyanGlow = Color(0x5500C7FF);
  static const Color liquidPurpleGlow = Color(0x55A855F7);

  static const LinearGradient liquidGlassBorderGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x66FFFFFF), Color(0x14FFFFFF)],
  );

  static final ThemeData darkTheme = _buildDarkTheme();

  static ThemeData _buildDarkTheme() {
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
        color: cardDark,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: borderLight, width: 0.8),
        ),
      ),
      // Material sliders are replaced by CupertinoLiquidSlider everywhere;
      // no theme styling to mask regressions.
      iconTheme: const IconThemeData(color: Colors.white70),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: LiquidPageTransitionsBuilder(),
          TargetPlatform.iOS: LiquidPageTransitionsBuilder(),
          TargetPlatform.macOS: LiquidPageTransitionsBuilder(),
          TargetPlatform.linux: LiquidPageTransitionsBuilder(),
          TargetPlatform.windows: LiquidPageTransitionsBuilder(),
          TargetPlatform.fuchsia: LiquidPageTransitionsBuilder(),
        },
      ),
      snackBarTheme: SnackBarThemeData(
        // Crystal fallback for any SnackBar that has not migrated to
        // GlassToast yet: translucent glass, iOS blue action.
        backgroundColor: const Color(0xCC182430),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        actionTextColor: primaryBlue,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0x33FFFFFF), width: 0.8),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
