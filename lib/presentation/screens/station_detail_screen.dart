import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/entities/xema_entities.dart';
import '../providers/favorites_providers.dart';
import '../providers/xema_providers.dart';
import '../widgets/cupertino_glass.dart';

/// Screen displaying comprehensive real-time and historical meteorological data
/// from an official Meteocat XEMA weather station, adhering to Apple Liquid Crystal UI.
class StationDetailScreen extends ConsumerStatefulWidget {
  final XemaStation station;
  final double? distanceKm;
  final XemaStationDetails? initialDetails;

  const StationDetailScreen({
    super.key,
    required this.station,
    this.distanceKm,
    this.initialDetails,
  });

  @override
  ConsumerState<StationDetailScreen> createState() => _StationDetailScreenState();
}

class _StationDetailScreenState extends ConsumerState<StationDetailScreen> {
  int _selectedChartTab = 0; // 0: Precipitació, 1: Temp & Humitat, 2: Vent
  late Future<XemaStationDetails> _detailsFuture;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  void _loadDetails({bool forceRefresh = false}) {
    if (widget.initialDetails != null && !forceRefresh) {
      _detailsFuture = Future.value(widget.initialDetails);
    } else {
      _detailsFuture = ref
          .read(xemaRemoteDataSourceProvider)
          .fetchStationDetails(widget.station.code, forceRefresh: forceRefresh);
    }
  }

  @override
  Widget build(BuildContext context) {
    final distText = widget.distanceKm != null
        ? (widget.distanceKm! < 0.1
            ? 'Ubicació de la pròpia estació'
            : 'A ${widget.distanceKm!.toStringAsFixed(1)} km del punt')
        : null;

    final morphProgress = MorphProgress.of(context);
    final mq = MediaQuery.paddingOf(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF142032),
              Color(0xFF0C131D),
              Color(0xFF080D14),
            ],
          ),
        ),
        child: FutureBuilder<XemaStationDetails>(
            future: _detailsFuture,
            builder: (context, snapshot) {
              final details = snapshot.data ?? widget.initialDetails;
              final isLoading =
                  snapshot.connectionState == ConnectionState.waiting &&
                  details == null;
              final totalMm = details?.summary.totalPrecipitationMm ?? 0.0;
              final hasRain = totalMm > 0.05;

              return CustomScrollView(
                physics: const BouncingScrollPhysics(),
                slivers: [
                  // A. Liquid Glass Top Navigation Header (Morph-aligned with bottom modal)
                  SliverToBoxAdapter(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onVerticalDragUpdate: (dragDetails) {
                        if (dragDetails.primaryDelta != null &&
                            dragDetails.primaryDelta! > 8) {
                          Navigator.of(context).maybePop();
                        }
                      },
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          6 + morphProgress * mq.top,
                          16,
                          10,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Pull-down indicator pill
                            Center(
                              child: Container(
                                width: 38,
                                height: 4.5,
                                margin:
                                    const EdgeInsets.only(top: 4, bottom: 10),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.28),
                                  borderRadius: BorderRadius.circular(2.5),
                                ),
                              ),
                            ),

                            // Row 1: Gem + Titles + [Refresh, Close]
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                // Liquid Gem
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(11),
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: hasRain
                                          ? const [
                                              Color(0x50007AFF),
                                              Color(0x200051B3),
                                            ]
                                          : const [
                                              Color(0x35007AFF),
                                              Color(0x120051B3),
                                            ],
                                    ),
                                    border: Border.all(
                                      color: const Color(0x8060A5FA),
                                      width: 0.8,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF007AFF)
                                            .withValues(alpha: 0.25),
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
                                      size: 16,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),

                                // Title and Subtitle
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        widget.station.name,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -0.2,
                                          color: Colors.white,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 1),
                                      Text(
                                        'Estació: ${widget.station.name}${distText != null ? ' (a $distText)' : ''}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: Colors.white54,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),

                                // Actions: Favorite, Refresh & Close
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Builder(
                                      builder: (context) {
                                        final favoritesAsync = ref.watch(favoritesStreamProvider);
                                        final favoritesController = ref.read(favoritesControllerProvider);
                                        final isFavorite = favoritesAsync.value?.any(
                                              (f) =>
                                                  (f.latitude - widget.station.lat).abs() < 0.005 &&
                                                  (f.longitude - widget.station.lon).abs() < 0.005,
                                            ) ==
                                            true;

                                        return CupertinoCrystalPill(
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
                                            final added = await favoritesController.toggleFavorite(
                                              name: widget.station.name,
                                              displayName: widget.station.name,
                                              latitude: widget.station.lat,
                                              longitude: widget.station.lon,
                                            );
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(
                                                  backgroundColor: const Color(0xF218202A),
                                                  content: Text(
                                                    added
                                                        ? 'Afegit "${widget.station.name}" als preferits'
                                                        : 'Eliminat "${widget.station.name}" dels preferits',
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
                                        );
                                      },
                                    ),
                                    const SizedBox(width: 6),
                                    CupertinoCrystalPill(
                                      padding: const EdgeInsets.all(6),
                                      borderRadius: 10,
                                      backgroundColor:
                                          Colors.white.withValues(alpha: 0.08),
                                      borderColor:
                                          Colors.white.withValues(alpha: 0.16),
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        setState(() {
                                          _loadDetails(forceRefresh: true);
                                        });
                                      },
                                      child: const Icon(
                                        CupertinoIcons.arrow_clockwise,
                                        size: 15,
                                        color: Colors.white70,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    CupertinoCrystalPill(
                                      padding: const EdgeInsets.all(6),
                                      borderRadius: 10,
                                      backgroundColor:
                                          Colors.white.withValues(alpha: 0.08),
                                      borderColor:
                                          Colors.white.withValues(alpha: 0.16),
                                      onTap: () =>
                                          Navigator.of(context).pop(),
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

                            const SizedBox(height: 12),

                            // Row 2: Summary reading row (mirroring modal)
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

                                // Weather Intensity Badge
                                CupertinoCrystalPill(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3.5,
                                  ),
                                  backgroundColor: hasRain
                                      ? const Color(0xFF007AFF)
                                          .withValues(alpha: 0.22)
                                      : Colors.white.withValues(alpha: 0.08),
                                  borderColor: hasRain
                                      ? const Color(0xFF007AFF)
                                          .withValues(alpha: 0.6)
                                      : Colors.white.withValues(alpha: 0.14),
                                  glowColor: hasRain
                                      ? const Color(0xFF007AFF)
                                      : null,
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
                                        hasRain
                                            ? _formatIntensity(totalMm)
                                            : 'Sense pluja',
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

                                // Real XEMA Badge
                                CupertinoCrystalPill(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  borderRadius: 7,
                                  backgroundColor: const Color(0xFF007AFF)
                                      .withValues(alpha: 0.18),
                                  borderColor: const Color(0xFF007AFF)
                                      .withValues(alpha: 0.45),
                                  child: const Text(
                                    'Dades reals XEMA',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF90CAF9),
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 8),

                            // Compact precipitation evolution chart (mirrors
                            // the bottom modal so the morph reads as the modal
                            // itself growing into the details page).
                            SizedBox(
                              height: 92,
                              child: _buildCompactPrecipChart(details),
                            ),

                            // Specular hairline separator
                            Container(
                              height: 0.8,
                              margin: const EdgeInsets.only(top: 10),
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
                    ),
                  ),

                  // Metadata Badges Row (Altitude, Status, Comarca, Date)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
                      child: _buildStationMetadataRow(details, distText),
                    ),
                  ),

                    if (isLoading)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Color(0xFF007AFF),
                              ),
                              SizedBox(height: 14),
                              Text(
                                'Carregant observacions completes de l\'estació...',
                                style: TextStyle(color: Colors.white70, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (snapshot.hasError && details == null)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  CupertinoIcons.exclamationmark_triangle_fill,
                                  color: Color(0xFFFF6B6B),
                                  size: 40,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  snapshot.error.toString().replaceAll('Exception: ', ''),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                                ),
                                const SizedBox(height: 16),
                                CupertinoButton.filled(
                                  onPressed: () => setState(() => _loadDetails(forceRefresh: true)),
                                  child: const Text('Reintentar'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else if (details != null) ...[
                      // C. Resum Diari Metric Cards
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Resum Diari',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 10),
                              _buildDailySummaryGrid(details.summary),
                            ],
                          ),
                        ),
                      ),

                      // D. Interactive FlChart Graphs
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    'Evolució del Dia',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (details.lastUpdateUtc != null)
                                    Text(
                                      'Actualitzat: ${details.lastUpdateUtc}',
                                      style: const TextStyle(fontSize: 11, color: Colors.white38),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              _buildChartSegmentedControl(),
                              const SizedBox(height: 14),
                              RepaintBoundary(
                                child: CupertinoGlassContainer(
                                  borderRadius: 20,
                                  padding: const EdgeInsets.all(16),
                                  backgroundColor: const Color(0x35192636),
                                  child: SizedBox(
                                    height: 220,
                                    child: _buildSelectedChart(details),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // E. Half-hourly observation table ("Dades de període")
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    'Dades de Període (Semihoràries)',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '${details.periods.length} registres',
                                    style: const TextStyle(fontSize: 12, color: Colors.white54),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              RepaintBoundary(
                                child: _buildPeriodObservationsTable(details.periods),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // F. Official attribution and meteo.cat link
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
                          child: _buildFooterAttribution(widget.station.code),
                        ),
                      ),
                    ],

                  // Bottom safe-area inset (applied only when near full screen)
                  SliverToBoxAdapter(
                    child: SizedBox(height: morphProgress * mq.bottom),
                  ),
                  ],
                );
              },
            ),
          ),
      );
  }

  Widget _buildStationMetadataRow(XemaStationDetails? details, String? distText) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _buildCrystalBadge(
          icon: CupertinoIcons.alt,
          label: '${widget.station.altitude.toInt()} m',
        ),
        _buildCrystalBadge(
          icon: CupertinoIcons.check_mark_circled_solid,
          label: widget.station.status,
          color: const Color(0xFF34C759),
        ),
        if (distText != null)
          _buildCrystalBadge(
            icon: CupertinoIcons.location_fill,
            label: distText,
            color: const Color(0xFF007AFF),
          ),
        if (widget.station.comarca.isNotEmpty)
          _buildCrystalBadge(
            icon: CupertinoIcons.map_pin_ellipse,
            label: widget.station.comarca,
          ),
        _buildCrystalBadge(
          icon: CupertinoIcons.calendar,
          label: DateFormat('dd/MM/yyyy').format(details?.date ?? DateTime.now()),
        ),
      ],
    );
  }

  String _formatIntensity(double mm) {
    if (mm < 0.1) return 'Sense pluja';
    if (mm < 2.0) return 'Pluja feble';
    if (mm < 15.0) return 'Pluja moderada';
    return 'Pluja forta';
  }

  Widget _buildCrystalBadge({
    required IconData icon,
    required String label,
    Color? color,
  }) {
    final activeColor = color ?? Colors.white70;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: activeColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: activeColor.withValues(alpha: 0.28),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: activeColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: activeColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDailySummaryGrid(XemaDailySummary summary) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildMetricTile(
                title: 'Precipitació',
                value: '${summary.totalPrecipitationMm.toStringAsFixed(1)} mm',
                subtitle: summary.totalPrecipitationMm > 0 ? 'Pluja acumulada' : 'Sense pluja avui',
                icon: CupertinoIcons.drop_fill,
                accentColor: const Color(0xFF00D4FF),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMetricTile(
                title: 'Temperatura',
                value: summary.maxTemp != null && summary.minTemp != null
                    ? '${summary.minTemp!.toStringAsFixed(1)}° / ${summary.maxTemp!.toStringAsFixed(1)}°'
                    : (summary.avgTemp != null ? '${summary.avgTemp!.toStringAsFixed(1)}°C' : 'N/D'),
                subtitle: summary.avgTemp != null ? 'Mitjana: ${summary.avgTemp!.toStringAsFixed(1)}°C' : '',
                icon: CupertinoIcons.thermometer,
                accentColor: const Color(0xFFFF9500),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildMetricTile(
                title: 'Humitat Relativa',
                value: summary.avgHumidity != null ? '${summary.avgHumidity!.toInt()}%' : 'N/D',
                subtitle: 'Mitjana diària',
                icon: CupertinoIcons.gauge,
                accentColor: const Color(0xFF5AC8FA),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMetricTile(
                title: 'Ratxa de Vent',
                value: summary.maxWindGust != null ? '${summary.maxWindGust!.toStringAsFixed(1)} km/h' : 'N/D',
                subtitle: summary.maxWindGustTime != null ? 'A les ${summary.maxWindGustTime}' : 'Màxima registrada',
                icon: CupertinoIcons.wind,
                accentColor: const Color(0xFFAF52DE),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildMetricTile(
                title: 'Radiació Solar',
                value: summary.solarRadiation != null ? '${summary.solarRadiation!.toStringAsFixed(1)} MJ/m²' : 'N/D',
                subtitle: 'Irradiació global',
                icon: CupertinoIcons.sun_max_fill,
                accentColor: const Color(0xFFFFCC00),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMetricTile(
                title: 'Pressió Atmosfèrica',
                value: summary.avgPressure != null ? '${summary.avgPressure!.toStringAsFixed(1)} hPa' : 'N/D',
                subtitle: 'Mitjana a nivell estació',
                icon: CupertinoIcons.speedometer,
                accentColor: const Color(0xFF30D158),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMetricTile({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
  }) {
    return CupertinoGlassContainer(
      borderRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      backgroundColor: const Color(0x35192636),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: accentColor),
              const SizedBox(width: 6),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: Colors.white38,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildChartSegmentedControl() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: 0.8),
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          _buildSegmentItem('Precipitació', 0, CupertinoIcons.drop_fill),
          _buildSegmentItem('Temp. / Humitat', 1, CupertinoIcons.thermometer),
          _buildSegmentItem('Vent & Ratxa', 2, CupertinoIcons.wind),
        ],
      ),
    );
  }

  Widget _buildSegmentItem(String title, int index, IconData icon) {
    final isSelected = _selectedChartTab == index;
    return Expanded(
      child: BouncyPressable(
        scaleDown: 0.95,
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _selectedChartTab = index);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            color: isSelected ? const Color(0xFF007AFF) : Colors.transparent,
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: const Color(0xFF007AFF).withValues(alpha: 0.4),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 13, color: isSelected ? Colors.white : Colors.white60),
              const SizedBox(width: 5),
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  color: isSelected ? Colors.white : Colors.white60,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedChart(XemaStationDetails details) {
    switch (_selectedChartTab) {
      case 0:
        return _buildPrecipitationChart(details.precipitationSeries);
      case 1:
        return _buildTemperatureHumidityChart(
          details.temperatureSeries,
          details.humiditySeries,
        );
      case 2:
        return _buildWindChart(details.windSpeedSeries);
      default:
        return const SizedBox.shrink();
    }
  }

  /// Compact cumulative precipitation line chart shown at the top of the
  /// details header. It mirrors the bottom modal's compact chart so the
  /// expanding morph reads as the modal itself growing into the details page.
  Widget _buildCompactPrecipChart(XemaStationDetails? details) {
    final series = details?.precipitationSeries ?? const <double>[];
    if (series.isEmpty) return const SizedBox.shrink();

    final spots = <FlSpot>[];
    var cumulative = 0.0;
    for (var i = 0; i < series.length; i++) {
      cumulative += series[i];
      spots.add(FlSpot(i.toDouble(), cumulative));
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
        lineTouchData: const LineTouchData(enabled: false),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxY / 3,
          getDrawingHorizontalLine: (_) =>
              const FlLine(color: Colors.white10, strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              interval: maxY / 2,
              getTitlesWidget: (val, _) => Text(
                val.toStringAsFixed(1),
                style: const TextStyle(color: Colors.white38, fontSize: 8.5),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 18,
              interval: bottomInterval,
              getTitlesWidget: (val, _) {
                final idx = val.toInt();
                if (idx < 0 || idx >= series.length) {
                  return const SizedBox.shrink();
                }
                final hour = (idx * 0.5).floor();
                final min = ((idx % 2) * 30).toInt();
                return Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}',
                    style:
                        const TextStyle(color: Colors.white38, fontSize: 8.5),
                  ),
                );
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
              checkToShowDot: (spot, barData) =>
                  spot.x == barData.spots.last.x,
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

  Widget _buildPrecipitationChart(List<double> precip) {
    if (precip.isEmpty) {
      return const Center(child: Text('Sense dades de pluja', style: TextStyle(color: Colors.white54)));
    }

    final barGroups = <BarChartGroupData>[];
    var maxVal = 0.5;
    for (var i = 0; i < precip.length; i++) {
      final val = precip[i];
      if (val > maxVal) maxVal = val;
      barGroups.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: val,
              color: val > 0 ? const Color(0xFF00D4FF) : const Color(0xFF2C3E50),
              width: 5,
              borderRadius: BorderRadius.circular(2.5),
            ),
          ],
        ),
      );
    }

    return BarChart(
      BarChartData(
        maxY: (maxVal * 1.3).clamp(1.0, 200.0),
        barTouchData: BarTouchData(
          enabled: true,
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => const Color(0xF0182438),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            tooltipMargin: 8,
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final hour = (group.x * 0.5).floor();
              final min = ((group.x % 2) * 30).toInt();
              final timeStr = '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
              return BarTooltipItem(
                '${rod.toY.toStringAsFixed(1)} mm\n$timeStr',
                const TextStyle(
                  color: Color(0xFF00D4FF),
                  fontWeight: FontWeight.w700,
                  fontSize: 10.5,
                ),
              );
            },
          ),
        ),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (val) =>
              const FlLine(color: Colors.white10, strokeWidth: 0.8),
        ),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              getTitlesWidget: (val, meta) => Text(
                '${val.toStringAsFixed(1)}m',
                style: const TextStyle(fontSize: 9.5, color: Colors.white38),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 12, // Every 6 hours (12 semi-hourly intervals)
              getTitlesWidget: (val, meta) {
                final hour = (val.toInt() * 0.5).floor();
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${hour.toString().padLeft(2, '0')}h',
                    style: const TextStyle(fontSize: 9.5, color: Colors.white38),
                  ),
                );
              },
            ),
          ),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(show: false),
        barGroups: barGroups,
      ),
    );
  }

  Widget _buildTemperatureHumidityChart(List<double> temps, List<double> hums) {
    if (temps.isEmpty && hums.isEmpty) {
      return const Center(child: Text('Sense dades de temperatura', style: TextStyle(color: Colors.white54)));
    }

    // Determine actual temperature range dynamically
    var minT = temps.isNotEmpty ? temps.reduce(math.min) : 0.0;
    var maxT = temps.isNotEmpty ? temps.reduce(math.max) : 30.0;
    if (minT == maxT) {
      minT -= 2.0;
      maxT += 2.0;
    }
    final tPadding = math.max(1.5, (maxT - minT) * 0.15);
    final tempMinY = (minT - tPadding).floorToDouble();
    final tempMaxY = (maxT + tPadding).ceilToDouble();
    final tempSpan = (tempMaxY - tempMinY).clamp(1.0, 100.0);

    final tempSpots = <FlSpot>[];
    for (var i = 0; i < temps.length; i++) {
      tempSpots.add(FlSpot(i.toDouble(), temps[i]));
    }

    // Map humidity (0% - 100%) proportionally into the temperature vertical coordinate space
    final humSpots = <FlSpot>[];
    for (var i = 0; i < hums.length; i++) {
      final normalizedHum = tempMinY + (hums[i].clamp(0.0, 100.0) / 100.0) * tempSpan;
      humSpots.add(FlSpot(i.toDouble(), normalizedHum));
    }

    return LineChart(
      LineChartData(
        minY: tempMinY,
        maxY: tempMaxY,
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => const Color(0xF0182438),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            tooltipMargin: 8,
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final isTemp = spot.barIndex == 0;
                final hour = (spot.x * 0.5).floor();
                final min = ((spot.x % 2) * 30).toInt();
                final timeStr = '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
                if (isTemp) {
                  return LineTooltipItem(
                    '${spot.y.toStringAsFixed(1)}°C\n$timeStr',
                    const TextStyle(
                      color: Color(0xFFFF9500),
                      fontWeight: FontWeight.w700,
                      fontSize: 10.5,
                    ),
                  );
                } else {
                  // Invert back normalized humidity to percentage
                  final origHum = ((spot.y - tempMinY) / tempSpan * 100.0).clamp(0.0, 100.0);
                  return LineTooltipItem(
                    '${origHum.round()}%\n$timeStr',
                    const TextStyle(
                      color: Color(0xFF5AC8FA),
                      fontWeight: FontWeight.w700,
                      fontSize: 10.5,
                    ),
                  );
                }
              }).toList();
            },
          ),
        ),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (val) =>
              const FlLine(color: Colors.white10, strokeWidth: 0.8),
        ),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              interval: math.max(1.0, ((tempMaxY - tempMinY) / 4).roundToDouble()),
              getTitlesWidget: (val, meta) => Text(
                '${val.toInt()}°',
                style: const TextStyle(fontSize: 10, color: Color(0xFFFF9500)),
              ),
            ),
          ),
          rightTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              interval: math.max(1.0, ((tempMaxY - tempMinY) / 4).roundToDouble()),
              getTitlesWidget: (val, meta) {
                final humPercent = ((val - tempMinY) / tempSpan * 100.0).clamp(0.0, 100.0).round();
                return Text(
                  '$humPercent%',
                  style: const TextStyle(fontSize: 10, color: Color(0xFF5AC8FA)),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 12, // Every 6 hours
              getTitlesWidget: (val, meta) {
                final hour = (val.toInt() * 0.5).floor();
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${hour.toString().padLeft(2, '0')}h',
                    style: const TextStyle(fontSize: 9.5, color: Colors.white38),
                  ),
                );
              },
            ),
          ),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: tempSpots,
            isCurved: true,
            curveSmoothness: 0.25,
            color: const Color(0xFFFF9500),
            barWidth: 2.5,
            dotData: const FlDotData(show: false),
          ),
          LineChartBarData(
            spots: humSpots,
            isCurved: true,
            curveSmoothness: 0.25,
            color: const Color(0xFF5AC8FA),
            barWidth: 1.8,
            dashArray: [4, 4],
            dotData: const FlDotData(show: false),
          ),
        ],
      ),
    );
  }

  Widget _buildWindChart(List<double> winds) {
    if (winds.isEmpty) {
      return const Center(child: Text('Sense dades de vent', style: TextStyle(color: Colors.white54)));
    }

    final spots = <FlSpot>[];
    for (var i = 0; i < winds.length; i++) {
      spots.add(FlSpot(i.toDouble(), winds[i]));
    }

    return LineChart(
      LineChartData(
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => const Color(0xF0182438),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            tooltipMargin: 8,
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final hour = (spot.x * 0.5).floor();
                final min = ((spot.x % 2) * 30).toInt();
                final timeStr = '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
                return LineTooltipItem(
                  '${spot.y.toStringAsFixed(1)} km/h\n$timeStr',
                  const TextStyle(
                    color: Color(0xFFAF52DE),
                    fontWeight: FontWeight.w700,
                    fontSize: 10.5,
                  ),
                );
              }).toList();
            },
          ),
        ),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (val) =>
              const FlLine(color: Colors.white10, strokeWidth: 0.8),
        ),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              getTitlesWidget: (val, meta) => Text(
                '${val.toInt()}k',
                style: const TextStyle(fontSize: 10, color: Color(0xFFAF52DE)),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 12, // Every 6 hours
              getTitlesWidget: (val, meta) {
                final hour = (val.toInt() * 0.5).floor();
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${hour.toString().padLeft(2, '0')}h',
                    style: const TextStyle(fontSize: 9.5, color: Colors.white38),
                  ),
                );
              },
            ),
          ),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.25,
            color: const Color(0xFFAF52DE),
            barWidth: 2.2,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: const Color(0xFFAF52DE).withValues(alpha: 0.15),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodObservationsTable(List<XemaObservationPeriod> periods) {
    if (periods.isEmpty) {
      return const CupertinoGlassContainer(
        borderRadius: 16,
        padding: EdgeInsets.all(20),
        child: Center(
          child: Text('Sense registres de període', style: TextStyle(color: Colors.white54)),
        ),
      );
    }

    return CupertinoGlassContainer(
      borderRadius: 18,
      padding: const EdgeInsets.all(8),
      backgroundColor: const Color(0x35192636),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: DataTable(
          headingTextStyle: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Color(0xFF60A5FA),
          ),
          dataTextStyle: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: Colors.white,
          ),
          columnSpacing: 18,
          horizontalMargin: 8,
          columns: const [
            DataColumn(label: Text('Període')),
            DataColumn(label: Text('Temp (°C)')),
            DataColumn(label: Text('Humitat (%)')),
            DataColumn(label: Text('Pluja (mm)')),
            DataColumn(label: Text('Vent (km/h)')),
            DataColumn(label: Text('Ratxa (km/h)')),
            DataColumn(label: Text('Radiació')),
          ],
          rows: periods.reversed.map((p) {
            final hasRain = p.precipitationMm > 0.0;
            return DataRow(
              cells: [
                DataCell(Text(p.period, style: const TextStyle(fontWeight: FontWeight.w600))),
                DataCell(Text(p.tempAvg != null ? '${p.tempAvg!.toStringAsFixed(1)}°' : '-')),
                DataCell(Text(p.humidity != null ? '${p.humidity!.toInt()}%' : '-')),
                DataCell(
                  Text(
                    '${p.precipitationMm.toStringAsFixed(1)} mm',
                    style: TextStyle(
                      color: hasRain ? const Color(0xFF00D4FF) : Colors.white70,
                      fontWeight: hasRain ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                DataCell(Text(p.windSpeed != null ? p.windSpeed!.toStringAsFixed(1) : '-')),
                DataCell(Text(p.windGust != null ? p.windGust!.toStringAsFixed(1) : '-')),
                DataCell(Text(p.solarRadiation != null ? p.solarRadiation!.toInt().toString() : '-')),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildFooterAttribution(String stationCode) {
    final meteocatUrl = 'https://meteo.cat/observacions/xema/dades?codi=$stationCode';

    return Column(
      children: [
        CupertinoCrystalPill(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          borderRadius: 14,
          backgroundColor: Colors.white.withValues(alpha: 0.08),
          borderColor: Colors.white.withValues(alpha: 0.18),
          onTap: () async {
            final uri = Uri.parse(meteocatUrl);
            if (await canLaunchUrl(uri)) {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            }
          },
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(CupertinoIcons.arrow_up_right_square, size: 15, color: Color(0xFF60A5FA)),
              SizedBox(width: 8),
              Text(
                'Obrir fitxa completa a meteo.cat',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF60A5FA),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Dades oficials mesurades pel Servei Meteorològic de Catalunya (Meteocat) a través de la Xarxa d\'Estacions Meteorològiques Automàtiques (XEMA).',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10.5, color: Colors.white38, height: 1.3),
        ),
      ],
    );
  }
}
