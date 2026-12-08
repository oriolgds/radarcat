import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_glass_theme.dart';

/// Formats a cumulative millimetre reading into the app's Catalan intensity
/// vocabulary.
String formatPrecipIntensity(double mm) {
  if (mm < 0.1) return 'Sense pluja';
  if (mm < 2.0) return 'Pluja feble';
  if (mm < 15.0) return 'Pluja moderada';
  return 'Pluja forta';
}

/// Compact cumulative-precipitation evolution line chart (crystal styling).
///
/// One-shot 600 ms draw-in on new data: the revealed points scale up from 0
/// on the house spring curve, keyed on the dataset so a fresh fetch restarts
/// it while plain rebuilds stay settled. Skipped entirely when the platform
/// disables animations. Touch-inspectable via the built-in glass tooltip
/// (tinted translucency + specular rim, tabular figures).
class PrecipLineChart extends StatelessWidget {
  final List<dynamic> series; // List<PrecipPointSeries>

  const PrecipLineChart({super.key, required this.series});

  @override
  Widget build(BuildContext context) {
    if (series.isEmpty) return const SizedBox.shrink();

    final maxVal = series
        .map((s) => (s.cumulativeMm as num).toDouble())
        .reduce((a, b) => a > b ? a : b);
    final maxY = maxVal <= 0.5 ? 1.0 : (maxVal * 1.25);
    final bottomInterval = (series.length <= 5)
        ? 1.0
        : (series.length / 4.0).clamp(2.0, 16.0);
    final reducedMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return RepaintBoundary(
      // Keyed on the dataset identity: new data restarts the one-shot
      // draw-in; rebuilds with the same series keep it settled.
      child: TweenAnimationBuilder<double>(
        key: ValueKey<List<dynamic>>(series),
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: reducedMotion
            ? Duration.zero
            : const Duration(milliseconds: 600),
        curve: AppGlassTheme.spring,
        builder: (context, t, _) {
          final spots = <FlSpot>[];
          for (var i = 0; i < series.length; i++) {
            spots.add(FlSpot(i.toDouble(), series[i].cumulativeMm * t));
          }

          return LineChart(
            LineChartData(
              minX: 0,
              maxX: (series.length - 1).toDouble(),
              minY: 0,
              maxY: maxY,
              lineTouchData: LineTouchData(
                enabled: true,
                touchTooltipData: LineTouchTooltipData(
                  tooltipBorderRadius: BorderRadius.circular(10),
                  tooltipMargin: 8,
                  tooltipPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  maxContentWidth: 140,
                  getTooltipColor: (spot) => const Color(0xD0142232),
                  tooltipBorder: BorderSide(
                    color: Colors.white.withValues(alpha: 0.35),
                    width: 1,
                  ),
                  getTooltipItems: (touchedSpots) => touchedSpots.map((spot) {
                    final idx = spot.x.toInt();
                    final time = (idx >= 0 && idx < series.length)
                        ? DateFormat('HH:mm')
                              .format(series[idx].time as DateTime)
                        : null;
                    final label = time == null
                        ? '${spot.y.toStringAsFixed(1)} mm'
                        : '$time · ${spot.y.toStringAsFixed(1)} mm';
                    return LineTooltipItem(
                      label,
                      const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    );
                  }).toList(),
                ),
              ),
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
                    reservedSize: 24,
                    interval: maxY / 2,
                    getTitlesWidget: (val, meta) {
                      return Text(
                        val.toStringAsFixed(1),
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 8.5,
                        ),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 18,
                    interval: bottomInterval,
                    getTitlesWidget: (val, meta) {
                      final idx = val.toInt();
                      if (idx >= 0 && idx < series.length) {
                        final time = series[idx].time as DateTime;
                        return Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            DateFormat('HH:mm').format(time),
                            style: const TextStyle(
                              color: Colors.white38,
                              fontSize: 8.5,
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
                  curveSmoothness: 0.35,
                  gradient: const LinearGradient(
                    colors: [Color(0xFF00D4FF), Color(0xFF007AFF)],
                  ),
                  barWidth: 2.6,
                  isStrokeCapRound: true,
                  dotData: FlDotData(
                    show: true,
                    checkToShowDot: (spot, barData) {
                      return spot.x == barData.spots.last.x;
                    },
                    getDotPainter: (spot, percent, barData, index) =>
                        FlDotCirclePainter(
                          radius: 3.5,
                          color: Colors.white,
                          strokeWidth: 2.0,
                          strokeColor: const Color(0xFF007AFF),
                        ),
                  ),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        const Color(0xFF00D4FF).withValues(alpha: 0.28),
                        const Color(0xFF007AFF).withValues(alpha: 0.02),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
