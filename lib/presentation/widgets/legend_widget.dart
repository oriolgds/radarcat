import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../domain/entities/app_entities.dart';
import '../providers/layers_providers.dart';
import 'cupertino_glass.dart';

class LegendWidget extends ConsumerWidget {
  const LegendWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(layerSettingsProvider);
    if (!settings.showLegend) return const SizedBox.shrink();

    final mode = settings.radarMode;
    String title;
    List<Color> colors;
    List<MapEntry<String, double>> labels;

    switch (mode) {
      case RadarMode.snow:
        title = 'Tipus de precipitació';
        colors = AppConstants.parseHexColors(AppConstants.snowHexColors);
        labels = [
          const MapEntry('Pluja', 0.15),
          const MapEntry('Aiguaneu', 0.50),
          const MapEntry('Neu', 0.85),
        ];
        break;
      case RadarMode.accumRain:
        title = 'Pluja acumulada (mm)';
        colors = AppConstants.parseHexColors(AppConstants.rainHexColors);
        labels = [
          const MapEntry('0,1 mm', 0.05),
          const MapEntry('5 mm', 0.30),
          const MapEntry('26 mm', 0.60),
          const MapEntry('100+ mm', 0.90),
        ];
        break;
      case RadarMode.rain:
        title = 'Intensitat de precipitació';
        colors = AppConstants.parseHexColors(AppConstants.rainHexColors);
        labels = [
          const MapEntry('feble', 0.08),
          const MapEntry('moderada', 0.35),
          const MapEntry('forta', 0.68),
          const MapEntry('calamarsa', 0.92),
        ];
        break;
    }

    return CupertinoGlassContainer(
      width: 320,
      borderRadius: 18,
      blurSigma: 22,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      backgroundColor: const Color(0x94161D26),
      borderColor: Colors.white.withValues(alpha: 0.18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF60A5FA),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0xFF60A5FA),
                      blurRadius: 4,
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
                  children: colors
                      .map(
                        (c) => Expanded(
                          child: Container(color: c),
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
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
