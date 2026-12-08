import 'dart:math';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../core/theme/app_glass_theme.dart';
import '../../domain/entities/app_entities.dart';
import '../providers/layers_providers.dart';
import '../providers/radar_providers.dart';
import '../screens/social_media_screen.dart';
import 'cupertino_glass.dart';

/// Performance-architected Layer Control Panel modal.
/// Fully decomposed into granular sub-widgets with fine-grained Riverpod selectors
/// and decoupled 120 FPS slider dragging to prevent full-tree invalidation.
class LayerControlPanel extends StatelessWidget {
  final VoidCallback? onClose;
  final bool isDocked;
  final ScrollController? scrollController;

  const LayerControlPanel({
    super.key,
    this.onClose,
    this.isDocked = false,
    this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final panelWidth = isDocked ? 360.0 : min(mediaQuery.size.width, 500.0);
    final maxHeight = isDocked
        ? mediaQuery.size.height
        : (scrollController != null
              ? double.infinity
              : mediaQuery.size.height * 0.88);

    return CupertinoGlassContainer(
      width: panelWidth,
      borderRadius: isDocked ? 0 : 28.0,
      customBorderRadius: isDocked
          ? BorderRadius.zero
          : const BorderRadius.vertical(top: Radius.circular(28)),
      blurSigma: 24,
      backgroundGradient: kAppleCardBackgroundGradient,
      borderGradient: kAppleCardBorderGradient,
      hideBottomBorder: !isDocked,
      constraints: BoxConstraints(maxHeight: maxHeight),
      padding: EdgeInsets.zero,
      // Liquid crystal blur via liquid_glass_widgets (AGENTS.md §4):
      // - GPU-isolated layer (useOwnLayer: true in AdaptiveGlass)
      // - Standard quality for 60/120 FPS on mobile
      // - platformViewBackdrop for correct map sampling
      enableBlur: true,
      platformViewBackdrop: true,
      quality: GlassQuality.standard,
      child: Column(
        mainAxisSize: (isDocked || scrollController != null)
            ? MainAxisSize.max
            : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header & drag handle for the sheet. Drag-to-dismiss is owned by
          // the modal route's finger-tracking recognizer (enableDrag), so no
          // local drag recognizer competes for the header gestures.
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isDocked) ...[
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.32),
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
              ],

              // Minimalist, Clean Apple Header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 16, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Opcions del mapa',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: -0.4,
                      ),
                    ),
                    // Package-native glass lens button: central specular
                    // highlight and squishy press physics.
                    GlassIconButton(
                      icon: const Icon(
                        CupertinoIcons.xmark,
                        size: 15,
                        color: Colors.white70,
                      ),
                      // Package GlassIconButton is haptic-silent; the panel's
                      // voice answers here (single tap haptic, no pressable
                      // wraps this button).
                      onPressed: () {
                        AppGlassTheme.hapticTap();
                        (onClose ?? Navigator.of(context).pop)();
                      },
                      size: 32,
                      settings: AppGlassTheme.crystalControlInline(),
                      quality: AppGlassTheme.platformDefaultQuality,
                      useOwnLayer: true,
                      semanticLabel: 'Tancar',
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, thickness: 0.6, color: Colors.white12),
            ],
          ),

          // Scrollable Options Content (Accelerated for 120 FPS smoothness)
          Flexible(
            child: SingleChildScrollView(
              controller: scrollController,
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 1. Visual Basemap Selection Cards
                  _BasemapSelectionSection(),
                  SizedBox(height: 22),

                  // 2. Mode Selection & Toggles
                  _RadarAndLayersSection(),
                  SizedBox(height: 22),

                  // 3. Opacities Inset Group with Global and Per-Slider Reset
                  _OpacitiesSection(),
                  SizedBox(height: 22),

                  // 4. Visualització Switches Inset Group
                  _VisualizationSection(),
                  SizedBox(height: 22),

                  // 5. Comunitat & Xarxes Inset Group
                  _CommunitySection(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 1. BASEMAP SELECTION SECTION
// ---------------------------------------------------------------------------
class _BasemapSelectionSection extends ConsumerWidget {
  const _BasemapSelectionSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedBasemap = ref.watch(
      layerSettingsProvider.select((s) => s.basemap),
    );
    final settingsNotifier = ref.read(layerSettingsProvider.notifier);

    // RepaintBoundary like every other scroll section (§4.2): the viewport's
    // repaint scope stops here, so scrolling never replays this subtree's paint.
    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CupertinoSectionTitle(title: 'MAPA BASE'),
          const SizedBox(height: 10),
          SizedBox(
            height: 84,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  _BasemapVisualCard(
                    type: BasemapType.carto,
                    name: 'Carto Light',
                    isSelected: selectedBasemap == BasemapType.carto,
                    previewGradient: const LinearGradient(
                      colors: [Color(0xFFE2E8F0), Color(0xFFCBD5E1)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    icon: CupertinoIcons.sun_max_fill,
                    iconColor: const Color(0xFF64748B),
                    onTap: () => settingsNotifier.setBasemap(BasemapType.carto),
                  ),
                  const SizedBox(width: 10),
                  _BasemapVisualCard(
                    type: BasemapType.osm,
                    name: 'OpenStreetMap',
                    isSelected: selectedBasemap == BasemapType.osm,
                    previewGradient: const LinearGradient(
                      colors: [Color(0xFF334155), Color(0xFF1E293B)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    icon: CupertinoIcons.map_fill,
                    iconColor: const Color(0xFF38BDF8),
                    onTap: () => settingsNotifier.setBasemap(BasemapType.osm),
                  ),
                  const SizedBox(width: 10),
                  _BasemapVisualCard(
                    type: BasemapType.google,
                    name: 'Google Maps',
                    isSelected: selectedBasemap == BasemapType.google,
                    previewGradient: const LinearGradient(
                      colors: [Color(0xFFE0F2FE), Color(0xFFBAE6FD)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    icon: CupertinoIcons.globe,
                    iconColor: const Color(0xFF0284C7),
                    onTap: () =>
                        settingsNotifier.setBasemap(BasemapType.google),
                  ),
                  const SizedBox(width: 10),
                  _BasemapVisualCard(
                    type: BasemapType.pnoa,
                    name: 'Ortofoto',
                    isSelected: selectedBasemap == BasemapType.pnoa,
                    previewGradient: const LinearGradient(
                      colors: [Color(0xFF14532D), Color(0xFF166534)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    icon: CupertinoIcons.camera_fill,
                    iconColor: const Color(0xFF4ADE80),
                    onTap: () => settingsNotifier.setBasemap(BasemapType.pnoa),
                  ),
                  const SizedBox(width: 10),
                  _BasemapVisualCard(
                    type: BasemapType.hillshade,
                    name: 'Relleu',
                    isSelected: selectedBasemap == BasemapType.hillshade,
                    previewGradient: const LinearGradient(
                      colors: [Color(0xFF57534E), Color(0xFF292524)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    icon: CupertinoIcons.triangle_fill,
                    iconColor: const Color(0xFFA8A29E),
                    onTap: () =>
                        settingsNotifier.setBasemap(BasemapType.hillshade),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 2. RADAR & LAYERS SECTION
// ---------------------------------------------------------------------------
class _RadarAndLayersSection extends ConsumerWidget {
  const _RadarAndLayersSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final radarMode = ref.watch(
      layerSettingsProvider.select((s) => s.radarMode),
    );
    final showPrediction = ref.watch(
      layerSettingsProvider.select((s) => s.showPrediction),
    );
    final satelliteEnabled = ref.watch(
      layerSettingsProvider.select((s) => s.satelliteEnabled),
    );
    final cloudsOnly = ref.watch(
      layerSettingsProvider.select((s) => s.cloudsOnly),
    );

    final settingsNotifier = ref.read(layerSettingsProvider.notifier);
    final timelineNotifier = ref.read(timelineProvider.notifier);

    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CupertinoSectionTitle(title: 'CAPES I RADAR'),
          const SizedBox(height: 10),

          // Sliding Segmented Pill for Radar vs Snow vs Llamps
          CupertinoSlidingPillControl<RadarMode>(
            selectedValue: radarMode == RadarMode.snow
                ? RadarMode.snow
                : (radarMode == RadarMode.radarLightning
                      ? RadarMode.radarLightning
                      : RadarMode.rain),
            onValueChanged: (mode) {
              settingsNotifier.setRadarMode(mode);
              timelineNotifier.refreshTimeline(mode);
            },
            options: const [
              CupertinoPillOption(
                value: RadarMode.rain,
                label: 'Pluja',
                icon: CupertinoIcons.drop_fill,
              ),
              CupertinoPillOption(
                value: RadarMode.snow,
                label: 'Pluja / Neu',
                icon: CupertinoIcons.snow,
              ),
              CupertinoPillOption(
                value: RadarMode.radarLightning,
                label: '+ Llamps',
                icon: CupertinoIcons.bolt_fill,
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Inset group for additional layers (Nowcasting & Satellite)
          CupertinoInsetGroup(
            children: [
              _ConditionalReveal(
                show: radarMode == RadarMode.rain,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _LayerActionTile(
                      title: 'Predicció radar a 1 hora',
                      subtitle: 'Estimació de moviment nowcasting',
                      icon: CupertinoIcons.waveform_path_badge_plus,
                      isActive: showPrediction,
                      onTap: () {
                        settingsNotifier.togglePrediction();
                        timelineNotifier.refreshTimeline(radarMode);
                      },
                    ),
                    const CupertinoHairlineDivider(indent: 52),
                  ],
                ),
              ),
              _LayerActionTile(
                title: 'Satèl·lit (Núvols EUMETSAT)',
                subtitle: 'Canal infraroig d’alta resolució',
                icon: CupertinoIcons.cloud_sun_fill,
                isActive: satelliteEnabled,
                onTap: () => settingsNotifier.toggleSatellite(),
              ),
              _ConditionalReveal(
                show: satelliteEnabled,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CupertinoHairlineDivider(indent: 52),
                    _LayerActionTile(
                      title: 'Només màscara de núvols',
                      subtitle: 'Filtra el fons de la imatge de satèl·lit',
                      icon: CupertinoIcons.cloud_fill,
                      isActive: cloudsOnly,
                      onTap: () => settingsNotifier.toggleCloudsOnly(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3. OPACITIES & SIZES SECTION
// ---------------------------------------------------------------------------
class _OpacitiesSection extends ConsumerWidget {
  const _OpacitiesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsNotifier = ref.read(layerSettingsProvider.notifier);
    final satelliteEnabled = ref.watch(
      layerSettingsProvider.select((s) => s.satelliteEnabled),
    );
    final showMunicipis = ref.watch(
      layerSettingsProvider.select((s) => s.showMunicipis),
    );

    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const _CupertinoSectionTitle(title: 'OPACITATS I MIDES'),
              BouncyPressable(
                scaleDown: 0.92,
                onTap: () => settingsNotifier.resetOpacitiesAndSizes(),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF007AFF).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF007AFF).withValues(alpha: 0.3),
                      width: 0.8,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.arrow_counterclockwise,
                        size: 12,
                        color: Color(0xFF60A5FA),
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Restablir',
                        style: TextStyle(
                          color: Color(0xFF60A5FA),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          CupertinoInsetGroup(
            children: [
              const _RadarOpacitySlider(),
              _ConditionalReveal(
                show: satelliteEnabled,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    CupertinoHairlineDivider(indent: 16),
                    _SatelliteOpacitySlider(),
                  ],
                ),
              ),
              const CupertinoHairlineDivider(indent: 16),
              const _ComarquesOpacitySlider(),
              _ConditionalReveal(
                show: showMunicipis,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    CupertinoHairlineDivider(indent: 16),
                    _MunicipisOpacitySlider(),
                  ],
                ),
              ),
              const CupertinoHairlineDivider(indent: 16),
              const _TextOpacitySlider(),
              const CupertinoHairlineDivider(indent: 16),
              const _TextSizeSlider(),
            ],
          ),
        ],
      ),
    );
  }
}

class _RadarOpacitySlider extends ConsumerStatefulWidget {
  const _RadarOpacitySlider();

  @override
  ConsumerState<_RadarOpacitySlider> createState() =>
      _RadarOpacitySliderState();
}

class _RadarOpacitySliderState extends ConsumerState<_RadarOpacitySlider> {
  late double _localValue;

  @override
  void initState() {
    super.initState();
    _localValue = ref.read(layerSettingsProvider.select((s) => s.radarOpacity));
  }

  @override
  void didUpdateWidget(_RadarOpacitySlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Sync with provider when externally changed (e.g., reset button)
    _localValue = ref.read(layerSettingsProvider.select((s) => s.radarOpacity));
  }

  void _onDragUpdate(double v) {
    setState(() => _localValue = v);
  }

  void _onDragEnd(double v) {
    ref.read(layerSettingsProvider.notifier).setRadarOpacity(v);
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CupertinoLiquidSlider(
        label: 'Opacitat Radar',
        value: _localValue,
        defaultValue: 0.8,
        divisions: 20,
        displayValueFormatter: (v) => '${(v * 100).round()}%',
        onChanged: _onDragUpdate,
        onChangeEnd: _onDragEnd,
        onReset: () {
          setState(() => _localValue = 0.8);
          ref.read(layerSettingsProvider.notifier).setRadarOpacity(0.8);
        },
      ),
    );
  }
}

class _SatelliteOpacitySlider extends ConsumerStatefulWidget {
  const _SatelliteOpacitySlider();

  @override
  ConsumerState<_SatelliteOpacitySlider> createState() =>
      _SatelliteOpacitySliderState();
}

class _SatelliteOpacitySliderState
    extends ConsumerState<_SatelliteOpacitySlider> {
  late double _localValue;

  @override
  void initState() {
    super.initState();
    _localValue = ref.read(
      layerSettingsProvider.select((s) => s.satelliteOpacity),
    );
  }

  @override
  void didUpdateWidget(_SatelliteOpacitySlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    _localValue = ref.read(
      layerSettingsProvider.select((s) => s.satelliteOpacity),
    );
  }

  void _onDragUpdate(double v) {
    setState(() => _localValue = v);
  }

  void _onDragEnd(double v) {
    ref.read(layerSettingsProvider.notifier).setSatelliteOpacity(v);
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CupertinoLiquidSlider(
        label: 'Opacitat Satèl·lit',
        value: _localValue,
        defaultValue: 0.85,
        divisions: 20,
        displayValueFormatter: (v) => '${(v * 100).round()}%',
        onChanged: _onDragUpdate,
        onChangeEnd: _onDragEnd,
        onReset: () {
          setState(() => _localValue = 0.85);
          ref.read(layerSettingsProvider.notifier).setSatelliteOpacity(0.85);
        },
      ),
    );
  }
}

class _ComarquesOpacitySlider extends ConsumerStatefulWidget {
  const _ComarquesOpacitySlider();

  @override
  ConsumerState<_ComarquesOpacitySlider> createState() =>
      _ComarquesOpacitySliderState();
}

class _ComarquesOpacitySliderState
    extends ConsumerState<_ComarquesOpacitySlider> {
  late double _localValue;

  @override
  void initState() {
    super.initState();
    _localValue = ref.read(
      layerSettingsProvider.select((s) => s.comarquesOpacity),
    );
  }

  @override
  void didUpdateWidget(_ComarquesOpacitySlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    _localValue = ref.read(
      layerSettingsProvider.select((s) => s.comarquesOpacity),
    );
  }

  void _onDragUpdate(double v) {
    setState(() => _localValue = v);
  }

  void _onDragEnd(double v) {
    ref.read(layerSettingsProvider.notifier).setComarquesOpacity(v);
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CupertinoLiquidSlider(
        label: 'Opacitat Comarques',
        value: _localValue,
        defaultValue: 0.6,
        divisions: 20,
        displayValueFormatter: (v) => '${(v * 100).round()}%',
        onChanged: _onDragUpdate,
        onChangeEnd: _onDragEnd,
        onReset: () {
          setState(() => _localValue = 0.6);
          ref.read(layerSettingsProvider.notifier).setComarquesOpacity(0.6);
        },
      ),
    );
  }
}

class _MunicipisOpacitySlider extends ConsumerStatefulWidget {
  const _MunicipisOpacitySlider();

  @override
  ConsumerState<_MunicipisOpacitySlider> createState() =>
      _MunicipisOpacitySliderState();
}

class _MunicipisOpacitySliderState
    extends ConsumerState<_MunicipisOpacitySlider> {
  late double _localValue;

  @override
  void initState() {
    super.initState();
    _localValue = ref.read(
      layerSettingsProvider.select((s) => s.municipisOpacity),
    );
  }

  @override
  void didUpdateWidget(_MunicipisOpacitySlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    _localValue = ref.read(
      layerSettingsProvider.select((s) => s.municipisOpacity),
    );
  }

  void _onDragUpdate(double v) {
    setState(() => _localValue = v);
  }

  void _onDragEnd(double v) {
    ref.read(layerSettingsProvider.notifier).setMunicipisOpacity(v);
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CupertinoLiquidSlider(
        label: 'Opacitat Municipis',
        value: _localValue,
        defaultValue: 0.4,
        divisions: 20,
        displayValueFormatter: (v) => '${(v * 100).round()}%',
        onChanged: _onDragUpdate,
        onChangeEnd: _onDragEnd,
        onReset: () {
          setState(() => _localValue = 0.4);
          ref.read(layerSettingsProvider.notifier).setMunicipisOpacity(0.4);
        },
      ),
    );
  }
}

class _TextOpacitySlider extends ConsumerStatefulWidget {
  const _TextOpacitySlider();

  @override
  ConsumerState<_TextOpacitySlider> createState() => _TextOpacitySliderState();
}

class _TextOpacitySliderState extends ConsumerState<_TextOpacitySlider> {
  late double _localValue;

  @override
  void initState() {
    super.initState();
    _localValue = ref.read(layerSettingsProvider.select((s) => s.textOpacity));
  }

  @override
  void didUpdateWidget(_TextOpacitySlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    _localValue = ref.read(layerSettingsProvider.select((s) => s.textOpacity));
  }

  void _onDragUpdate(double v) {
    setState(() => _localValue = v);
  }

  void _onDragEnd(double v) {
    ref.read(layerSettingsProvider.notifier).setTextOpacity(v);
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CupertinoLiquidSlider(
        label: 'Opacitat Text',
        value: _localValue,
        defaultValue: 0.9,
        divisions: 20,
        displayValueFormatter: (v) => '${(v * 100).round()}%',
        onChanged: _onDragUpdate,
        onChangeEnd: _onDragEnd,
        onReset: () {
          setState(() => _localValue = 0.9);
          ref.read(layerSettingsProvider.notifier).setTextOpacity(0.9);
        },
      ),
    );
  }
}

class _TextSizeSlider extends ConsumerStatefulWidget {
  const _TextSizeSlider();

  @override
  ConsumerState<_TextSizeSlider> createState() => _TextSizeSliderState();
}

class _TextSizeSliderState extends ConsumerState<_TextSizeSlider> {
  late double _localValue;

  @override
  void initState() {
    super.initState();
    final textSize = ref.read(layerSettingsProvider.select((s) => s.textSize));
    _localValue = (textSize - 6.0) / (24.0 - 6.0);
  }

  @override
  void didUpdateWidget(_TextSizeSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    final textSize = ref.read(layerSettingsProvider.select((s) => s.textSize));
    _localValue = (textSize - 6.0) / (24.0 - 6.0);
  }

  void _onDragUpdate(double v) {
    setState(() => _localValue = v);
  }

  void _onDragEnd(double v) {
    final size = 6.0 + v * (24.0 - 6.0);
    ref.read(layerSettingsProvider.notifier).setTextSize(size);
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CupertinoLiquidSlider(
        label: 'Mida Text Comarques',
        value: _localValue,
        defaultValue: (11.0 - 6.0) / (24.0 - 6.0),
        divisions: 20,
        displayValueFormatter: (v) => '${(6.0 + v * (24.0 - 6.0)).round()} px',
        onChanged: _onDragUpdate,
        onChangeEnd: _onDragEnd,
        onReset: () {
          setState(() => _localValue = (11.0 - 6.0) / (24.0 - 6.0));
          ref.read(layerSettingsProvider.notifier).setTextSize(11.0);
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 4. VISUALIZATION SECTION
// ---------------------------------------------------------------------------
class _VisualizationSection extends ConsumerWidget {
  const _VisualizationSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showMunicipis = ref.watch(
      layerSettingsProvider.select((s) => s.showMunicipis),
    );
    final showLocation = ref.watch(
      layerSettingsProvider.select((s) => s.showLocation),
    );
    final showLegend = ref.watch(
      layerSettingsProvider.select((s) => s.showLegend),
    );
    final showXemaStations = ref.watch(
      layerSettingsProvider.select((s) => s.showXemaStations),
    );
    final settingsNotifier = ref.read(layerSettingsProvider.notifier);

    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CupertinoSectionTitle(title: 'VISUALITZACIÓ'),
          const SizedBox(height: 10),
          CupertinoInsetGroup(
            children: [
              CupertinoGlassSwitchRow(
                label: 'Estacions automàtiques (XEMA)',
                subtitle: 'Mostra les 189 estacions de Meteocat al mapa',
                icon: CupertinoIcons.antenna_radiowaves_left_right,
                value: showXemaStations,
                activeColor: const Color(0xFF007AFF),
                onChanged: (_) => settingsNotifier.toggleXemaStations(),
              ),
              const CupertinoHairlineDivider(indent: 52),
              CupertinoGlassSwitchRow(
                label: 'Mostrar Termes Municipals',
                subtitle: 'Dibuixa els límits municipals de Catalunya',
                icon: CupertinoIcons.map_pin_ellipse,
                value: showMunicipis,
                onChanged: (_) => settingsNotifier.toggleMunicipis(),
              ),
              const CupertinoHairlineDivider(indent: 52),
              CupertinoGlassSwitchRow(
                label: 'Mostrar la meva ubicació',
                subtitle: 'Localització GPS en directe sobre el mapa',
                icon: CupertinoIcons.location_fill,
                value: showLocation,
                activeColor: const Color(0xFF007AFF),
                onChanged: (_) => settingsNotifier.toggleLocation(),
              ),
              const CupertinoHairlineDivider(indent: 52),
              CupertinoGlassSwitchRow(
                label: 'Mostrar Llegenda',
                subtitle: "Escala cromàtica de dBZ i intensitat",
                icon: CupertinoIcons.chart_bar_alt_fill,
                value: showLegend,
                onChanged: (_) => settingsNotifier.toggleLegend(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 5. COMMUNITY SECTION
// ---------------------------------------------------------------------------
class _CommunitySection extends StatelessWidget {
  const _CommunitySection();

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CupertinoSectionTitle(title: 'COMUNITAT I XARXES'),
          const SizedBox(height: 10),
          CupertinoInsetGroup(
            children: [
              _CommunityTile(
                onTap: () {
                  Navigator.of(context).push(
                    LiquidPageRoute(builder: (_) => const SocialMediaScreen()),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Community entry row (V5): BouncyPressable scale + iOS-style pressed tint
/// (white 0.04 → 0.10 — no Material ripple), 2 px chevron nudge on press,
/// and a breathing NOU badge. Press state rides on a raw Listener so the
/// highlight and the BouncyPressable spring share one gesture.
class _CommunityTile extends StatefulWidget {
  final VoidCallback onTap;

  const _CommunityTile({required this.onTap});

  @override
  State<_CommunityTile> createState() => _CommunityTileState();
}

class _CommunityTileState extends State<_CommunityTile> {
  bool _pressed = false;

  void _setPressed(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    return BouncyPressable(
      scaleDown: AppGlassTheme.pressScaleCard,
      onTap: widget.onTap,
      child: Listener(
        onPointerDown: (_) => _setPressed(true),
        onPointerUp: (_) => _setPressed(false),
        onPointerCancel: (_) => _setPressed(false),
        child: AnimatedContainer(
          duration: AppGlassTheme.durPress,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: _pressed ? 0.10 : 0.04),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF2AABEE), Color(0xFF007AFF)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF2AABEE).withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(
                    CupertinoIcons.paperplane_fill,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'Comunitat RadarCAT',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const _BreathingNouBadge(),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Envia fotos al Bot de Telegram i xarxes',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              // Chevron nudges 2 px while pressed.
              TweenAnimationBuilder<double>(
                tween: Tween<double>(end: _pressed ? 2.0 : 0.0),
                duration: AppGlassTheme.durMicro,
                curve: AppGlassTheme.spring,
                builder: (context, nudge, child) =>
                    Transform.translate(offset: Offset(nudge, 0), child: child),
                child: const Icon(
                  CupertinoIcons.chevron_forward,
                  size: 16,
                  color: Colors.white38,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 'NOU' badge rendered statically inside its own [RepaintBoundary].
///
/// The previous version ran a continuous 2 s breathe animation (alpha
/// 0.6→1.0) inside the sheet. Every animation frame re-rasterized the
/// sheet's sigma-24 backdrop blur + all inline glass shaders, stealing GPU
/// time from scroll frames for as long as the panel was open. The badge is
/// now static so scrolling the "Opcions del mapa" modal stays at 60/120 FPS.
class _BreathingNouBadge extends StatelessWidget {
  const _BreathingNouBadge();

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: const Text(
        'NOU',
        style: TextStyle(
          color: Color(0xFF52B6FF),
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// HELPER WIDGETS
// ---------------------------------------------------------------------------

/// Conditional inset-group rows (Predicció, Màscara, Satèl·lit/Municipis
/// opacity sliders): children fade + slide in 8 px while [AnimatedSize]
/// springs the layout height (320 ms) instead of popping. Reduced-motion
/// users get instant mount/unmount.
class _ConditionalReveal extends StatelessWidget {
  final bool show;
  final Widget child;

  const _ConditionalReveal({required this.show, required this.child});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return show
          ? child
          : const SizedBox(width: double.infinity, key: ValueKey('reveal-off'));
    }
    return AnimatedSize(
      duration: AppGlassTheme.controlSpring,
      curve: AppGlassTheme.spring,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: AppGlassTheme.controlSpring,
        switchInCurve: AppGlassTheme.spring,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: AnimatedBuilder(
            animation: animation,
            builder: (context, slideChild) => Transform.translate(
              offset: Offset(0, 8 * (1.0 - animation.value)),
              child: slideChild,
            ),
            child: child,
          ),
        ),
        child: show
            ? KeyedSubtree(key: const ValueKey('reveal-on'), child: child)
            : const SizedBox(
                width: double.infinity,
                key: ValueKey('reveal-off'),
              ),
      ),
    );
  }
}

// NOTE: _GlidingSliderValue was removed in favor of isolated ConsumerStatefulWidget
// sliders with local drag state (RepaintBoundary + onChangeEnd commit).
// This prevents provider-driven rebuilds on every drag frame (plan §4.2).

class _CupertinoSectionTitle extends StatelessWidget {
  final String title;

  const _CupertinoSectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: Colors.white54,
          letterSpacing: -0.2,
        ),
      ),
    );
  }
}

class _BasemapVisualCard extends StatelessWidget {
  final BasemapType type;
  final String name;
  final bool isSelected;
  final LinearGradient previewGradient;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;

  const _BasemapVisualCard({
    required this.type,
    required this.name,
    required this.isSelected,
    required this.previewGradient,
    required this.icon,
    required this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // Inline crystal tint (AGENTS.md §3.4): zero shader glass inside the
    // already-blurred sheet — a static tinted fill plus a painted specular
    // rim keeps the crystal optics at a fraction of the per-frame raster
    // cost (each AdaptiveGlass surface re-runs its fragment shader on every
    // frame this sheet repaints). Selected cards pull the accent into the
    // glass tint.
    final Color glassTint = isSelected
        ? AppGlassTheme.accentBlue.withValues(alpha: 0.30)
        : const Color(0x24FFFFFF);

    return RepaintBoundary(
      child: BouncyPressable(
        scaleDown: 0.94,
        // Basemap pick is a discrete selection: selectionClick, not the
        // pressable's default tap haptic.
        enableHaptic: false,
        onTap: () {
          AppGlassTheme.hapticSelect();
          onTap();
        },
        child: AnimatedContainer(
          duration: AppGlassTheme.controlSpring,
          curve: AppGlassTheme.spring,
          width: 96,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? AppGlassTheme.accentBlueSoft.withValues(alpha: 0.70)
                  : Colors.white.withValues(alpha: 0.16),
              width: isSelected ? 1.2 : 0.8,
            ),
            // Glow always present so AnimatedContainer lerps the blur in/out
            // instead of popping the shadow.
            boxShadow: [
              BoxShadow(
                color: AppGlassTheme.accentBlue.withValues(
                  alpha: isSelected ? 0.45 : 0.0,
                ),
                blurRadius: isSelected ? 12 : 0,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              children: [
                // Layer 0: static crystal tint fill (§3.4)
                Positioned.fill(child: ColoredBox(color: glassTint)),
                // Layer 1: card content
                Padding(
                  padding: const EdgeInsets.all(5),
                  child: Column(
                    children: [
                      Expanded(
                        child: Stack(
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                gradient: previewGradient,
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                            Center(
                              child: Icon(icon, size: 20, color: iconColor),
                            ),
                            // Selection checkmark: spring pop, opacity ride.
                            Positioned(
                              top: 4,
                              right: 4,
                              child: AnimatedScale(
                                scale: isSelected ? 1.0 : 0.0,
                                duration: AppGlassTheme.controlSpring,
                                curve: AppGlassTheme.spring,
                                child: AnimatedOpacity(
                                  opacity: isSelected ? 1.0 : 0.0,
                                  duration: AppGlassTheme.durMicro,
                                  child: Container(
                                    width: 16,
                                    height: 16,
                                    decoration: BoxDecoration(
                                      color: AppGlassTheme.accentBlue,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.5,
                                        ),
                                        width: 0.8,
                                      ),
                                    ),
                                    child: const Icon(
                                      CupertinoIcons.checkmark,
                                      size: 9,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      AnimatedDefaultTextStyle(
                        duration: AppGlassTheme.controlSpring,
                        curve: AppGlassTheme.spring,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: isSelected ? Colors.white : Colors.white70,
                        ),
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                  ),
                ),
                // Layer 2: directional specular rim light (§2.2) replacing the
                // shader's procedural rim — painted once, no fragment shader.
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: SpecularBorderPainter(
                        borderRadius: 16,
                        borderWidth: 1.0,
                        gradient: AppGlassTheme.specularRim(
                          topAlpha: 0.28,
                          bottomAlpha: 0.05,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LayerActionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  const _LayerActionTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // Inline crystal gem for the icon well (§3.4): zero shader glass inside
    // the already-blurred sheet — static tinted fill keeps the active accent;
    // the row border supplies the rim. Check lens likewise.
    final Color gemTint = isActive
        ? AppGlassTheme.accentBlue.withValues(alpha: 0.35)
        : const Color(0x24FFFFFF);
    final Color checkTint = isActive
        ? AppGlassTheme.accentBlue.withValues(alpha: 0.55)
        : const Color(0x1FFFFFFF);

    return BouncyPressable(
      scaleDown: 0.95,
      // Layer toggles are discrete state changes: selectionClick, not the
      // pressable's default tap haptic.
      enableHaptic: false,
      onTap: () {
        AppGlassTheme.hapticSelect();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            // Crystal icon gem
            AnimatedContainer(
              duration: AppGlassTheme.controlSpring,
              curve: AppGlassTheme.spring,
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isActive
                      ? AppGlassTheme.accentBlueSoft.withValues(alpha: 0.70)
                      : Colors.white.withValues(alpha: 0.14),
                  width: 0.8,
                ),
                boxShadow: isActive
                    ? [
                        BoxShadow(
                          color: AppGlassTheme.accentBlue.withValues(
                            alpha: 0.35,
                          ),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: ColoredBox(
                  color: gemTint,
                  child: Center(
                    child: Icon(
                      icon,
                      size: 18,
                      color: isActive
                          ? AppGlassTheme.accentBlueSoft
                          : Colors.white60,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedDefaultTextStyle(
                    duration: AppGlassTheme.controlSpring,
                    curve: AppGlassTheme.spring,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                      color: isActive
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.8),
                      letterSpacing: -0.2,
                    ),
                    child: Text(title),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Colors.white38,
                    ),
                  ),
                ],
              ),
            ),
            // Liquid check lens
            AnimatedContainer(
              duration: AppGlassTheme.controlSpring,
              curve: AppGlassTheme.spring,
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isActive
                      ? AppGlassTheme.accentBlueSoft
                      : Colors.white.withValues(alpha: 0.15),
                  width: 0.8,
                ),
                boxShadow: isActive
                    ? [
                        BoxShadow(
                          color: AppGlassTheme.accentBlue.withValues(
                            alpha: 0.45,
                          ),
                          blurRadius: 8,
                          offset: const Offset(0, 1),
                        ),
                      ]
                    : null,
              ),
              child: ClipOval(
                child: ColoredBox(
                  color: checkTint,
                  child: Center(
                    child: AnimatedScale(
                      scale: isActive ? 1.0 : 0.4,
                      duration: AppGlassTheme.controlSpring,
                      curve: AppGlassTheme.spring,
                      child: AnimatedOpacity(
                        opacity: isActive ? 1.0 : 0.0,
                        duration: AppGlassTheme.durMicro,
                        child: const Icon(
                          CupertinoIcons.checkmark,
                          size: 13,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
