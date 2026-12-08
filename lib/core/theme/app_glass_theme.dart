import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:material_ui/material_ui.dart' show Colors;
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// RadarCAT Apple Liquid Crystal design-system tokens.
///
/// Single source of truth for glass materials, optical settings, motion
/// curves, radii, quality profiles and haptic language across the app.
///
/// Material doctrine (see AGENTS.md §2 and the UI audit):
/// - [GlassStyle.ios27] ("Luminous Glass") is the global foundation: subtle
///   vibrancy, soft lens distortion, low frost and high edge luminosity.
/// - [GlassStyle.ios26] ("Liquid Crystal") is overridden onto interactive,
///   touch-heavy controls for a tactile crystal feel: sharper specular
///   highlights, stronger frost and higher refraction with chromatic
///   dispersion at the bevel.
/// - Content surfaces (forecast cards, rows, charts) use static translucency
///   (tint + specular border, no backdrop sampling); only chrome floats on
///   real refractive glass.
abstract final class AppGlassTheme {
  // ── Style tokens ──────────────────────────────────────────────────────────

  /// Global visual foundation: iOS 27 luminous glass.
  static const GlassStyle baseStyle = GlassStyle.ios27;

  /// Interactive tactile-crystal override: iOS 26 liquid crystal.
  static const GlassStyle interactiveStyle = GlassStyle.ios26;

  // ── Optical presets (dark appearance, tuned over map/radar imagery) ───────

  /// Base chrome material: iOS 27 luminous glass.
  ///
  /// Used by app bars, floating bars, sheets and large containers. Subtle
  /// vibrancy pulls background colors into the tint, with dual-lobe rim
  /// lighting and hairline rim shading. [tint] overrides the calibrated iOS 27
  /// platter color (used to keep RadarCAT's deep-crystal identity).
  static LiquidGlassSettings luminousSurface({
    double blur = 0.6,
    Color? tint,
  }) => LiquidGlassSettings(
    glassColor: tint ?? const Color(0x1FFFFFFF),
    saturation: 1.4,
    blur: blur,
    blurWeight: 2.5,
    frost: 14,
    frostOpacity: 0.85,
    frostClamp: -0.45,
    frostWeight: 0.5,
    thickness: 32,
    refractiveIndex: 1.24,
    lensModel: GlassLensModel.paraxial,
    lightAngle: -1.5707963267948966,
    lightIntensity: 0,
    ambientStrength: 0,
    fresnelStrength: 0,
    chromaticAberration: 0.008,
    edgeAbsorption: 0.035,
    rimShade: 1,
    rimShadeEnds: 0,
    rimLight: 1.15,
    bodyShade: 0.28,
    shadowElevation: 0,
  );

  /// Interactive tactile-crystal material: iOS 26 liquid crystal.
  ///
  /// High refraction, sharp specular highlights, strong frosted texture and
  /// meaningful chromatic dispersion at the bevel. Applied to touch-heavy
  /// controls: buttons, switches, sliders, segmented pills, timeline gems.
  static LiquidGlassSettings crystalInteractive({double blur = 0.6}) =>
      LiquidGlassSettings(
        glassColor: const Color(0x19FFFFFF),
        saturation: 1.4,
        blur: blur,
        blurWeight: 2.5,
        frost: 14,
        frostOpacity: 0.85,
        frostClamp: -0.49,
        frostWeight: 0.5,
        thickness: 32,
        refractiveIndex: 1.30,
        lensModel: GlassLensModel.paraxial,
        lightAngle: 2.356194490192345,
        lightIntensity: 0.18,
        ambientStrength: 0.05,
        fresnelStrength: 0.30,
        chromaticAberration: 0.022,
        specularSharpness: GlassSpecularSharpness.sharp,
        edgeAbsorption: 0.035,
        rimShade: 0,
        rimShadeEnds: 0,
        rimLight: 0.22,
        bodyShade: 0,
        shadowElevation: 0,
      );

  /// Inline crystal controls for use INSIDE an already-blurred glass sheet
  /// (AGENTS.md §3.4): zero backdrop sampling (no nested blur passes) while
  /// keeping the crystal tint, specular rim and chromatic dispersion.
  static LiquidGlassSettings crystalControlInline() => LiquidGlassSettings(
    glassColor: const Color(0x24FFFFFF),
    saturation: 1.4,
    blur: 0,
    frost: 0,
    thickness: 32,
    refractiveIndex: 1.30,
    lensModel: GlassLensModel.paraxial,
    lightAngle: 2.356194490192345,
    lightIntensity: 0.18,
    ambientStrength: 0.05,
    fresnelStrength: 0.30,
    chromaticAberration: 0.022,
    specularSharpness: GlassSpecularSharpness.sharp,
    edgeAbsorption: 0.035,
    rimShade: 0,
    rimShadeEnds: 0,
    rimLight: 0.22,
    bodyShade: 0,
    shadowElevation: 0,
  );

  /// Deep crystal gem for focal controls (timeline play button, hero glass
  /// buttons): higher material thickness and refraction index, tight
  /// mirror-like specular, pronounced chromatic dispersion.
  static LiquidGlassSettings crystalGem({double blur = 0.6}) =>
      LiquidGlassSettings(
        glassColor: const Color(0x14FFFFFF),
        saturation: 1.5,
        blur: blur,
        blurWeight: 2.0,
        frost: 10,
        frostOpacity: 0.75,
        frostClamp: -0.45,
        frostWeight: 0.4,
        thickness: 42,
        refractiveIndex: 1.38,
        lensModel: GlassLensModel.paraxial,
        lightAngle: 2.356194490192345,
        lightIntensity: 0.30,
        ambientStrength: 0.06,
        fresnelStrength: 0.45,
        chromaticAberration: 0.030,
        specularSharpness: GlassSpecularSharpness.sharp,
        edgeAbsorption: 0.03,
        rimShade: 0,
        rimShadeEnds: 0,
        rimLight: 0.30,
        bodyShade: 0,
        shadowElevation: 0,
      );

  // ── Static translucent content materials (no backdrop sampling) ──────────

  /// Crystal translucency tints for content cards (AGENTS.md §2.1).
  static const Color contentTint = Color(0x30182438);
  static const Color contentTintElevated = Color(0x451A2636);
  static const Color chromeTint = Color(0x38162232);
  static const Color insetGroupTint = Color(0x28182436);
  static const Color pillTint = Color(0x35141E2B);
  static const Color accentBlue = Color(0xFF007AFF);
  static const Color accentCyan = Color(0xFF00C7FF);
  static const Color accentBlueSoft = Color(0xFF60A5FA);

  /// Directional specular bevel: brilliant top-left rim falling off to a
  /// subtle ambient occlusion at bottom-right.
  static LinearGradient specularRim({
    double topAlpha = 0.32,
    double bottomAlpha = 0.05,
  }) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Colors.white.withValues(alpha: topAlpha),
      Colors.white.withValues(alpha: bottomAlpha),
    ],
  );

  // ── Motion ────────────────────────────────────────────────────────────────

  /// Apple spring deceleration curve used by every press/morph interaction.
  static const Cubic spring = Cubic(0.16, 1.0, 0.3, 1.0);
  static Curve get springReverse => spring.flipped;

  /// Organic jelly stretch period for sliding pills and switch thumbs.
  static const Duration controlSpring = Duration(milliseconds: 320);
  static const Duration routeTransition = Duration(milliseconds: 440);
  static const Duration morphTransition = Duration(milliseconds: 380);

  /// Press-in duration for [BouncyPressable] compress.
  static const Duration durPress = Duration(milliseconds: 100);

  /// Micro-transition duration (spinners, tick swaps, small fades).
  static const Duration durMicro = Duration(milliseconds: 150);

  /// Standard state-swap duration (icon/color/label changes).
  static const Duration durSwap = Duration(milliseconds: 220);

  /// Press scale for large surfaces (cards, rows): subtle compression.
  static const double pressScaleCard = 0.965;

  /// Press scale for standard controls (buttons, tiles).
  static const double pressScaleControl = 0.94;

  /// Press scale for small chips and pills.
  static const double pressScaleChip = 0.92;

  // ── Radii (continuous squircles, AGENTS.md §2.3) ──────────────────────────

  static const double radiusCard = 22.0;
  static const double radiusInsetGroup = 18.0;
  static const double radiusControl = 16.0;
  static const double radiusPill = 14.0;
  static const double radiusSheet = 38.0;

  // ── Quality profiles ──────────────────────────────────────────────────────

  /// Platform quality profile: shader glass on mobile, blur-only fallback on
  /// Skia/Web and desktop where fragment-shader glass is unsupported or
  /// exceeds budget.
  static GlassQuality get platformDefaultQuality {
    if (kIsWeb) return GlassQuality.minimal;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.macOS => GlassQuality.standard,
      _ => GlassQuality.minimal,
    };
  }

  /// Whether the current platform renders the Impeller premium pipeline.
  static bool get supportsPremiumOptics {
    if (kIsWeb) return false;
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.android => true,
      _ => false,
    };
  }

  /// Premium quality for hero surfaces only (AGENTS.md §4.4): the timeline
  /// play gem, sheet backdrops, and focal CTAs. Falls back to
  /// [GlassQuality.standard] on unsupported pipelines.
  static GlassQuality get heroQuality =>
      supportsPremiumOptics ? GlassQuality.premium : GlassQuality.standard;

  // ── Global LiquidGlassWidgets theme ───────────────────────────────────────

  /// Theme passed to [LiquidGlassWidgets.wrap] in `main.dart`.
  ///
  /// iOS 27 calibrated surfaces as the global material, with the app's
  /// platform quality profile applied to every package widget.
  static GlassThemeData themeData() {
    final quality = platformDefaultQuality;
    return GlassThemeData(
      style: baseStyle,
      light: GlassThemeVariant.ios27Light.copyWith(quality: quality),
      dark: GlassThemeVariant.ios27Dark.copyWith(quality: quality),
    );
  }

  // ── Haptic language ───────────────────────────────────────────────────────
  //
  // One vocabulary for the whole app. Every interaction answers; nothing
  // double-fires; never two haptics in the same frame. Fire on tap-down for
  // presses (via BouncyPressable), on threshold crossing for drags, and on
  // completion for async successes.

  /// Light impact for glass control taps (switches, buttons, pills).
  static void hapticTap() => HapticFeedback.lightImpact();

  /// Selection click for segmented control snapping, slider detents, and
  /// sheet snap points.
  static void hapticSelect() => HapticFeedback.selectionClick();

  /// Medium impact for confirmations: favorite add, jump-to-now, refresh
  /// trigger, long-press engage.
  static void hapticImpact() => HapticFeedback.mediumImpact();

  /// Heavy impact for errors and severe-weather warnings.
  static void hapticError() => HapticFeedback.heavyImpact();

  /// Success pattern: two selection clicks in quick succession (completion
  /// feedback for async successes).
  static Future<void> hapticSuccess() async {
    HapticFeedback.selectionClick();
    await Future<void>.delayed(const Duration(milliseconds: 90));
    HapticFeedback.selectionClick();
  }
}
