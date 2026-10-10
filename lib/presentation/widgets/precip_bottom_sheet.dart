import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../providers/favorites_providers.dart';
import '../providers/precipitation_providers.dart';
import '../providers/search_providers.dart';
import '../screens/station_detail_screen.dart';
import 'cupertino_glass.dart';

/// An Apple Liquid Crystal weather card designed to sit as a seamless top
/// extension of the bottom timeline player dock.
class PrecipExtension extends ConsumerStatefulWidget {
  const PrecipExtension({super.key});

  @override
  ConsumerState<PrecipExtension> createState() => _PrecipExtensionState();
}

class _PrecipExtensionState extends ConsumerState<PrecipExtension> {
  bool _isExpanded = true;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(pointPrecipitationProvider);

    if (!state.isLoading &&
        state.result == null &&
        state.errorMessage == null) {
      return const SizedBox.shrink();
    }

    final notifier = ref.read(pointPrecipitationProvider.notifier);
    final favoritesAsync = ref.watch(favoritesStreamProvider);
    final favoritesController = ref.read(favoritesControllerProvider);

    final point = state.tappedPoint;
    final isFavorite =
        point != null &&
        favoritesAsync.value?.any(
              (f) =>
                  (f.latitude - point.latitude).abs() < 0.005 &&
                  (f.longitude - point.longitude).abs() < 0.005,
            ) ==
            true;

    final locationName =
        (state.locationName != null && state.locationName!.isNotEmpty)
            ? state.locationName!
            : 'Punt al mapa';

    final totalMm = state.result != null
        ? (state.result!.totalMm as num).toDouble()
        : 0.0;
    final hasRain = totalMm > 0.05;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragUpdate: (details) {
        if (state.nearestStation != null &&
            details.primaryDelta != null &&
            details.primaryDelta! < -5) {
          _openStationDetails(context, state);
        }
      },
      onVerticalDragEnd: (details) {
        if (state.nearestStation != null &&
            details.primaryVelocity != null &&
            details.primaryVelocity! < -120) {
          _openStationDetails(context, state);
        }
      },
      child: Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top pull handle affordance pill
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 7),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // 1. Header Row: Gem + Titles + [Favorite, Chevron, Close]
            Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Liquid Crystal Location/Rain Gem
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: hasRain
                        ? const [Color(0x50007AFF), Color(0x200051B3)]
                        : const [Color(0x35007AFF), Color(0x120051B3)],
                  ),
                  border: Border.all(
                    color: const Color(0x8060A5FA),
                    width: 0.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF007AFF).withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Center(
                  child: Icon(
                    hasRain
                        ? CupertinoIcons.drop_fill
                        : CupertinoIcons.location_fill,
                    color: const Color(0xFF60A5FA),
                    size: 15,
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Title and Subtitle / Summary
              Expanded(
                child: _isExpanded
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            locationName,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: Colors.white,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1),
                          Text(
                            state.nearestStation != null
                                ? 'Estació: ${state.nearestStation!.name}${state.stationDistanceKm != null && state.stationDistanceKm! > 0.1 ? ' (a ${state.stationDistanceKm!.toStringAsFixed(1)} km)' : ''}'
                                : (point != null
                                    ? '${point.latitude.toStringAsFixed(3)}° N, ${point.longitude.toStringAsFixed(3)}° E'
                                    : 'Radar Meteocat'),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: Colors.white54,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Flexible(
                            child: Text(
                              locationName,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (state.result != null) ...[
                            const SizedBox(width: 8),
                            Text(
                              '${totalMm.toStringAsFixed(1)} mm',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF00D4FF),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              hasRain ? _formatIntensity(totalMm) : 'Sense pluja',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: hasRain
                                    ? const Color(0xFF90CAF9)
                                    : Colors.white54,
                              ),
                            ),
                          ],
                        ],
                      ),
              ),

              // Action buttons: Favorite, Chevron (collapse/expand), Close
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (point != null)
                    CupertinoCrystalPill(
                      padding: const EdgeInsets.all(6),
                      borderRadius: 10,
                      backgroundColor: isFavorite
                          ? const Color(0xFFF5A623).withValues(alpha: 0.22)
                          : Colors.white.withValues(alpha: 0.08),
                      borderColor: isFavorite
                          ? const Color(0xFFF5A623).withValues(alpha: 0.5)
                          : Colors.white.withValues(alpha: 0.16),
                      glowColor: isFavorite ? const Color(0xFFF5A623) : null,
                      onTap: () async {
                        HapticFeedback.lightImpact();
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
                          final resolved = await searchUseCase.reverseGeocode(
                            point.latitude,
                            point.longitude,
                          );
                          name = resolved.name;
                          displayName = resolved.displayName;
                        }
                        final added = await favoritesController.toggleFavorite(
                          name: name,
                          displayName: displayName,
                          latitude: point.latitude,
                          longitude: point.longitude,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              backgroundColor: const Color(0xF218202A),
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
                                borderRadius: BorderRadius.circular(14),
                                side: const BorderSide(
                                  color: Colors.white24,
                                  width: 0.8,
                                ),
                              ),
                            ),
                          );
                        }
                      },
                      child: Icon(
                        isFavorite
                            ? CupertinoIcons.star_fill
                            : CupertinoIcons.star,
                        size: 15,
                        color: isFavorite
                            ? const Color(0xFFF5A623)
                            : Colors.white70,
                      ),
                    ),
                  const SizedBox(width: 6),

                  // Collapse / Expand toggle button
                  if (state.result != null) ...[
                    CupertinoCrystalPill(
                      padding: const EdgeInsets.all(6),
                      borderRadius: 10,
                      backgroundColor: Colors.white.withValues(alpha: 0.08),
                      borderColor: Colors.white.withValues(alpha: 0.16),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        setState(() {
                          _isExpanded = !_isExpanded;
                        });
                      },
                      child: Icon(
                        _isExpanded
                            ? CupertinoIcons.chevron_up
                            : CupertinoIcons.chevron_down,
                        size: 15,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],

                  // Close button
                  CupertinoCrystalPill(
                    padding: const EdgeInsets.all(6),
                    borderRadius: 10,
                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                    borderColor: Colors.white.withValues(alpha: 0.16),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      notifier.clear();
                      ref.read(searchProvider.notifier).clearSearch();
                    },
                    child: const Icon(
                      CupertinoIcons.xmark,
                      size: 15,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ],
          ),

          // 2. Expandable Body (Loading, Error, or Forecast Details)
          if (_isExpanded) ...[
            if (state.isLoading) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF60A5FA),
                      ),
                    ),
                    SizedBox(width: 10),
                    Text(
                      'Consultant dades del radar...',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (state.errorMessage != null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    const Icon(
                      CupertinoIcons.exclamationmark_triangle,
                      size: 15,
                      color: Color(0xFFFF6B6B),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.errorMessage!,
                        style: const TextStyle(
                          color: Color(0xFFFF6B6B),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (state.result != null) ...[
              const SizedBox(height: 10),
              _buildResultDetails(state.result!, state),
            ],
          ],

          // 3. Elegant Specular Hairline Divider connecting with the player
          Container(
            height: 0.8,
            margin: const EdgeInsets.only(top: 10, bottom: 8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.white.withValues(alpha: 0.02),
                  Colors.white.withValues(alpha: 0.22),
                  Colors.white.withValues(alpha: 0.02),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

  void _openStationDetails(BuildContext context, PointPrecipitationState state) {
    if (state.nearestStation == null) return;
    HapticFeedback.lightImpact();

    Rect? sourceRect;
    try {
      final renderBox = context.findRenderObject() as RenderBox?;
      if (renderBox != null && renderBox.hasSize) {
        final origin = renderBox.localToGlobal(Offset.zero);
        sourceRect = origin & renderBox.size;
      }
    } catch (_) {}

    Navigator.of(context).push(
      LiquidMorphPageRoute(
        sourceRect: sourceRect,
        builder: (_) => StationDetailScreen(
          station: state.nearestStation!,
          distanceKm: state.stationDistanceKm,
          initialDetails: state.stationDetails,
        ),
      ),
    );
  }

  Widget _buildResultDetails(dynamic res, PointPrecipitationState state) {
    final totalMm = (res.totalMm as num).toDouble();
    final hasRain = totalMm > 0.05;

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollUpdateNotification &&
            notification.metrics.pixels > notification.metrics.maxScrollExtent + 25) {
          _openStationDetails(context, state);
        }
        return false;
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Summary reading row
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    totalMm.toStringAsFixed(1),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: Color(0xFF00D4FF),
                    ),
                  ),
                  const SizedBox(width: 3),
                  const Text(
                    'mm',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 10),

              // Live Weather Intensity Badge
              CupertinoCrystalPill(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                backgroundColor: hasRain
                    ? const Color(0xFF007AFF).withValues(alpha: 0.22)
                    : Colors.white.withValues(alpha: 0.08),
                borderColor: hasRain
                    ? const Color(0xFF007AFF).withValues(alpha: 0.6)
                    : Colors.white.withValues(alpha: 0.14),
                glowColor: hasRain ? const Color(0xFF007AFF) : null,
                borderRadius: 8,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      hasRain
                          ? CupertinoIcons.drop_fill
                          : CupertinoIcons.cloud_sun_fill,
                      size: 12,
                      color: hasRain
                          ? const Color(0xFF60A5FA)
                          : Colors.white60,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      hasRain ? _formatIntensity(totalMm) : 'Sense pluja',
                      style: TextStyle(
                        color: hasRain
                            ? const Color(0xFF90CAF9)
                            : Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),

              const Spacer(),

              // Timeframe / Real data badge
              CupertinoCrystalPill(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                borderRadius: 7,
                backgroundColor: state.isRealStationData
                    ? const Color(0xFF007AFF).withValues(alpha: 0.18)
                    : Colors.white.withValues(alpha: 0.08),
                borderColor: state.isRealStationData
                    ? const Color(0xFF007AFF).withValues(alpha: 0.45)
                    : Colors.white.withValues(alpha: 0.16),
                child: Text(
                  state.isRealStationData
                      ? 'Dades reals XEMA'
                      : 'Última hora${res.incomplete == true ? ' · parcial' : ''}',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: state.isRealStationData ? const Color(0xFF90CAF9) : Colors.white60,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Compact precipitation evolution line chart
          SizedBox(height: 92, child: _PrecipLineChart(series: res.series)),
          const SizedBox(height: 5),

          Row(
            children: [
              Expanded(
                child: Text(
                  state.isRealStationData
                      ? 'Dades reals d\'estació automàtica XEMA (Meteocat).'
                      : 'Estimació radar Meteocat (imatge cada 6 min).',
                  style: const TextStyle(fontSize: 9.5, color: Colors.white38, height: 1.2),
                ),
              ),
              if (state.nearestStation != null)
                Text(
                  'Llisca o toca per a detalls',
                  style: TextStyle(
                    fontSize: 9.5,
                    color: const Color(0xFF60A5FA).withValues(alpha: 0.75),
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),

          // Bottom Action Card to open detailed station screen
          if (state.nearestStation != null) ...[
            const SizedBox(height: 8),
            BouncyPressable(
              scaleDown: 0.97,
              onTap: () => _openStationDetails(context, state),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7.5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  gradient: const LinearGradient(
                    colors: [Color(0x35007AFF), Color(0x180051B3)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  border: Border.all(
                    color: const Color(0x6060A5FA),
                    width: 0.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF007AFF).withValues(alpha: 0.15),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const Icon(
                      CupertinoIcons.chart_bar_alt_fill,
                      size: 13,
                      color: Color(0xFF60A5FA),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'Veure dades completes i històric de l\'estació',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(
                      CupertinoIcons.chevron_right,
                      size: 12,
                      color: Colors.white60,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatIntensity(double mm) {
    if (mm < 0.1) return 'Sense pluja';
    if (mm < 2.0) return 'Pluja feble';
    if (mm < 15.0) return 'Pluja moderada';
    return 'Pluja forta';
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
    final bottomInterval = (series.length <= 5)
        ? 1.0
        : (series.length / 4.0).clamp(2.0, 16.0);

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (series.length - 1).toDouble(),
        minY: 0,
        maxY: maxY,
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => const Color(0xF0182438),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final idx = spot.spotIndex;
                final time = idx < series.length ? (series[idx].time as DateTime) : null;
                final timeStr = time != null ? DateFormat('HH:mm').format(time) : '';
                return LineTooltipItem(
                  '${spot.y.toStringAsFixed(1)} mm\n$timeStr',
                  const TextStyle(
                    color: Color(0xFF00D4FF),
                    fontWeight: FontWeight.w700,
                    fontSize: 10,
                  ),
                );
              }).toList();
            },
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
                  style: const TextStyle(color: Colors.white38, fontSize: 8.5),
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
              colors: [
                Color(0xFF00D4FF),
                Color(0xFF007AFF),
              ],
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
  }
}

// Backward compatibility alias
typedef PrecipBottomSheet = PrecipExtension;
