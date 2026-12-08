import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_glass_theme.dart';
import '../../domain/entities/app_entities.dart';
import '../providers/layers_providers.dart';
import 'cupertino_glass.dart';

/// Floating crystal legend resting on the map.
///
/// Liquid crystal behavior (plan §4.2 legend):
/// - Show/hide cross-fades (scale 0.92 + fade + translateY −8, 280 ms spring)
///   instead of the old whole-slab snap.
/// - Mode swaps slide the content up 6 px through an AnimatedSwitcher and
///   tween the swatch colors over 300 ms (liquid morph).
/// - Tap collapses it to a 36 px crystal chip; long-press hides it entirely
///   (hapticImpact). Both speak with a selection detent.
/// - Backdrop sampling suspends while the layer panel is open
///   (`enableBlur: !layerPanelOpen` — the §3.4 static-translucency fallback),
///   fulfilling the suspension promised at radar_screen.dart's modal rule.
class LegendWidget extends ConsumerStatefulWidget {
  /// True while the layer control panel is open: the legend falls back to
  /// static translucent tint (no backdrop blur) to avoid GPU double-sampling
  /// under the sheet's own refraction.
  final bool layerPanelOpen;

  const LegendWidget({super.key, this.layerPanelOpen = false});

  @override
  ConsumerState<LegendWidget> createState() => _LegendWidgetState();
}

class _LegendWidgetState extends ConsumerState<LegendWidget> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    // Fine-grained watch (plan §6.4): only the fields that shape the legend
    // rebuild the glass — not every layer-settings change.
    final (showLegend, mode) = ref.watch(
      layerSettingsProvider.select((s) => (s.showLegend, s.radarMode)),
    );
    final reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final toggleDuration = reduced
        ? Duration.zero
        : const Duration(milliseconds: 280);
    final modeDuration = reduced
        ? Duration.zero
        : const Duration(milliseconds: 260);

    return AnimatedSize(
      duration: toggleDuration,
      curve: AppGlassTheme.spring,
      alignment: Alignment.topLeft,
      child: AnimatedSwitcher(
        duration: toggleDuration,
        switchInCurve: AppGlassTheme.spring,
        switchOutCurve: AppGlassTheme.spring.flipped,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: Transform.translate(
            offset: Offset(0, -8 * (1 - animation.value)),
            child: Transform.scale(
              scale: 0.92 + 0.08 * animation.value,
              alignment: Alignment.topLeft,
              child: child,
            ),
          ),
        ),
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: Alignment.topLeft,
          children: [...previousChildren, ?currentChild],
        ),
        child: !showLegend
            ? const SizedBox.shrink(key: ValueKey('legend-hidden'))
            : _collapsed
            ? _buildCollapsedChip()
            : _buildSlab(mode, modeDuration),
      ),
    );
  }

  /// 36 px crystal chip shown when the legend is collapsed; tap to expand.
  Widget _buildCollapsedChip() {
    return BouncyPressable(
      key: const ValueKey('legend-chip'),
      scaleDown: 0.88,
      // Legend toggle = selectionClick per the haptic master table (§5).
      enableHaptic: false,
      onTap: () {
        AppGlassTheme.hapticSelect();
        setState(() => _collapsed = false);
      },
      child: CupertinoGlassContainer(
        width: 36,
        height: 36,
        borderRadius: 12,
        blurSigma: 16,
        // Backdrop suspension while the layer panel is open (plan §4.2 L6).
        enableBlur: !widget.layerPanelOpen,
        platformViewBackdrop: true,
        padding: EdgeInsets.zero,
        child: const Center(
          child: Icon(
            CupertinoIcons.chart_bar_alt_fill,
            size: 16,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _buildSlab(RadarMode mode, Duration modeDuration) {
    final (
      String title,
      List<Color> colors,
      List<MapEntry<String, double>> labels,
    ) = _legendContent(
      mode,
    );

    return BouncyPressable(
      key: const ValueKey('legend-slab'),
      scaleDown: 0.97,
      enableHaptic: false,
      onTap: () {
        AppGlassTheme.hapticSelect();
        setState(() => _collapsed = true);
      },
      onLongPress: () {
        // Long-press: mediumImpact + hide (plan §4.2 legend affordance).
        AppGlassTheme.hapticImpact();
        ref.read(layerSettingsProvider.notifier).toggleLegend();
      },
      child: CupertinoGlassContainer(
        width: 320,
        borderRadius: 20,
        blurSigma: 18,
        // Backdrop suspension while the layer panel is open (plan §4.2 L6):
        // static translucency fallback instead of a second GPU sample under
        // the sheet's refraction.
        enableBlur: !widget.layerPanelOpen,
        platformViewBackdrop: true,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: AnimatedSwitcher(
          duration: modeDuration,
          switchInCurve: AppGlassTheme.spring,
          switchOutCurve: AppGlassTheme.spring.flipped,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: Transform.translate(
              offset: Offset(0, 6 * (1 - animation.value)),
              child: child,
            ),
          ),
          child: KeyedSubtree(
            key: ValueKey(mode),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF007AFF),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF007AFF)
                                .withValues(alpha: 0.65),
                            blurRadius: 6,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                      width: 0.8,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: SizedBox(
                      height: 12,
                      child: Row(
                        // Swatch colors tween over 300 ms on mode swap —
                        // the legend morphs instead of hard-cutting.
                        children: colors
                            .map(
                              (c) => Expanded(
                                child: TweenAnimationBuilder<Color?>(
                                  tween: Tween(end: c),
                                  duration: modeDuration,
                                  curve: Curves.easeOut,
                                  builder: (context, color, _) =>
                                      Container(color: color ?? c),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                SizedBox(
                  height: 14,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      return Stack(
                        children: labels.map((entry) {
                          final leftPos = (width * entry.value) - 20;
                          return Positioned(
                            left: leftPos.clamp(0.0, width - 40),
                            child: Text(
                              entry.key,
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.white70,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ),
                if (mode == RadarMode.radarLightning) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF9333EA)
                              .withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: const Color(0xFFC084FC)
                                .withValues(alpha: 0.6),
                            width: 0.8,
                          ),
                        ),
                        child: const Icon(
                          CupertinoIcons.bolt_fill,
                          size: 13,
                          color: Color(0xFFFDE047),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'Creus/Símbols = Descàrregues elèctriques (Llamps)',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  (String, List<Color>, List<MapEntry<String, double>>) _legendContent(
    RadarMode mode,
  ) {
    switch (mode) {
      case RadarMode.snow:
        return (
          'Tipus de precipitació',
          AppConstants.parseHexColors(AppConstants.snowHexColors),
          const [
            MapEntry('Pluja', 0.15),
            MapEntry('Aiguaneu', 0.50),
            MapEntry('Neu', 0.85),
          ],
        );
      case RadarMode.accumRain:
        return (
          'Pluja acumulada (mm)',
          AppConstants.parseHexColors(AppConstants.rainHexColors),
          const [
            MapEntry('0,1 mm', 0.05),
            MapEntry('5 mm', 0.30),
            MapEntry('26 mm', 0.60),
            MapEntry('100+ mm', 0.90),
          ],
        );
      case RadarMode.rain:
        return (
          'Intensitat de precipitació',
          AppConstants.parseHexColors(AppConstants.rainHexColors),
          const [
            MapEntry('feble', 0.08),
            MapEntry('moderada', 0.35),
            MapEntry('forta', 0.68),
            MapEntry('calamarsa', 0.92),
          ],
        );
      case RadarMode.radarLightning:
        return (
          'Radar + Llamps (Descarregues)',
          AppConstants.parseHexColors(AppConstants.rainHexColors),
          const [
            MapEntry('feble', 0.08),
            MapEntry('moderada', 0.35),
            MapEntry('forta', 0.68),
            MapEntry('calamarsa', 0.92),
          ],
        );
    }
  }
}
