import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../domain/entities/app_entities.dart';
import '../providers/layers_providers.dart';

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

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Container(
          width: 320,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xCC1A212B),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white24, width: 0.8),
            boxShadow: const [
              BoxShadow(
                color: Colors.black38,
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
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
              const SizedBox(height: 4),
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
                              fontSize: 9.5,
                              color: Colors.white70,
                              fontWeight: FontWeight.w500,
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
        ),
      ),
    );
  }
}
