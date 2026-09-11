import 'dart:ui';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../providers/favorites_providers.dart';
import '../providers/precipitation_providers.dart';
import '../providers/search_providers.dart';

class PrecipBottomSheet extends ConsumerWidget {
  const PrecipBottomSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pointPrecipitationProvider);
    final notifier = ref.read(pointPrecipitationProvider.notifier);
    final favoritesAsync = ref.watch(favoritesStreamProvider);
    final favoritesController = ref.read(favoritesControllerProvider);

    if (!state.isLoading &&
        state.result == null &&
        state.errorMessage == null) {
      return const SizedBox.shrink();
    }

    final point = state.tappedPoint;
    final isFavorite =
        point != null &&
        favoritesAsync.value?.any(
              (f) =>
                  (f.latitude - point.latitude).abs() < 0.005 &&
                  (f.longitude - point.longitude).abs() < 0.005,
            ) ==
            true;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(left: 16, right: 16, bottom: 90),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xF2181F28),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white24, width: 0.8),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black54,
                    blurRadius: 20,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Text('💧 ', style: TextStyle(fontSize: 16)),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (state.locationName != null &&
                                      state.locationName!.isNotEmpty)
                                    Text(
                                      state.locationName!,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  Text(
                                    'Precipitació acumulada',
                                    style: TextStyle(
                                      fontSize: state.locationName != null
                                          ? 11.5
                                          : 14,
                                      fontWeight: state.locationName != null
                                          ? FontWeight.w500
                                          : FontWeight.w700,
                                      color: state.locationName != null
                                          ? Colors.white60
                                          : Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (point != null)
                            IconButton(
                              icon: Icon(
                                isFavorite
                                    ? Icons.star_rounded
                                    : Icons.star_border_rounded,
                                size: 22,
                                color: isFavorite
                                    ? const Color(0xFFF5A623)
                                    : Colors.white60,
                              ),
                              tooltip: isFavorite
                                  ? 'Elimina de preferits'
                                  : 'Desa com a preferit',
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.only(right: 8),
                              constraints: const BoxConstraints(),
                              onPressed: () async {
                                String name;
                                String displayName;
                                if (state.locationName != null &&
                                    state.locationName!.isNotEmpty) {
                                  name = state.locationName!;
                                  displayName = state.locationName!;
                                } else {
                                  final searchUseCase = ref.read(
                                    searchLocationUseCaseProvider,
                                  );
                                  final resolved = await searchUseCase
                                      .reverseGeocode(
                                        point.latitude,
                                        point.longitude,
                                      );
                                  name = resolved.name;
                                  displayName = resolved.displayName;
                                }
                                final added = await favoritesController
                                    .toggleFavorite(
                                      name: name,
                                      displayName: displayName,
                                      latitude: point.latitude,
                                      longitude: point.longitude,
                                    );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      backgroundColor: const Color(0xF21E2530),
                                      content: Text(
                                        added
                                            ? 'Afegit "$name" als preferits'
                                            : 'Eliminat "$name" dels preferits',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      duration: const Duration(seconds: 2),
                                      behavior: SnackBarBehavior.floating,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        side: const BorderSide(
                                          color: Colors.white24,
                                          width: 0.8,
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                          IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 20,
                              color: Colors.white54,
                            ),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () => notifier.clear(),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  if (state.isLoading) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Column(
                          children: [
                            SizedBox(
                              width: 32,
                              height: 32,
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: Color(0xFF0084FF),
                              ),
                            ),
                            SizedBox(height: 12),
                            Text(
                              'Analitzant 11 imatges del radar...',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ] else if (state.errorMessage != null) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                        state.errorMessage!,
                        style: const TextStyle(
                          color: Color(0xFFFF6B6B),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ] else if (state.result != null) ...[
                    _buildResultView(state.result!),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResultView(dynamic res) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              res.totalMm.toStringAsFixed(1),
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                color: Color(0xFF00D4FF),
              ),
            ),
            const SizedBox(width: 4),
            const Text(
              'mm',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.white70,
              ),
            ),
            const Spacer(),
            Text(
              'Última hora${res.incomplete ? ' · dades parcials' : ''}',
              style: const TextStyle(fontSize: 11.5, color: Colors.white54),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(height: 130, child: _PrecipLineChart(series: res.series)),
        const SizedBox(height: 10),
        const Text(
          'Estimació calculada a partir de la intensitat del radar de pluja de Meteocat (una imatge cada 6 min). No és una mesura directa de pluviòmetre.',
          style: TextStyle(fontSize: 9.5, color: Colors.white38, height: 1.3),
        ),
      ],
    );
  }
}

class _PrecipLineChart extends StatelessWidget {
  final List<dynamic> series; // List<PrecipPointSeries>

  const _PrecipLineChart({required this.series});

  @override
  Widget build(BuildContext context) {
    if (series.isEmpty) return const SizedBox.shrink();

    final spots = <FlSpot>[];
    for (var i = 0; i < series.length; i++) {
      spots.add(FlSpot(i.toDouble(), series[i].cumulativeMm));
    }

    final maxVal = spots.map((s) => s.y).reduce((a, b) => a > b ? a : b);
    final maxY = maxVal <= 0.5 ? 1.0 : (maxVal * 1.25);

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (series.length - 1).toDouble(),
        minY: 0,
        maxY: maxY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxY / 3,
          getDrawingHorizontalLine: (value) =>
              const FlLine(color: Colors.white10, strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: maxY / 2,
              getTitlesWidget: (val, meta) {
                return Text(
                  val.toStringAsFixed(1),
                  style: const TextStyle(color: Colors.white38, fontSize: 9),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 20,
              interval: 2,
              getTitlesWidget: (val, meta) {
                final idx = val.toInt();
                if (idx >= 0 && idx < series.length) {
                  final time = series[idx].time as DateTime;
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      DateFormat('HH:mm').format(time),
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 9,
                      ),
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.25,
            color: const Color(0xFF0084FF),
            barWidth: 2.5,
            isStrokeCapRound: true,
            dotData: const FlDotData(show: true),
            belowBarData: BarAreaData(
              show: true,
              color: const Color(0x260084FF),
            ),
          ),
        ],
      ),
    );
  }
}
