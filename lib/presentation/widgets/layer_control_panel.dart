import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/entities/app_entities.dart';
import '../providers/layers_providers.dart';
import '../providers/radar_providers.dart';

class LayerControlPanel extends ConsumerWidget {
  const LayerControlPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(layerSettingsProvider);
    final settingsNotifier = ref.read(layerSettingsProvider.notifier);
    final timelineNotifier = ref.read(timelineProvider.notifier);

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          width: 300,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.78,
          ),
          decoration: BoxDecoration(
            color: const Color(0xF0181F28),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white24, width: 0.8),
            boxShadow: const [
              BoxShadow(
                color: Colors.black54,
                blurRadius: 18,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'OPCIONS DEL MAPA',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: 0.8,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20, color: Colors.white54),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Basemap Selection
                const _SectionTitle(title: 'MAPA BASE'),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white10,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white24, width: 0.8),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<BasemapType>(
                      value: settings.basemap,
                      isExpanded: true,
                      dropdownColor: const Color(0xFF1E242B),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white70),
                      items: BasemapType.values.map((type) {
                        return DropdownMenuItem(
                          value: type,
                          child: Text(type.displayName),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) settingsNotifier.setBasemap(val);
                      },
                    ),
                  ),
                ),
                const Divider(height: 22, color: Colors.white12),

                // Meteocat / Layers Modes
                const _SectionTitle(title: 'CAPES METEOCAT I SATÈL·LIT'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _ModeButton(
                        label: 'Radar',
                        icon: Icons.grain_rounded,
                        isActive: settings.radarMode == RadarMode.rain,
                        onTap: () {
                          settingsNotifier.setRadarMode(RadarMode.rain);
                          timelineNotifier.refreshTimeline(RadarMode.rain);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ModeButton(
                        label: 'Pluja/Neu',
                        icon: Icons.ac_unit_rounded,
                        isActive: settings.radarMode == RadarMode.snow,
                        onTap: () {
                          settingsNotifier.setRadarMode(RadarMode.snow);
                          timelineNotifier.refreshTimeline(RadarMode.snow);
                        },
                      ),
                    ),
                  ],
                ),
                if (settings.radarMode == RadarMode.rain) ...[
                  const SizedBox(height: 8),
                  _ModeButton(
                    label: 'Predicció radar a 1 hora',
                    icon: Icons.auto_graph_rounded,
                    isActive: settings.showPrediction,
                    onTap: () {
                      settingsNotifier.togglePrediction();
                      timelineNotifier.refreshTimeline(settings.radarMode);
                    },
                  ),
                ],
                const SizedBox(height: 8),

                // Satellite Mode Buttons
                _ModeButton(
                  label: 'Satèl·lit (Núvols EUMETSAT)',
                  icon: Icons.cloud_outlined,
                  isActive: settings.satelliteEnabled,
                  onTap: () => settingsNotifier.toggleSatellite(),
                ),
                if (settings.satelliteEnabled) ...[
                  const SizedBox(height: 6),
                  _ModeButton(
                    label: 'Satèl·lit: Només núvols',
                    icon: Icons.filter_drama_rounded,
                    isActive: settings.cloudsOnly,
                    onTap: () => settingsNotifier.toggleCloudsOnly(),
                  ),
                ],
                const Divider(height: 22, color: Colors.white12),

                // Opacity Sliders
                const _SectionTitle(title: 'OPACITATS I MIDES'),
                _SliderRow(
                  label: 'Opacitat Radar',
                  value: settings.radarOpacity,
                  displayValue: '${(settings.radarOpacity * 100).round()}%',
                  onChanged: (v) => settingsNotifier.setRadarOpacity(v),
                ),
                if (settings.satelliteEnabled)
                  _SliderRow(
                    label: 'Opacitat Satèl·lit',
                    value: settings.satelliteOpacity,
                    displayValue: '${(settings.satelliteOpacity * 100).round()}%',
                    onChanged: (v) => settingsNotifier.setSatelliteOpacity(v),
                  ),
                _SliderRow(
                  label: 'Opacitat Comarques',
                  value: settings.comarquesOpacity,
                  displayValue: '${(settings.comarquesOpacity * 100).round()}%',
                  onChanged: (v) => settingsNotifier.setComarquesOpacity(v),
                ),
                if (settings.showMunicipis)
                  _SliderRow(
                    label: 'Opacitat Municipis',
                    value: settings.municipisOpacity,
                    displayValue: '${(settings.municipisOpacity * 100).round()}%',
                    onChanged: (v) => settingsNotifier.setMunicipisOpacity(v),
                  ),
                _SliderRow(
                  label: 'Opacitat Text',
                  value: settings.textOpacity,
                  displayValue: '${(settings.textOpacity * 100).round()}%',
                  onChanged: (v) => settingsNotifier.setTextOpacity(v),
                ),
                _SliderRow(
                  label: 'Mida Text Comarques',
                  value: (settings.textSize - 6.0) / (24.0 - 6.0),
                  displayValue: '${settings.textSize.round()} px',
                  onChanged: (v) {
                    final size = 6.0 + v * (24.0 - 6.0);
                    settingsNotifier.setTextSize(size);
                  },
                ),
                const Divider(height: 22, color: Colors.white12),

                // Additional Toggles
                const _SectionTitle(title: 'VISUALITZACIÓ'),
                _CheckboxRow(
                  label: 'Mostrar Termes Municipals',
                  value: settings.showMunicipis,
                  onChanged: (_) => settingsNotifier.toggleMunicipis(),
                ),
                _CheckboxRow(
                  label: 'Mostrar la meva ubicació',
                  value: settings.showLocation,
                  textColor: const Color(0xFF0084FF),
                  onChanged: (_) => settingsNotifier.toggleLocation(),
                ),
                _CheckboxRow(
                  label: 'Mostrar Llegenda',
                  value: settings.showLegend,
                  onChanged: (_) => settingsNotifier.toggleLegend(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: Colors.white54,
        letterSpacing: 0.6,
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  const _ModeButton({
    required this.label,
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
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isActive ? const Color(0xFF0084FF) : Colors.white10,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isActive ? const Color(0xFF00D4FF) : Colors.white24,
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: isActive ? Colors.white : Colors.white70),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    color: isActive ? Colors.white : Colors.white70,
                    fontSize: 12,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  final String label;
  final double value;
  final String displayValue;
  final ValueChanged<double> onChanged;

  const _SliderRow({
    required this.label,
    required this.value,
    required this.displayValue,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: const TextStyle(color: Colors.white70, fontSize: 11.5),
              ),
              Text(
                displayValue,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: const Color(0xFF0084FF),
              inactiveTrackColor: Colors.white12,
              thumbColor: Colors.white,
            ),
            child: Slider(
              value: value.clamp(0.0, 1.0),
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckboxRow extends StatelessWidget {
  final String label;
  final bool value;
  final Color? textColor;
  final ValueChanged<bool?> onChanged;

  const _CheckboxRow({
    required this.label,
    required this.value,
    this.textColor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                color: textColor ?? Colors.white70,
                fontSize: 12,
                fontWeight: textColor != null ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
            SizedBox(
              width: 20,
              height: 20,
              child: Checkbox(
                value: value,
                activeColor: const Color(0xFF0084FF),
                checkColor: Colors.white,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: onChanged,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
