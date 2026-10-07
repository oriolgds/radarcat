import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/app_entities.dart';
import '../providers/layers_providers.dart';
import '../providers/radar_providers.dart';
import '../screens/social_media_screen.dart';
import 'cupertino_glass.dart';

class LayerControlPanel extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsNotifier = ref.read(layerSettingsProvider.notifier);
    final timelineNotifier = ref.read(timelineProvider.notifier);

    final mediaQuery = MediaQuery.of(context);
    final panelWidth = isDocked ? 360.0 : min(mediaQuery.size.width, 500.0);
    final maxHeight = isDocked
        ? mediaQuery.size.height
        : mediaQuery.size.height * 0.88;

    return CupertinoGlassContainer(
      width: panelWidth,
      borderRadius: isDocked ? 0 : 28.0,
      blurSigma: 24.0,
      backgroundColor: const Color(0x66162232),
      borderColor: isDocked
          ? Colors.white.withValues(alpha: 0.12)
          : Colors.white.withValues(alpha: 0.28),
      constraints: BoxConstraints(maxHeight: maxHeight),
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: isDocked ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header & drag handle for the sheet
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Cupertino Sheet Drag Handle (Portrait only)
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
                    BouncyPressable(
                      onTap: onClose ?? () => Navigator.of(context).pop(),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                        child: const Center(
                          child: Icon(
                            CupertinoIcons.xmark,
                            size: 15,
                            color: Colors.white70,
                          ),
                        ),
                      ),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 1. Visual Basemap Selection Cards
                  Consumer(
                    builder: (context, ref, _) {
                      final settings = ref.watch(layerSettingsProvider);
                      return Column(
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
                                    isSelected:
                                        settings.basemap == BasemapType.carto,
                                    previewGradient: const LinearGradient(
                                      colors: [
                                        Color(0xFFE2E8F0),
                                        Color(0xFFCBD5E1),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    icon: CupertinoIcons.sun_max_fill,
                                    iconColor: const Color(0xFF64748B),
                                    onTap: () => settingsNotifier.setBasemap(
                                      BasemapType.carto,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  _BasemapVisualCard(
                                    type: BasemapType.osm,
                                    name: 'OpenStreetMap',
                                    isSelected:
                                        settings.basemap == BasemapType.osm,
                                    previewGradient: const LinearGradient(
                                      colors: [
                                        Color(0xFF334155),
                                        Color(0xFF1E293B),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    icon: CupertinoIcons.map_fill,
                                    iconColor: const Color(0xFF38BDF8),
                                    onTap: () => settingsNotifier.setBasemap(
                                      BasemapType.osm,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  _BasemapVisualCard(
                                    type: BasemapType.google,
                                    name: 'Google Maps',
                                    isSelected:
                                        settings.basemap == BasemapType.google,
                                    previewGradient: const LinearGradient(
                                      colors: [
                                        Color(0xFFE0F2FE),
                                        Color(0xFFBAE6FD),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    icon: CupertinoIcons.globe,
                                    iconColor: const Color(0xFF0284C7),
                                    onTap: () => settingsNotifier.setBasemap(
                                      BasemapType.google,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  _BasemapVisualCard(
                                    type: BasemapType.pnoa,
                                    name: 'Ortofoto',
                                    isSelected:
                                        settings.basemap == BasemapType.pnoa,
                                    previewGradient: const LinearGradient(
                                      colors: [
                                        Color(0xFF14532D),
                                        Color(0xFF166534),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    icon: CupertinoIcons.camera_fill,
                                    iconColor: const Color(0xFF4ADE80),
                                    onTap: () => settingsNotifier.setBasemap(
                                      BasemapType.pnoa,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  _BasemapVisualCard(
                                    type: BasemapType.hillshade,
                                    name: 'Relleu',
                                    isSelected:
                                        settings.basemap ==
                                        BasemapType.hillshade,
                                    previewGradient: const LinearGradient(
                                      colors: [
                                        Color(0xFF57534E),
                                        Color(0xFF292524),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    icon: CupertinoIcons.triangle_fill,
                                    iconColor: const Color(0xFFA8A29E),
                                    onTap: () => settingsNotifier.setBasemap(
                                      BasemapType.hillshade,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),

                  const SizedBox(height: 22),

                  // 2. Mode Selection & Toggles
                  RepaintBoundary(
                    child: Consumer(
                      builder: (context, ref, _) {
                        final settings = ref.watch(layerSettingsProvider);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _CupertinoSectionTitle(
                              title: 'CAPES I RADAR',
                            ),
                            const SizedBox(height: 10),

                            // Sliding Segmented Pill for Radar vs Snow
                            CupertinoSlidingPillControl<RadarMode>(
                              selectedValue:
                                  settings.radarMode == RadarMode.snow
                                  ? RadarMode.snow
                                  : RadarMode.rain,
                              onValueChanged: (mode) {
                                settingsNotifier.setRadarMode(mode);
                                timelineNotifier.refreshTimeline(mode);
                              },
                              options: const [
                                CupertinoPillOption(
                                  value: RadarMode.rain,
                                  label: 'Radar (Pluja)',
                                  icon: CupertinoIcons.drop_fill,
                                ),
                                CupertinoPillOption(
                                  value: RadarMode.snow,
                                  label: 'Pluja / Neu',
                                  icon: CupertinoIcons.snow,
                                ),
                              ],
                            ),

                            const SizedBox(height: 10),

                            // Inset group for additional layers (Nowcasting & Satellite)
                            CupertinoInsetGroup(
                              children: [
                                if (settings.radarMode == RadarMode.rain) ...[
                                  _LayerActionTile(
                                    title: 'Predicció radar a 1 hora',
                                    subtitle:
                                        'Estimació de moviment nowcasting',
                                    icon:
                                        CupertinoIcons.waveform_path_badge_plus,
                                    isActive: settings.showPrediction,
                                    onTap: () {
                                      settingsNotifier.togglePrediction();
                                      timelineNotifier.refreshTimeline(
                                        settings.radarMode,
                                      );
                                    },
                                  ),
                                  const CupertinoHairlineDivider(indent: 52),
                                ],
                                _LayerActionTile(
                                  title: 'Satèl·lit (Núvols EUMETSAT)',
                                  subtitle: 'Canal infraroig d’alta resolució',
                                  icon: CupertinoIcons.cloud_sun_fill,
                                  isActive: settings.satelliteEnabled,
                                  onTap: () =>
                                      settingsNotifier.toggleSatellite(),
                                ),
                                if (settings.satelliteEnabled) ...[
                                  const CupertinoHairlineDivider(indent: 52),
                                  _LayerActionTile(
                                    title: 'Només màscara de núvols',
                                    subtitle: 'Filtra el fons de la imatge de satèl·lit',
                                    icon: CupertinoIcons.cloud_fill,
                                    isActive: settings.cloudsOnly,
                                    onTap: () =>
                                        settingsNotifier.toggleCloudsOnly(),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 22),

                  // 3. Opacities Inset Group with Global and Per-Slider Reset
                  RepaintBoundary(
                    child: Consumer(
                      builder: (context, ref, _) {
                        final settings = ref.watch(layerSettingsProvider);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const _CupertinoSectionTitle(
                                  title: 'OPACITATS I MIDES',
                                ),
                                BouncyPressable(
                                  scaleDown: 0.92,
                                  onTap: () =>
                                      settingsNotifier.resetOpacitiesAndSizes(),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF007AFF)
                                          .withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: const Color(0xFF007AFF)
                                            .withValues(alpha: 0.3),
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
                                _CupertinoGroupedSlider(
                                  label: 'Opacitat Radar',
                                  value: settings.radarOpacity,
                                  defaultValue: 0.8,
                                  displayValue:
                                      '${(settings.radarOpacity * 100).round()}%',
                                  onChanged: (v) =>
                                      settingsNotifier.setRadarOpacity(v),
                                  onReset: () =>
                                      settingsNotifier.setRadarOpacity(0.8),
                                ),
                                if (settings.satelliteEnabled) ...[
                                  const CupertinoHairlineDivider(indent: 16),
                                  _CupertinoGroupedSlider(
                                    label: 'Opacitat Satèl·lit',
                                    value: settings.satelliteOpacity,
                                    defaultValue: 0.85,
                                    displayValue:
                                        '${(settings.satelliteOpacity * 100).round()}%',
                                    onChanged: (v) =>
                                        settingsNotifier.setSatelliteOpacity(v),
                                    onReset: () => settingsNotifier
                                        .setSatelliteOpacity(0.85),
                                  ),
                                ],
                                const CupertinoHairlineDivider(indent: 16),
                                _CupertinoGroupedSlider(
                                  label: 'Opacitat Comarques',
                                  value: settings.comarquesOpacity,
                                  defaultValue: 0.6,
                                  displayValue:
                                      '${(settings.comarquesOpacity * 100).round()}%',
                                  onChanged: (v) =>
                                      settingsNotifier.setComarquesOpacity(v),
                                  onReset: () =>
                                      settingsNotifier.setComarquesOpacity(0.6),
                                ),
                                if (settings.showMunicipis) ...[
                                  const CupertinoHairlineDivider(indent: 16),
                                  _CupertinoGroupedSlider(
                                    label: 'Opacitat Municipis',
                                    value: settings.municipisOpacity,
                                    defaultValue: 0.4,
                                    displayValue:
                                        '${(settings.municipisOpacity * 100).round()}%',
                                    onChanged: (v) =>
                                        settingsNotifier.setMunicipisOpacity(v),
                                    onReset: () => settingsNotifier
                                        .setMunicipisOpacity(0.4),
                                  ),
                                ],
                                const CupertinoHairlineDivider(indent: 16),
                                _CupertinoGroupedSlider(
                                  label: 'Opacitat Text',
                                  value: settings.textOpacity,
                                  defaultValue: 0.9,
                                  displayValue:
                                      '${(settings.textOpacity * 100).round()}%',
                                  onChanged: (v) =>
                                      settingsNotifier.setTextOpacity(v),
                                  onReset: () =>
                                      settingsNotifier.setTextOpacity(0.9),
                                ),
                                const CupertinoHairlineDivider(indent: 16),
                                _CupertinoGroupedSlider(
                                  label: 'Mida Text Comarques',
                                  value:
                                      (settings.textSize - 6.0) / (24.0 - 6.0),
                                  defaultValue: (11.0 - 6.0) / (24.0 - 6.0),
                                  displayValue:
                                      '${settings.textSize.round()} px',
                                  onChanged: (v) {
                                    final size = 6.0 + v * (24.0 - 6.0);
                                    settingsNotifier.setTextSize(size);
                                  },
                                  onReset: () =>
                                      settingsNotifier.setTextSize(11.0),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 22),

                  // 4. Visualització Switches Inset Group
                  RepaintBoundary(
                    child: Consumer(
                      builder: (context, ref, _) {
                        final settings = ref.watch(layerSettingsProvider);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _CupertinoSectionTitle(
                              title: 'VISUALITZACIÓ',
                            ),
                            const SizedBox(height: 10),
                            CupertinoInsetGroup(
                              children: [
                                CupertinoGlassSwitchRow(
                                  label: 'Mostrar Termes Municipals',
                                  subtitle: 'Dibuixa els límits municipals de Catalunya',
                                  icon: CupertinoIcons.map_pin_ellipse,
                                  value: settings.showMunicipis,
                                  onChanged: (_) =>
                                      settingsNotifier.toggleMunicipis(),
                                ),
                                const CupertinoHairlineDivider(indent: 52),
                                CupertinoGlassSwitchRow(
                                  label: 'Mostrar la meva ubicació',
                                  subtitle: 'Localització GPS en directe sobre el mapa',
                                  icon: CupertinoIcons.location_fill,
                                  value: settings.showLocation,
                                  activeColor: const Color(0xFF007AFF),
                                  onChanged: (_) =>
                                      settingsNotifier.toggleLocation(),
                                ),
                                const CupertinoHairlineDivider(indent: 52),
                                CupertinoGlassSwitchRow(
                                  label: 'Mostrar Llegenda',
                                  subtitle:
                                      "Escala cromàtica de dBZ i intensitat",
                                  icon: CupertinoIcons.chart_bar_alt_fill,
                                  value: settings.showLegend,
                                  onChanged: (_) =>
                                      settingsNotifier.toggleLegend(),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 22),

                  // 5. Comunitat & Xarxes Inset Group
                  RepaintBoundary(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _CupertinoSectionTitle(
                          title: 'COMUNITAT I XARXES',
                        ),
                        const SizedBox(height: 10),
                        CupertinoInsetGroup(
                          children: [
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  if (!isDocked) Navigator.of(context).pop();
                                  Navigator.of(context).push(
                                    LiquidPageRoute(
                                      builder: (_) => const SocialMediaScreen(),
                                    ),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 13,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 42,
                                        height: 42,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            13,
                                          ),
                                          gradient: const LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [
                                              Color(0xFF2AABEE),
                                              Color(0xFF007AFF),
                                            ],
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFF2AABEE)
                                                  .withValues(alpha: 0.35),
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
                                      const Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Text(
                                                  'Comunitat RadarCAT',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w600,
                                                    letterSpacing: -0.2,
                                                  ),
                                                ),
                                                SizedBox(width: 6),
                                                Text(
                                                  'NOU',
                                                  style: TextStyle(
                                                    color: Color(0xFF52B6FF),
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            SizedBox(height: 2),
                                            Text(
                                              'Envia fotos al Bot de Telegram i xarxes',
                                              style: TextStyle(
                                                color: Colors.white54,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Icon(
                                        CupertinoIcons.chevron_forward,
                                        size: 16,
                                        color: Colors.white38,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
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
    return RepaintBoundary(
      child: BouncyPressable(
        scaleDown: 0.94,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 96,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF007AFF).withValues(alpha: 0.22)
                : const Color(0x30182436),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF60A5FA)
                  : Colors.white.withValues(alpha: 0.16),
              width: isSelected ? 1.8 : 0.8,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: const Color(0xFF007AFF).withValues(alpha: 0.45),
                      blurRadius: 12,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: [
              // Miniature preview swatch
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: previewGradient,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Center(child: Icon(icon, size: 20, color: iconColor)),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? Colors.white : Colors.white70,
                ),
              ),
              const SizedBox(height: 2),
            ],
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
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: isActive
                      ? const Color(0xFF007AFF).withValues(alpha: 0.30)
                      : const Color(0x30182436),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isActive
                        ? const Color(0xFF60A5FA).withValues(alpha: 0.7)
                        : Colors.white.withValues(alpha: 0.14),
                    width: 0.8,
                  ),
                  boxShadow: isActive
                      ? [
                          BoxShadow(
                            color: const Color(0xFF007AFF)
                                .withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: Icon(
                    icon,
                    size: 18,
                    color: isActive ? const Color(0xFF60A5FA) : Colors.white60,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: isActive
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: isActive
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.8),
                        letterSpacing: -0.2,
                      ),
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
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isActive
                      ? const Color(0xFF007AFF)
                      : Colors.white.withValues(alpha: 0.08),
                  border: Border.all(
                    color: isActive
                        ? const Color(0xFF60A5FA)
                        : Colors.white.withValues(alpha: 0.15),
                    width: 0.8,
                  ),
                  boxShadow: isActive
                      ? [
                          BoxShadow(
                            color: const Color(0xFF007AFF)
                                .withValues(alpha: 0.45),
                            blurRadius: 8,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: Icon(
                    CupertinoIcons.checkmark,
                    size: 13,
                    color: isActive ? Colors.white : Colors.transparent,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CupertinoGroupedSlider extends StatelessWidget {
  final String label;
  final double value;
  final double? defaultValue;
  final String displayValue;
  final ValueChanged<double> onChanged;
  final VoidCallback? onReset;

  const _CupertinoGroupedSlider({
    required this.label,
    required this.value,
    this.defaultValue,
    required this.displayValue,
    required this.onChanged,
    this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    return CupertinoLiquidSlider(
      label: label,
      value: value,
      defaultValue: defaultValue,
      displayValue: displayValue,
      onChanged: onChanged,
      onReset: onReset,
    );
  }
}
