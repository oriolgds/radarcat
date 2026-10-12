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
class StationDetailScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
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
        child: SafeArea(
          child: StationDetailView(
            station: station,
            distanceKm: distanceKm,
            initialDetails: initialDetails,
            showHeader: true,
            onClose: () => Navigator.of(context).maybePop(),
          ),
        ),
      ),
    );
  }
}

/// Embeddable Station Detail View supporting standalone full-screen presentation
/// or embedded morphing sheet rendering with external pinned headers.
class StationDetailView extends ConsumerStatefulWidget {
  final XemaStation station;
  final double? distanceKm;
  final XemaStationDetails? initialDetails;
  final ScrollController? scrollController;
  final bool showHeader;
  final VoidCallback? onClose;
  final VoidCallback? onRefresh;
  final ScrollPhysics? physics;

  const StationDetailView({
    super.key,
    required this.station,
    this.distanceKm,
    this.initialDetails,
    this.scrollController,
    this.showHeader = true,
    this.onClose,
    this.onRefresh,
    this.physics,
  });

  @override
  ConsumerState<StationDetailView> createState() => StationDetailViewState();
}

class StationDetailViewState extends ConsumerState<StationDetailView> {
  int _selectedChartTab = 0; // 0: Precipitació, 1: Temp & Humitat, 2: Vent
  late Future<XemaStationDetails> _detailsFuture;
  int? _lastTouchedSpotIndex;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  @override
  void didUpdateWidget(StationDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.station.code != oldWidget.station.code) {
      _loadDetails();
    }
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

  bool _shouldTriggerChartHaptic(FlTouchEvent event) {
    if (widget.physics is NeverScrollableScrollPhysics) return false;
    if (widget.scrollController?.hasClients == true &&
        widget.scrollController!.position.isScrollingNotifier.value) {
      return false;
    }
    if (event is FlTapUpEvent) return true;
    if (event is FlPanUpdateEvent) {
      final delta = event.details.delta;
      if (delta.dy.abs() > delta.dx.abs()) {
        return false;
      }
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final distText = widget.distanceKm != null
        ? (widget.distanceKm! < 0.1
            ? 'Ubicació de la pròpia estació'
            : 'A ${widget.distanceKm!.toStringAsFixed(1)} km del punt')
        : null;

    final scrollable = FutureBuilder<XemaStationDetails>(
      future: _detailsFuture,
      builder: (context, snapshot) {
        final details = snapshot.data ?? widget.initialDetails;
        final isLoading =
            snapshot.connectionState == ConnectionState.waiting &&
            details == null;
        final totalMm = details?.summary.totalPrecipitationMm ?? 0.0;
        final hasRain = totalMm > 0.05;

        return CustomScrollView(
          controller: widget.scrollController,
          physics: widget.physics ?? const BouncingScrollPhysics(),
          slivers: [
            if (widget.showHeader)
              // A. Liquid Glass Top Navigation Header (Morph-aligned with bottom modal)
              SliverToBoxAdapter(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onVerticalDragUpdate: (dragDetails) {
                    if (dragDetails.primaryDelta != null &&
                        dragDetails.primaryDelta! > 8) {
                      if (widget.onClose != null) {
                        widget.onClose!();
                      } else {
                        Navigator.of(context).maybePop();
                      }
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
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
                                      onTap: () {
                                        if (widget.onClose != null) {
                                          widget.onClose!();
                                        } else {
                                          Navigator.of(context).pop();
                                        }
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
                                child: Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: const Color(0x35192636),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.12),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: SizedBox(
                                    height: 224,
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
                  ],
                );
              },
            );

    if (widget.showHeader) {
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
          child: SafeArea(
            child: scrollable,
          ),
        ),
      );
    }

    return scrollable;
  }

  Widget _buildStationMetadataRow(XemaStationDetails? details, String? distText) {
    final dateStr = DateFormat('dd/MM/yyyy').format(details?.date ?? DateTime.now());
    final altitudeStr = '${widget.station.altitude.toInt()} m';
    final comarcaStr = widget.station.comarca.isNotEmpty
        ? widget.station.comarca
        : 'Catalunya';
    final isOperativa = widget.station.status.toLowerCase().contains('operativa') ||
        widget.station.status.toLowerCase().contains('activa');
    final statusColor = isOperativa ? const Color(0xFF34C759) : const Color(0xFFFF9500);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.11),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Comarca & Altitud
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  CupertinoIcons.map_pin_ellipse,
                  size: 13,
                  color: Color(0xFF60A5FA),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    comarcaStr,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      letterSpacing: -0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  child: Text(
                    '•',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.3),
                      fontSize: 11,
                    ),
                  ),
                ),
                const Icon(
                  Icons.landscape_rounded,
                  size: 13,
                  color: Colors.white70,
                ),
                const SizedBox(width: 4),
                Text(
                  altitudeStr,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          // Status with luminous glowing indicator dot
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: statusColor.withValues(alpha: 0.8),
                        blurRadius: 5,
                        spreadRadius: 0.5,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  widget.station.status,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
                if (dateStr.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      '•',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.3),
                        fontSize: 11,
                      ),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      dateStr,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.5),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0x35192636),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: accentColor),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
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
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: Colors.white38,
            ),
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
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: isSelected ? Colors.white : Colors.white60,
                  ),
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
              gradient: val > 0
                  ? const LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Color(0xFF007AFF), Color(0xFF00D4FF)],
                    )
                  : null,
              color: val > 0 ? null : const Color(0xFF2C3E50),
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
          touchCallback: (event, response) {
            if (response == null || response.spot == null) {
              _lastTouchedSpotIndex = null;
              return;
            }
            final spotIndex = response.spot!.touchedBarGroupIndex;
            if (spotIndex != _lastTouchedSpotIndex) {
              _lastTouchedSpotIndex = spotIndex;
              if (_shouldTriggerChartHaptic(event)) {
                HapticFeedback.selectionClick();
              }
            }
          },
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => const Color(0xE8142232),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            tooltipPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            tooltipMargin: 8,
            tooltipBorder: BorderSide(
              color: Colors.white.withValues(alpha: 0.22),
              width: 0.8,
            ),
            tooltipBorderRadius: BorderRadius.circular(12),
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final hour = (group.x * 0.5).floor();
              final min = ((group.x % 2) * 30).toInt();
              final timeStr = '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
              return BarTooltipItem(
                '$timeStr\n',
                TextStyle(
                  color: Colors.white.withValues(alpha: 0.65),
                  fontWeight: FontWeight.w500,
                  fontSize: 10,
                  letterSpacing: -0.1,
                ),
                children: [
                  TextSpan(
                    text: '${rod.toY.toStringAsFixed(1)} mm',
                    style: const TextStyle(
                      color: Color(0xFF00D4FF),
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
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
              interval: 12,
              reservedSize: 22,
              getTitlesWidget: (val, meta) {
                final intVal = val.round();
                if (intVal % 12 != 0 || intVal < 0 || intVal > 48) {
                  return const SizedBox.shrink();
                }
                final hour = (intVal * 0.5).floor();
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${hour.toString().padLeft(2, '0')}h',
                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w500, color: Colors.white38),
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
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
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
          touchCallback: (event, response) {
            if (response == null || response.lineBarSpots == null || response.lineBarSpots!.isEmpty) {
              _lastTouchedSpotIndex = null;
              return;
            }
            final spotIndex = response.lineBarSpots!.first.spotIndex;
            if (spotIndex != _lastTouchedSpotIndex) {
              _lastTouchedSpotIndex = spotIndex;
              if (_shouldTriggerChartHaptic(event)) {
                HapticFeedback.selectionClick();
              }
            }
          },
          getTouchedSpotIndicator: (barData, spotIndexes) {
            return spotIndexes.map((spotIndex) {
              return TouchedSpotIndicatorData(
                FlLine(
                  color: Colors.white.withValues(alpha: 0.25),
                  strokeWidth: 1.2,
                  dashArray: [4, 4],
                ),
                FlDotData(
                  show: true,
                  getDotPainter: (spot, percent, bar, index) {
                    return FlDotCirclePainter(
                      radius: 4.5,
                      color: bar.color ?? const Color(0xFFFF9500),
                      strokeWidth: 2,
                      strokeColor: Colors.white,
                    );
                  },
                ),
              );
            }).toList();
          },
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => const Color(0xE8142232),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            tooltipPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            tooltipMargin: 8,
            tooltipBorder: BorderSide(
              color: Colors.white.withValues(alpha: 0.22),
              width: 0.8,
            ),
            tooltipBorderRadius: BorderRadius.circular(12),
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final isTemp = spot.barIndex == 0;
                final hour = (spot.x * 0.5).floor();
                final min = ((spot.x % 2) * 30).toInt();
                final timeStr = '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
                if (isTemp) {
                  return LineTooltipItem(
                    '$timeStr\n',
                    TextStyle(
                      color: Colors.white.withValues(alpha: 0.65),
                      fontWeight: FontWeight.w500,
                      fontSize: 10,
                    ),
                    children: [
                      TextSpan(
                        text: '${spot.y.toStringAsFixed(1)}°C',
                        style: const TextStyle(
                          color: Color(0xFFFF9500),
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  );
                } else {
                  // Invert back normalized humidity to percentage
                  final origHum = ((spot.y - tempMinY) / tempSpan * 100.0).clamp(0.0, 100.0);
                  return LineTooltipItem(
                    '$timeStr\n',
                    TextStyle(
                      color: Colors.white.withValues(alpha: 0.65),
                      fontWeight: FontWeight.w500,
                      fontSize: 10,
                    ),
                    children: [
                      TextSpan(
                        text: '${origHum.round()}%',
                        style: const TextStyle(
                          color: Color(0xFF5AC8FA),
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ],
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
              reservedSize: 22,
              getTitlesWidget: (val, meta) {
                final intVal = val.round();
                if (intVal % 12 != 0 || intVal < 0 || intVal > 48) {
                  return const SizedBox.shrink();
                }
                final hour = (intVal * 0.5).floor();
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${hour.toString().padLeft(2, '0')}h',
                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w500, color: Colors.white38),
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
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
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
          touchCallback: (event, response) {
            if (response == null || response.lineBarSpots == null || response.lineBarSpots!.isEmpty) {
              _lastTouchedSpotIndex = null;
              return;
            }
            final spotIndex = response.lineBarSpots!.first.spotIndex;
            if (spotIndex != _lastTouchedSpotIndex) {
              _lastTouchedSpotIndex = spotIndex;
              if (_shouldTriggerChartHaptic(event)) {
                HapticFeedback.selectionClick();
              }
            }
          },
          getTouchedSpotIndicator: (barData, spotIndexes) {
            return spotIndexes.map((spotIndex) {
              return TouchedSpotIndicatorData(
                FlLine(
                  color: Colors.white.withValues(alpha: 0.25),
                  strokeWidth: 1.2,
                  dashArray: [4, 4],
                ),
                FlDotData(
                  show: true,
                  getDotPainter: (spot, percent, bar, index) {
                    return FlDotCirclePainter(
                      radius: 4.5,
                      color: const Color(0xFFAF52DE),
                      strokeWidth: 2,
                      strokeColor: Colors.white,
                    );
                  },
                ),
              );
            }).toList();
          },
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => const Color(0xE8142232),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            tooltipPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            tooltipMargin: 8,
            tooltipBorder: BorderSide(
              color: Colors.white.withValues(alpha: 0.22),
              width: 0.8,
            ),
            tooltipBorderRadius: BorderRadius.circular(12),
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final hour = (spot.x * 0.5).floor();
                final min = ((spot.x % 2) * 30).toInt();
                final timeStr = '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
                return LineTooltipItem(
                  '$timeStr\n',
                  TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontWeight: FontWeight.w500,
                    fontSize: 10,
                  ),
                  children: [
                    TextSpan(
                      text: '${spot.y.toStringAsFixed(1)} km/h',
                      style: const TextStyle(
                        color: Color(0xFFAF52DE),
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ],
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
              reservedSize: 22,
              getTitlesWidget: (val, meta) {
                final intVal = val.round();
                if (intVal % 12 != 0 || intVal < 0 || intVal > 48) {
                  return const SizedBox.shrink();
                }
                final hour = (intVal * 0.5).floor();
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${hour.toString().padLeft(2, '0')}h',
                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w500, color: Colors.white38),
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
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _buildPeriodObservationsTable(List<XemaObservationPeriod> periods) {
    if (periods.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0x35192636),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: 0.8),
        ),
        child: const Center(
          child: Text('Sense registres de període', style: TextStyle(color: Colors.white54)),
        ),
      );
    }

    final reversedPeriods = periods.reversed.toList();
    final hasPressure = reversedPeriods.any((p) => p.pressure != null);
    final hasRadiation = reversedPeriods.any((p) => p.solarRadiation != null);
    const double rowHeight = 36.0;
    const double headerHeight = 38.0;
    const double periodColWidth = 96.0;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0x35192636),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Pinned First Column (Període)
          Container(
            width: periodColWidth,
            decoration: BoxDecoration(
              color: const Color(0x45162232),
              border: Border(
                right: BorderSide(
                  color: Colors.white.withValues(alpha: 0.14),
                  width: 1.0,
                ),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 6,
                  offset: const Offset(2, 0),
                ),
              ],
            ),
            child: Column(
              children: [
                // Header cell
                Container(
                  height: headerHeight,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  color: const Color(0x253B82F6),
                  child: const Text(
                    'Període',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF60A5FA),
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                // Rows
                ...List.generate(reversedPeriods.length, (index) {
                  final p = reversedPeriods[index];
                  final isEven = index % 2 == 0;
                  return Container(
                    height: rowHeight,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    color: isEven ? Colors.transparent : Colors.white.withValues(alpha: 0.025),
                    child: Text(
                      p.period,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }),
              ],
            ),
          ),

          // 2. Horizontally scrollable observation metrics
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: SizedBox(
                width: 414.0 + (hasPressure ? 88.0 : 0.0) + (hasRadiation ? 84.0 : 0.0),
                child: Column(
                  children: [
                    // Header row
                    Container(
                      height: headerHeight,
                      color: const Color(0x203B82F6),
                      child: Row(
                        children: [
                          const _TableColHeader(title: 'Temp (°C)', width: 76),
                          const _TableColHeader(title: 'Humitat (%)', width: 84),
                          const _TableColHeader(title: 'Pluja (mm)', width: 82),
                          const _TableColHeader(title: 'Vent (km/h)', width: 86),
                          const _TableColHeader(title: 'Ratxa (km/h)', width: 86),
                          if (hasPressure)
                            const _TableColHeader(title: 'Pressió (hPa)', width: 88),
                          if (hasRadiation)
                            const _TableColHeader(title: 'Radiació', width: 84),
                        ],
                      ),
                    ),
                    // Data rows
                    ...List.generate(reversedPeriods.length, (index) {
                      final p = reversedPeriods[index];
                      final isEven = index % 2 == 0;
                      final hasRain = p.precipitationMm > 0.0;
                      return Container(
                        height: rowHeight,
                        color: isEven ? Colors.transparent : Colors.white.withValues(alpha: 0.025),
                        child: Row(
                          children: [
                            _TableCell(
                              width: 76,
                              text: p.tempAvg != null ? '${p.tempAvg!.toStringAsFixed(1)}°' : '-',
                              color: p.tempAvg != null
                                  ? (p.tempAvg! > 25
                                      ? const Color(0xFFFF9500)
                                      : (p.tempAvg! < 10
                                          ? const Color(0xFF5AC8FA)
                                          : Colors.white))
                                  : Colors.white54,
                            ),
                            _TableCell(
                              width: 84,
                              text: p.humidity != null ? '${p.humidity!.toInt()}%' : '-',
                              color: p.humidity != null ? const Color(0xFF5AC8FA) : Colors.white54,
                            ),
                            _TableCell(
                              width: 82,
                              text: '${p.precipitationMm.toStringAsFixed(1)} mm',
                              color: hasRain ? const Color(0xFF00D4FF) : Colors.white60,
                              isBold: hasRain,
                            ),
                            _TableCell(
                              width: 86,
                              text: p.windSpeed != null ? p.windSpeed!.toStringAsFixed(1) : '-',
                              color: Colors.white70,
                            ),
                            _TableCell(
                              width: 86,
                              text: p.windGust != null ? p.windGust!.toStringAsFixed(1) : '-',
                              color: p.windGust != null && p.windGust! > 25
                                  ? const Color(0xFFAF52DE)
                                  : Colors.white70,
                            ),
                            if (hasPressure)
                              _TableCell(
                                width: 88,
                                text: p.pressure != null
                                    ? (p.pressure! % 1 == 0
                                        ? p.pressure!.toInt().toString()
                                        : p.pressure!.toStringAsFixed(1))
                                    : '-',
                                color: const Color(0xFF64D2FF),
                              ),
                            if (hasRadiation)
                              _TableCell(
                                width: 84,
                                text: p.solarRadiation != null ? p.solarRadiation!.toInt().toString() : '-',
                                color: Colors.white70,
                              ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
        ],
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

class _TableColHeader extends StatelessWidget {
  final String title;
  final double width;

  const _TableColHeader({required this.title, required this.width});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF60A5FA),
            letterSpacing: -0.2,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _TableCell extends StatelessWidget {
  final double width;
  final String text;
  final Color color;
  final bool isBold;

  const _TableCell({
    required this.width,
    required this.text,
    this.color = Colors.white,
    this.isBold = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
            color: color,
          ),
          textAlign: TextAlign.center,
          maxLines: 1,
        ),
      ),
    );
  }
}
