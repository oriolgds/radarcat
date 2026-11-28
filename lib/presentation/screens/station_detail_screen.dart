import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_glass_theme.dart';
import '../../data/datasources/meteocat_municipalities_static_data.dart';
import '../../domain/entities/forecast_entities.dart';
import '../../domain/entities/xema_entities.dart';
import '../providers/favorites_providers.dart';
import '../providers/forecast_providers.dart';
import '../providers/xema_providers.dart';
import '../widgets/cupertino_glass.dart';
import 'municipal_forecast_screen.dart';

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
      body: _StationBackdrop(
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

/// Shared station backdrop: deep crystal night gradient with a subtle cold
/// radial glow rising behind the hero readout — gives the screen its own
/// atmospheric identity instead of a flat dark fill.
class _StationBackdrop extends StatelessWidget {
  final Widget child;

  const _StationBackdrop({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF142032), Color(0xFF0C131D), Color(0xFF080D14)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -180,
            left: -90,
            right: -90,
            height: 400,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF007AFF).withValues(alpha: 0.16),
                      AppGlassTheme.accentCyan.withValues(alpha: 0.06),
                      const Color(0x00000000),
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(child: child),
        ],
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
  StationTimeRange _selectedTimeRange = StationTimeRange.oneDay;
  late Future<XemaStationDetails> _detailsFuture;
  int? _lastTouchedSpotIndex;

  void _openFullscreenChart(XemaStationDetails? details) {
    HapticFeedback.lightImpact();
    Navigator.of(context).push(
      LiquidPageRoute(
        builder: (_) => StationChartFullscreenScreen(
          station: widget.station,
          initialDetails: details,
          initialRange: _selectedTimeRange,
          initialTab: _selectedChartTab,
        ),
      ),
    );
  }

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
              if (widget.showHeader) ...[
                // A. Liquid Glass Pinned Header (Morph-aligned with bottom modal):
                // the compact chrome stays pinned with live glass optics while
                // charts & metrics slide beneath it.
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _StationPinnedHeaderDelegate(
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
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                        child: CupertinoGlassContainer(
                          borderRadius: 22,
                          blurSigma: 18,
                          padding: const EdgeInsets.fromLTRB(14, 4, 8, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Pull-down indicator pill
                              Center(
                                child: Container(
                                  width: 38,
                                  height: 4.5,
                                  margin: const EdgeInsets.only(
                                    top: 4,
                                    bottom: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.white.withValues(alpha: 0.38),
                                        Colors.white.withValues(alpha: 0.18),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(2.25),
                                  ),
                                ),
                              ),

                              _buildCompactHeaderRow(hasRain, distText),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Summary reading row with tabular digits and liquid badges
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: _buildSummaryRow(totalMm, hasRain),
                  ),
                ),
              ],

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
                          snapshot.error.toString().replaceAll(
                            'Exception: ',
                            '',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 16),
                        CupertinoButton.filled(
                          onPressed: () =>
                              setState(() => _loadDetails(forceRefresh: true)),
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
                      const _SectionLabel('Resum Diari'),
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
                          Expanded(
                            child: _SectionLabel(
                              _selectedTimeRange == StationTimeRange.oneDay
                                  ? 'Evolució del Dia'
                                  : 'Històric ${_selectedTimeRange.label} (${_selectedTimeRange.fullTitle})',
                            ),
                          ),
                          const SizedBox(width: 8),
                          CupertinoCrystalPill(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            borderRadius: 10,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.08,
                            ),
                            borderColor: Colors.white.withValues(alpha: 0.16),
                            onTap: () => _openFullscreenChart(details),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  CupertinoIcons.arrow_up_left_arrow_down_right,
                                  size: 13,
                                  color: Color(0xFF60A5FA),
                                ),
                                SizedBox(width: 5),
                                Text(
                                  'Ampliar',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF90CAF9),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // Multi-temporal selector: 1D, 1S, 1M, 3M, 9M, 1A, 2A, 5A
                      _buildTimeRangeSelector(),
                      const SizedBox(height: 12),
                      _buildChartSegmentedControl(),
                      const SizedBox(height: 14),
                      RepaintBoundary(
                        child: CupertinoGlassContainer(
                          borderRadius: 22,
                          enableBlur: false,
                          backgroundGradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0x3A1E2C40), Color(0x22152022)],
                          ),
                          borderGradient: AppGlassTheme.specularRim(
                            topAlpha: 0.22,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.22),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                          padding: const EdgeInsets.all(16),
                          child: SizedBox(
                            height:
                                _selectedTimeRange == StationTimeRange.oneDay
                                ? 224
                                : 270,
                            child: _selectedTimeRange == StationTimeRange.oneDay
                                ? _buildSelectedChart(details)
                                : _buildHistoricalChart(),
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
                          const Expanded(
                            child: _SectionLabel(
                              'Dades de Període (Semihoràries)',
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${details.periods.length} registres',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.white54,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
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
        body: _StationBackdrop(child: SafeArea(child: scrollable)),
      );
    }

    return scrollable;
  }

  /// Compact pinned chrome: gem avatar + station titles + favorite/refresh/close.
  Widget _buildCompactHeaderRow(bool hasRain, String? distText) {
    // Row 1: Gem + Titles + [Favorite, Refresh, Close]
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Sculpted Liquid Crystal Gem Avatar
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: LinearGradient(
              begin: const Alignment(-0.8, -1.0),
              end: const Alignment(0.8, 1.0),
              colors: hasRain
                  ? const [Color(0x55007AFF), Color(0x220051B3)]
                  : const [Color(0x35007AFF), Color(0x140051B3)],
            ),
            border: Border.all(
              color: hasRain
                  ? const Color(0x9960A5FA)
                  : Colors.white.withValues(alpha: 0.25),
              width: 0.8,
            ),
            boxShadow: [
              BoxShadow(
                color: (hasRain ? const Color(0xFF007AFF) : Colors.black)
                    .withValues(alpha: 0.30),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Center(
            child: Icon(
              hasRain ? CupertinoIcons.drop_fill : CupertinoIcons.location_fill,
              color: const Color(0xFF60A5FA),
              size: 17,
            ),
          ),
        ),
        const SizedBox(width: 10),

        // Title and Subtitle
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.station.name,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: Colors.white,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 1.5),
              Text(
                'Estació: ${widget.station.name}${distText != null ? ' (a $distText)' : ''}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.55),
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
                final favoritesController = ref.read(
                  favoritesControllerProvider,
                );
                final isFavorite =
                    favoritesAsync.value?.any(
                      (f) =>
                          (f.latitude - widget.station.lat).abs() < 0.005 &&
                          (f.longitude - widget.station.lon).abs() < 0.005,
                    ) ==
                    true;

                return CupertinoGlassIconButton(
                  icon: isFavorite
                      ? CupertinoIcons.star_fill
                      : CupertinoIcons.star,
                  tooltip: isFavorite
                      ? 'Eliminar dels preferits'
                      : 'Desar als preferits',
                  size: 34,
                  iconSize: 15,
                  isActive: isFavorite,
                  iconColor: isFavorite
                      ? const Color(0xFFFFCC00)
                      : Colors.white70,
                  onPressed: () async {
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
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.20),
                              width: 0.8,
                            ),
                          ),
                        ),
                      );
                    }
                  },
                );
              },
            ),
            const SizedBox(width: 6),
            CupertinoGlassIconButton(
              icon: CupertinoIcons.arrow_clockwise,
              tooltip: 'Actualitzar dades',
              size: 34,
              iconSize: 15,
              onPressed: () {
                HapticFeedback.lightImpact();
                setState(() {
                  _loadDetails(forceRefresh: true);
                });
              },
            ),
            const SizedBox(width: 6),
            CupertinoGlassIconButton(
              icon: CupertinoIcons.xmark,
              tooltip: 'Tancar',
              size: 34,
              iconSize: 15,
              onPressed: () {
                if (widget.onClose != null) {
                  widget.onClose!();
                } else {
                  Navigator.of(context).pop();
                }
              },
            ),
          ],
        ),
      ],
    );
  }

  /// Hero readout instrument: crystal card with the daily accumulation, a
  /// live intensity badge, the quick municipal forecast pill and the original
  /// rain-intensity spectrum meter (`_RainIntensityMeter`).
  Widget _buildSummaryRow(double totalMm, bool hasRain) {
    return CupertinoGlassContainer(
      borderRadius: 20,
      enableBlur: false,
      backgroundGradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0x3A1E2C40), Color(0x22152022)],
      ),
      borderGradient: AppGlassTheme.specularRim(topAlpha: 0.24),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.22),
          blurRadius: 14,
          offset: const Offset(0, 4),
        ),
      ],
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: Color(0xFF00D4FF),
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 3.5),
                  Text(
                    'mm',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.70),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 10),

              // Weather Intensity Liquid Glass Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: hasRain
                      ? const Color(0xFF007AFF).withValues(alpha: 0.20)
                      : Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: hasRain
                        ? const Color(0xFF007AFF).withValues(alpha: 0.55)
                        : Colors.white.withValues(alpha: 0.16),
                    width: 0.8,
                  ),
                  boxShadow: hasRain
                      ? [
                          BoxShadow(
                            color: const Color(
                              0xFF007AFF,
                            ).withValues(alpha: 0.30),
                            blurRadius: 8,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      hasRain
                          ? CupertinoIcons.drop_fill
                          : CupertinoIcons.cloud_sun_fill,
                      size: 12,
                      color: hasRain ? const Color(0xFF60A5FA) : Colors.white60,
                    ),
                    const SizedBox(width: 4.5),
                    Text(
                      hasRain ? _formatIntensity(totalMm) : 'Sense pluja',
                      style: TextStyle(
                        color: hasRain ? const Color(0xFF90CAF9) : Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),

              const Spacer(),

              // Quick Municipal Forecast Apple Glass Pill
              BouncyPressable(
                scaleDown: 0.94,
                onTap: () {
                  HapticFeedback.lightImpact();
                  FocusScope.of(context).unfocus();
                  final mun = MeteocatMunicipalitiesStaticData.findNearest(
                    widget.station.lat,
                    widget.station.lon,
                  );
                  Navigator.of(context).push(
                    LiquidPageRoute(
                      builder: (_) => MunicipalForecastScreen(
                        municipalityCode: mun.code,
                        municipalityName: mun.name,
                        comarca: mun.comarcaName,
                        lat: widget.station.lat,
                        lon: widget.station.lon,
                      ),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF007AFF).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF007AFF).withValues(alpha: 0.40),
                      width: 0.8,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.building_2_fill,
                        size: 11,
                        color: Color(0xFF90CAF9),
                      ),
                      SizedBox(width: 4.5),
                      Text(
                        'Predicció municipal',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF90CAF9),
                        ),
                      ),
                      SizedBox(width: 3),
                      Icon(
                        CupertinoIcons.chevron_right,
                        size: 9.5,
                        color: Color(0xFF90CAF9),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _RainIntensityMeter(totalMm: totalMm),
        ],
      ),
    );
  }

  Widget _buildStationMetadataRow(
    XemaStationDetails? details,
    String? distText,
  ) {
    final dateStr = DateFormat('dd/MM/yyyy')
        .format(details?.date ?? DateTime.now());
    final altitudeStr = '${widget.station.altitude.toInt()} m';
    final comarcaStr = widget.station.comarca.isNotEmpty
        ? widget.station.comarca
        : 'Catalunya';
    final isOperativa =
        widget.station.status.toLowerCase().contains('operativa') ||
        widget.station.status.toLowerCase().contains('activa');
    final statusColor = isOperativa
        ? const Color(0xFF34C759)
        : const Color(0xFFFF9500);

    return CupertinoGlassContainer(
      borderRadius: 16,
      enableBlur: false,
      backgroundGradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0x331E2C40), Color(0x1E131E2C)],
      ),
      borderGradient: AppGlassTheme.specularRim(topAlpha: 0.18),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                  CupertinoIcons.triangle_fill,
                  size: 11,
                  color: Colors.white70,
                ),
                const SizedBox(width: 4),
                Text(
                  altitudeStr,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Colors.white70,
                    fontFeatures: [FontFeature.tabularFigures()],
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
                        blurRadius: 6,
                        spreadRadius: 1.0,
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
                        fontFeatures: const [FontFeature.tabularFigures()],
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
                subtitle: summary.totalPrecipitationMm > 0
                    ? 'Pluja acumulada'
                    : 'Sense pluja avui',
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
                    : (summary.avgTemp != null
                          ? '${summary.avgTemp!.toStringAsFixed(1)}°C'
                          : 'N/D'),
                subtitle: summary.avgTemp != null
                    ? 'Mitjana: ${summary.avgTemp!.toStringAsFixed(1)}°C'
                    : '',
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
                value: summary.avgHumidity != null
                    ? '${summary.avgHumidity!.toInt()}%'
                    : 'N/D',
                subtitle: 'Mitjana diària',
                icon: CupertinoIcons.gauge,
                accentColor: const Color(0xFF5AC8FA),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMetricTile(
                title: 'Ratxa de Vent',
                value: summary.maxWindGust != null
                    ? '${summary.maxWindGust!.toStringAsFixed(1)} km/h'
                    : 'N/D',
                subtitle: summary.maxWindGustTime != null
                    ? 'A les ${summary.maxWindGustTime}'
                    : 'Màxima registrada',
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
                value: summary.solarRadiation != null
                    ? '${summary.solarRadiation!.toStringAsFixed(1)} MJ/m²'
                    : 'N/D',
                subtitle: 'Irradiació global',
                icon: CupertinoIcons.sun_max_fill,
                accentColor: const Color(0xFFFFCC00),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMetricTile(
                title: 'Pressió Atmosfèrica',
                value: summary.avgPressure != null
                    ? '${summary.avgPressure!.toStringAsFixed(1)} hPa'
                    : 'N/D',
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
    return BouncyPressable(
      scaleDown: 0.96,
      child: CupertinoGlassContainer(
        borderRadius: 18,
        enableBlur: false,
        backgroundGradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x381E2C40), Color(0x22182030)],
        ),
        borderGradient: AppGlassTheme.specularRim(topAlpha: 0.20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Accent icon gem: recessed crystal well with a per-metric
                // tint and internal specular glow.
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8.5),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        accentColor.withValues(alpha: 0.28),
                        accentColor.withValues(alpha: 0.08),
                      ],
                    ),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.38),
                      width: 0.8,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: accentColor.withValues(alpha: 0.30),
                        blurRadius: 7,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Icon(icon, size: 13.5, color: accentColor),
                  ),
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.65),
                      letterSpacing: -0.1,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                letterSpacing: -0.4,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.45),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTimeRangeSelector() {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: StationTimeRange.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final range = StationTimeRange.values[index];
          final isSelected = _selectedTimeRange == range;

          return _CrystalRangePill(
            label: range.label,
            isSelected: isSelected,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _selectedTimeRange = range;
                if (range != StationTimeRange.oneDay && _selectedChartTab > 1) {
                  _selectedChartTab = 0;
                }
              });
            },
          );
        },
      ),
    );
  }

  Widget _buildChartSegmentedControl() {
    final is1D = _selectedTimeRange == StationTimeRange.oneDay;

    return CupertinoSlidingPillControl<int>(
      selectedValue: _selectedChartTab,
      onValueChanged: (val) {
        HapticFeedback.selectionClick();
        setState(() => _selectedChartTab = val);
      },
      options: [
        const CupertinoPillOption<int>(
          value: 0,
          label: 'Precipitació',
          icon: CupertinoIcons.drop_fill,
        ),
        CupertinoPillOption<int>(
          value: 1,
          label: is1D ? 'Temp. / Humitat' : 'Temperatures',
          icon: CupertinoIcons.thermometer,
        ),
        if (is1D)
          const CupertinoPillOption<int>(
            value: 2,
            label: 'Vent & Ratxa',
            icon: CupertinoIcons.wind,
          ),
      ],
    );
  }

  Widget _buildHistoricalChart() {
    final historicalAsync = ref.watch(
      stationHistoricalDataProvider((
        stationCode: widget.station.code,
        range: _selectedTimeRange,
      )),
    );

    return historicalAsync.when(
      loading: () => const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: Color(0xFF007AFF),
              ),
            ),
            SizedBox(height: 10),
            Text(
              'Carregant dades Open Data de la XEMA...',
              style: TextStyle(color: Colors.white60, fontSize: 12),
            ),
          ],
        ),
      ),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                CupertinoIcons.exclamationmark_triangle,
                color: Color(0xFFFF6B6B),
                size: 24,
              ),
              const SizedBox(height: 6),
              const Text(
                'No s\'han pogut carregar les dades històriques.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: 8),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                color: Colors.white12,
                borderRadius: BorderRadius.circular(10),
                onPressed: () => ref.invalidate(stationHistoricalDataProvider),
                child: const Text(
                  'Reintentar',
                  style: TextStyle(fontSize: 12, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
      data: (days) {
        if (days.isEmpty) {
          return const Center(
            child: Text(
              'Sense registres disponibles per a aquest període',
              style: TextStyle(color: Colors.white54, fontSize: 12.5),
            ),
          );
        }

        if (_selectedChartTab == 0) {
          return StationChartRenderer.buildHistoricalPrecipitationChart(
            days,
            isFullscreen: false,
            shouldTriggerChartHaptic: _shouldTriggerChartHaptic,
          );
        } else {
          return StationChartRenderer.buildHistoricalTemperatureChart(
            days,
            isFullscreen: false,
            shouldTriggerChartHaptic: _shouldTriggerChartHaptic,
          );
        }
      },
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
      return const Center(
        child: Text(
          'Sense dades de pluja',
          style: TextStyle(color: Colors.white54),
        ),
      );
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
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
            tooltipMargin: 8,
            tooltipBorder: BorderSide(
              color: Colors.white.withValues(alpha: 0.22),
              width: 0.8,
            ),
            tooltipBorderRadius: BorderRadius.circular(12),
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final hour = (group.x * 0.5).floor();
              final min = ((group.x % 2) * 30).toInt();
              final timeStr =
                  '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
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
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
                      color: Colors.white38,
                    ),
                  ),
                );
              },
            ),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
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
      return const Center(
        child: Text(
          'Sense dades de temperatura',
          style: TextStyle(color: Colors.white54),
        ),
      );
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
      final normalizedHum =
          tempMinY + (hums[i].clamp(0.0, 100.0) / 100.0) * tempSpan;
      humSpots.add(FlSpot(i.toDouble(), normalizedHum));
    }

    return LineChart(
      LineChartData(
        minY: tempMinY,
        maxY: tempMaxY,
        lineTouchData: LineTouchData(
          enabled: true,
          touchCallback: (event, response) {
            if (response == null ||
                response.lineBarSpots == null ||
                response.lineBarSpots!.isEmpty) {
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
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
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
                final timeStr =
                    '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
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
                  final origHum = ((spot.y - tempMinY) / tempSpan * 100.0)
                      .clamp(0.0, 100.0);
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
              interval: math.max(
                1.0,
                ((tempMaxY - tempMinY) / 4).roundToDouble(),
              ),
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
              interval: math.max(
                1.0,
                ((tempMaxY - tempMinY) / 4).roundToDouble(),
              ),
              getTitlesWidget: (val, meta) {
                final humPercent = ((val - tempMinY) / tempSpan * 100.0)
                    .clamp(0.0, 100.0)
                    .round();
                return Text(
                  '$humPercent%',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFF5AC8FA),
                  ),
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
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
                      color: Colors.white38,
                    ),
                  ),
                );
              },
            ),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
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
      return const Center(
        child: Text(
          'Sense dades de vent',
          style: TextStyle(color: Colors.white54),
        ),
      );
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
            if (response == null ||
                response.lineBarSpots == null ||
                response.lineBarSpots!.isEmpty) {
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
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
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
                final timeStr =
                    '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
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
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
                      color: Colors.white38,
                    ),
                  ),
                );
              },
            ),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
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
      return CupertinoGlassContainer(
        borderRadius: 20,
        enableBlur: false,
        backgroundGradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x381E2C40), Color(0x22182030)],
        ),
        borderGradient: AppGlassTheme.specularRim(topAlpha: 0.20),
        padding: const EdgeInsets.all(20),
        child: const Center(
          child: Text(
            'Sense registres de període',
            style: TextStyle(color: Colors.white54),
          ),
        ),
      );
    }

    final reversedPeriods = periods.reversed.toList();
    final hasPressure = reversedPeriods.any((p) => p.pressure != null);
    final hasRadiation = reversedPeriods.any((p) => p.solarRadiation != null);
    const double rowHeight = 36.0;
    const double headerHeight = 38.0;
    const double periodColWidth = 96.0;

    return CupertinoGlassContainer(
      borderRadius: 20,
      enableBlur: false,
      backgroundGradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0x381E2C40), Color(0x22182030)],
      ),
      borderGradient: AppGlassTheme.specularRim(topAlpha: 0.20),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.22),
          blurRadius: 14,
          offset: const Offset(0, 4),
        ),
      ],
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
                  color: const Color(0x2E007AFF),
                  child: const Text(
                    'Període',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppGlassTheme.accentBlueSoft,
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
                    color: isEven
                        ? Colors.transparent
                        : Colors.white.withValues(alpha: 0.025),
                    child: Text(
                      p.period,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                        fontFeatures: [FontFeature.tabularFigures()],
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
                width:
                    414.0 +
                    (hasPressure ? 88.0 : 0.0) +
                    (hasRadiation ? 84.0 : 0.0),
                child: Column(
                  children: [
                    // Header row
                    Container(
                      height: headerHeight,
                      color: const Color(0x26007AFF),
                      child: Row(
                        children: [
                          const _TableColHeader(title: 'Temp (°C)', width: 76),
                          const _TableColHeader(
                            title: 'Humitat (%)',
                            width: 84,
                          ),
                          const _TableColHeader(title: 'Pluja (mm)', width: 82),
                          const _TableColHeader(
                            title: 'Vent (km/h)',
                            width: 86,
                          ),
                          const _TableColHeader(
                            title: 'Ratxa (km/h)',
                            width: 86,
                          ),
                          if (hasPressure)
                            const _TableColHeader(
                              title: 'Pressió (hPa)',
                              width: 88,
                            ),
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
                        color: isEven
                            ? Colors.transparent
                            : Colors.white.withValues(alpha: 0.025),
                        child: Row(
                          children: [
                            _TableCell(
                              width: 76,
                              text: p.tempAvg != null
                                  ? '${p.tempAvg!.toStringAsFixed(1)}°'
                                  : '-',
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
                              text: p.humidity != null
                                  ? '${p.humidity!.toInt()}%'
                                  : '-',
                              color: p.humidity != null
                                  ? const Color(0xFF5AC8FA)
                                  : Colors.white54,
                            ),
                            _TableCell(
                              width: 82,
                              text:
                                  '${p.precipitationMm.toStringAsFixed(1)} mm',
                              color: hasRain
                                  ? const Color(0xFF00D4FF)
                                  : Colors.white60,
                              isBold: hasRain,
                            ),
                            _TableCell(
                              width: 86,
                              text: p.windSpeed != null
                                  ? p.windSpeed!.toStringAsFixed(1)
                                  : '-',
                              color: Colors.white70,
                            ),
                            _TableCell(
                              width: 86,
                              text: p.windGust != null
                                  ? p.windGust!.toStringAsFixed(1)
                                  : '-',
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
                                text: p.solarRadiation != null
                                    ? p.solarRadiation!.toInt().toString()
                                    : '-',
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
    final meteocatUrl =
        'https://meteo.cat/observacions/xema/dades?codi=$stationCode';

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
              Icon(
                CupertinoIcons.arrow_up_right_square,
                size: 15,
                color: Color(0xFF60A5FA),
              ),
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

/// Instrument-style section label: a small accent light-tick followed by the
/// section title, evoking an engraved instrument panel caption rather than a
/// generic bold heading.
class _SectionLabel extends StatelessWidget {
  final String title;

  const _SectionLabel(this.title);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 3,
          height: 14,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(1.5),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppGlassTheme.accentBlueSoft.withValues(alpha: 0.95),
                AppGlassTheme.accentBlueSoft.withValues(alpha: 0.25),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: -0.2,
            ),
          ),
        ),
      ],
    );
  }
}

/// Crystal time-range pill shared by the inline selector and both fullscreen
/// layouts. Selected state bakes a specular top band into the accent gradient
/// (top-left incident light falling into a deep blue body); idle state is a
/// quiet pill-tint crystal capsule.
class _CrystalRangePill extends StatelessWidget {
  final String label;
  final bool isSelected;
  final double fontSize;
  final EdgeInsetsGeometry padding;
  final VoidCallback onTap;

  const _CrystalRangePill({
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.fontSize = 12.5,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
  });

  @override
  Widget build(BuildContext context) {
    return BouncyPressable(
      scaleDown: 0.93,
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppGlassTheme.controlSpring,
        curve: AppGlassTheme.spring,
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: isSelected
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomLeft,
                  colors: [
                    Color(0x54FFFFFF),
                    Color(0x12FFFFFF),
                    Color(0xFF2E9BFF),
                    Color(0xFF0063D1),
                  ],
                  stops: [0.0, 0.14, 0.42, 1.0],
                )
              : const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomLeft,
                  colors: [Color(0x14FFFFFF), Color(0x05FFFFFF)],
                ),
          border: Border.all(
            color: isSelected
                ? Colors.white.withValues(alpha: 0.50)
                : Colors.white.withValues(alpha: 0.12),
            width: 0.8,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppGlassTheme.accentBlue.withValues(alpha: 0.40),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.15),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
              color: isSelected ? Colors.white : Colors.white70,
              letterSpacing: isSelected ? 0.2 : 0,
              shadows: isSelected
                  ? [
                      Shadow(
                        color: AppGlassTheme.accentBlue.withValues(alpha: 0.5),
                        blurRadius: 6,
                      ),
                    ]
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// Original instrument visualization: a rain-intensity spectrum strip.
///
/// Maps the daily accumulation onto the Meteocat intensity scale
/// (< 2 mm feble, < 15 mm moderada, ≥ 15 mm forta) over a 0–20 mm domain,
/// with threshold ticks and a glowing position thumb.
class _RainIntensityMeter extends StatelessWidget {
  final double totalMm;

  const _RainIntensityMeter({required this.totalMm});

  static const double _maxScale = 20.0;
  static const double _febleTick = 2.0;
  static const double _moderadaTick = 15.0;

  @override
  Widget build(BuildContext context) {
    final fraction = totalMm.clamp(0.0, _maxScale) / _maxScale;
    final febleStop = _febleTick / _maxScale;
    final moderadaStop = _moderadaTick / _maxScale;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return SizedBox(
              height: 11,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.centerLeft,
                children: [
                  // Spectrum track: quiet grey → cyan (feble) → blue (forta).
                  Positioned.fill(
                    child: Container(
                      height: 5,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2.5),
                        gradient: LinearGradient(
                          colors: [
                            const Color(0xFF2A3850),
                            AppGlassTheme.accentCyan,
                            AppGlassTheme.accentBlue,
                            const Color(0xFF0051B3),
                          ],
                          stops: [
                            0.0,
                            febleStop,
                            moderadaStop,
                            1.0,
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Threshold ticks
                  Positioned(
                    left: febleStop * width - 0.5,
                    top: 1,
                    bottom: 1,
                    width: 1,
                    child: ColoredBox(
                      color: Colors.white.withValues(alpha: 0.40),
                    ),
                  ),
                  Positioned(
                    left: moderadaStop * width - 0.5,
                    top: 1,
                    bottom: 1,
                    width: 1,
                    child: ColoredBox(
                      color: Colors.white.withValues(alpha: 0.40),
                    ),
                  ),
                  // Glowing position thumb
                  Positioned(
                    left: (fraction * width).clamp(4.0, width - 14.0),
                    top: 0,
                    child: Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: totalMm > 0.05
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.45),
                        border: Border.all(
                          color: totalMm > 0.05
                              ? AppGlassTheme.accentCyan
                              : Colors.white24,
                          width: 1.5,
                        ),
                        boxShadow: totalMm > 0.05
                            ? [
                                BoxShadow(
                                  color: AppGlassTheme.accentCyan.withValues(
                                    alpha: 0.65,
                                  ),
                                  blurRadius: 8,
                                  spreadRadius: 1,
                                ),
                              ]
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 5),
        // Scale captions aligned under each intensity zone
        SizedBox(
          height: 12,
          child: Stack(
            children: [
              Align(
                alignment: Alignment((febleStop / 2) * 2 - 1, 0),
                child: const Text(
                  'FEBLE',
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white38,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              Align(
                alignment: Alignment(((febleStop + moderadaStop) / 2) * 2 - 1, 0),
                child: const Text(
                  'MODERADA',
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white38,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              Align(
                alignment: Alignment(((moderadaStop + 1.0) / 2) * 2 - 1, 0),
                child: const Text(
                  'FORTA',
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white38,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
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
            color: AppGlassTheme.accentBlueSoft,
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
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          textAlign: TextAlign.center,
          maxLines: 1,
        ),
      ),
    );
  }
}

/// Fullscreen Interactive Zoom & Pan Chart Screen for XEMA Stations.
/// Provides time-range selectors (1D, 1S, 1M, 3M, 9M, 1A, 2A, 5A),
/// variable selectors, and pan/zoom InteractiveViewer with responsive width.
class StationChartFullscreenScreen extends ConsumerStatefulWidget {
  final XemaStation station;
  final XemaStationDetails? initialDetails;
  final StationTimeRange initialRange;
  final int initialTab;

  const StationChartFullscreenScreen({
    super.key,
    required this.station,
    this.initialDetails,
    this.initialRange = StationTimeRange.oneDay,
    this.initialTab = 0,
  });

  @override
  ConsumerState<StationChartFullscreenScreen> createState() =>
      _StationChartFullscreenScreenState();
}

class _StationChartFullscreenScreenState
    extends ConsumerState<StationChartFullscreenScreen> {
  late StationTimeRange _range;
  late int _tab;
  double _zoomLevel = 1.0;
  double _panFraction = 0.0;

  final Map<int, Offset> _pinchPointers = {};
  double _pinchInitialDist = 0.0;
  double _pinchInitialZoom = 1.0;

  @override
  void initState() {
    super.initState();
    _range = widget.initialRange;
    _tab = widget.initialTab;
  }

  void _resetZoom() {
    HapticFeedback.lightImpact();
    setState(() {
      _zoomLevel = 1.0;
      _panFraction = 0.0;
    });
  }

  void _zoomIn() {
    HapticFeedback.selectionClick();
    setState(() {
      _zoomLevel = (_zoomLevel * 1.6).clamp(1.0, 100.0);
    });
  }

  void _zoomOut() {
    HapticFeedback.selectionClick();
    setState(() {
      _zoomLevel = (_zoomLevel / 1.6).clamp(1.0, 100.0);
      if (_zoomLevel <= 1.02) {
        _zoomLevel = 1.0;
        _panFraction = 0.0;
      }
    });
  }

  List<HistoricalStationDay> _computeVisibleDays(
    List<HistoricalStationDay> allDays,
  ) {
    if (allDays.isEmpty) return allDays;
    final total = allDays.length;
    if (_zoomLevel <= 1.01 || total <= 6) return allDays;

    final minVisible = math.min(total, 6);
    final visibleCount = (total / _zoomLevel).round().clamp(minVisible, total);
    final maxStartIndex = total - visibleCount;
    final startIndex = (_panFraction * maxStartIndex).round().clamp(
      0,
      maxStartIndex,
    );
    final endIndex = math.min(total, startIndex + visibleCount);

    return allDays.sublist(startIndex, endIndex);
  }

  Widget _wrapWithPinchZoom(Widget child, int totalDays) {
    return Listener(
      onPointerDown: (e) {
        _pinchPointers[e.pointer] = e.localPosition;
        if (_pinchPointers.length == 2) {
          final pts = _pinchPointers.values.toList();
          _pinchInitialDist = (pts[0] - pts[1]).distance;
          _pinchInitialZoom = _zoomLevel;
        }
      },
      onPointerMove: (e) {
        _pinchPointers[e.pointer] = e.localPosition;
        if (_pinchPointers.length == 2 && _pinchInitialDist > 10) {
          final pts = _pinchPointers.values.toList();
          final currentDist = (pts[0] - pts[1]).distance;
          final scale = currentDist / _pinchInitialDist;
          final maxZ = math.max(1.0, totalDays / 6.0);
          final targetZ = (_pinchInitialZoom * scale).clamp(1.0, maxZ);
          if ((targetZ - _zoomLevel).abs() > 0.03) {
            setState(() {
              _zoomLevel = targetZ;
            });
          }
        }
      },
      onPointerUp: (e) => _pinchPointers.remove(e.pointer),
      onPointerCancel: (e) => _pinchPointers.remove(e.pointer),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onDoubleTap: () {
          HapticFeedback.lightImpact();
          setState(() {
            final maxZ = math.max(1.0, totalDays / 6.0);
            if (_zoomLevel >= 3.0) {
              _zoomLevel = 1.0;
              _panFraction = 0.0;
            } else {
              _zoomLevel = (_zoomLevel * 2.2).clamp(1.0, maxZ);
            }
          });
        },
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final is1D = _range == StationTimeRange.oneDay;
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: _StationBackdrop(
        child: SafeArea(
          child: isLandscape
              ? _buildLandscapeLayout(is1D)
              : _buildPortraitLayout(is1D),
        ),
      ),
    );
  }

  Widget _buildLandscapeLayout(bool is1D) {
    final isZoomed = _zoomLevel > 1.02;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Left Side Vertical Control Rail (Liquid Crystal)
        CupertinoGlassContainer(
          margin: const EdgeInsets.fromLTRB(10, 8, 4, 8),
          width: 124,
          borderRadius: 18,
          enableBlur: false,
          backgroundGradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x3A1E2C40), Color(0x22152022)],
          ),
          borderGradient: AppGlassTheme.specularRim(topAlpha: 0.20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.22),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Column(
            children: [
              // 1. Top Action Row: Exit Button & 1:1 Reset Zoom
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CupertinoCrystalPill(
                    padding: const EdgeInsets.all(7),
                    borderRadius: 10,
                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                    borderColor: Colors.white.withValues(alpha: 0.16),
                    onTap: () => Navigator.of(context).pop(),
                    child: const Icon(
                      CupertinoIcons.xmark,
                      size: 15,
                      color: Colors.white70,
                    ),
                  ),
                  CupertinoCrystalPill(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    borderRadius: 10,
                    backgroundColor: isZoomed
                        ? const Color(0xFF007AFF).withValues(alpha: 0.25)
                        : Colors.white.withValues(alpha: 0.08),
                    borderColor: isZoomed
                        ? const Color(0xFF32D2FE).withValues(alpha: 0.60)
                        : Colors.white.withValues(alpha: 0.16),
                    onTap: _resetZoom,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          CupertinoIcons.arrow_counterclockwise,
                          size: 11,
                          color: isZoomed
                              ? const Color(0xFF32D2FE)
                              : Colors.white70,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '1:1',
                          style: TextStyle(
                            fontSize: 11,
                            color: isZoomed
                                ? const Color(0xFF32D2FE)
                                : Colors.white70,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (!is1D) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: CupertinoCrystalPill(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        borderRadius: 8,
                        backgroundColor: Colors.white.withValues(alpha: 0.08),
                        borderColor: Colors.white.withValues(alpha: 0.16),
                        onTap: _zoomOut,
                        child: const Center(
                          child: Icon(
                            CupertinoIcons.minus,
                            size: 13,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: CupertinoCrystalPill(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        borderRadius: 8,
                        backgroundColor: Colors.white.withValues(alpha: 0.08),
                        borderColor: Colors.white.withValues(alpha: 0.16),
                        onTap: _zoomIn,
                        child: const Center(
                          child: Icon(
                            CupertinoIcons.plus,
                            size: 13,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),

              // 2. Variable Tabs (Precip, Temp, Vent)
              Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.10),
                    width: 0.6,
                  ),
                ),
                padding: const EdgeInsets.all(2),
                child: Column(
                  children: [
                    _buildLandscapeTabItem(
                      'Pluja',
                      0,
                      CupertinoIcons.drop_fill,
                    ),
                    const SizedBox(height: 2),
                    _buildLandscapeTabItem(
                      is1D ? 'Temp' : 'Temp',
                      1,
                      CupertinoIcons.thermometer,
                    ),
                    if (is1D) ...[
                      const SizedBox(height: 2),
                      _buildLandscapeTabItem('Vent', 2, CupertinoIcons.wind),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),

              // 3. Time Range Selector (Scrollable vertical list)
              Expanded(
                child: ListView.separated(
                  physics: const BouncingScrollPhysics(),
                  itemCount: StationTimeRange.values.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final r = StationTimeRange.values[index];
                    final isSelected = _range == r;

                    return _CrystalRangePill(
                      label: r.label,
                      isSelected: isSelected,
                      fontSize: 11,
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _range = r;
                          if (r != StationTimeRange.oneDay && _tab > 1) {
                            _tab = 0;
                          }
                          _zoomLevel = 1.0;
                          _panFraction = 0.0;
                        });
                      },
                    );
                  },
                ),
              ),

              const SizedBox(height: 4),
              Icon(
                CupertinoIcons.hand_draw,
                size: 13,
                color: Colors.white.withValues(alpha: 0.35),
              ),
            ],
          ),
        ),

        // Right Chart Area (Takes 100% of vertical height!)
        Expanded(
          child: CupertinoGlassContainer(
            margin: const EdgeInsets.fromLTRB(4, 8, 10, 8),
            borderRadius: 18,
            enableBlur: false,
            backgroundGradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0x3A1E2C40), Color(0x22152022)],
            ),
            borderGradient: AppGlassTheme.specularRim(topAlpha: 0.20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
            padding: const EdgeInsets.all(10),
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (is1D) {
                  return _buildFullscreen1DChart(constraints);
                } else {
                  return _buildFullscreenHistoricalChart(
                    constraints,
                    isLandscape: true,
                  );
                }
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPortraitLayout(bool is1D) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Top Header: Title, Station, Reset Zoom & Close
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.station.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Gràfic ampliat · ${_range.label} (${_range.fullTitle})',
                      style: const TextStyle(
                        color: Color(0xFF60A5FA),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (!is1D) ...[
                CupertinoCrystalPill(
                  padding: const EdgeInsets.all(7),
                  borderRadius: 10,
                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                  borderColor: Colors.white.withValues(alpha: 0.16),
                  onTap: _zoomOut,
                  child: const Icon(
                    CupertinoIcons.minus,
                    size: 14,
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(width: 6),
                CupertinoCrystalPill(
                  padding: const EdgeInsets.all(7),
                  borderRadius: 10,
                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                  borderColor: Colors.white.withValues(alpha: 0.16),
                  onTap: _zoomIn,
                  child: const Icon(
                    CupertinoIcons.plus,
                    size: 14,
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              CupertinoCrystalPill(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                borderRadius: 10,
                backgroundColor: _zoomLevel > 1.02
                    ? const Color(0xFF007AFF).withValues(alpha: 0.25)
                    : Colors.white.withValues(alpha: 0.08),
                borderColor: _zoomLevel > 1.02
                    ? const Color(0xFF32D2FE).withValues(alpha: 0.60)
                    : Colors.white.withValues(alpha: 0.16),
                onTap: _resetZoom,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      CupertinoIcons.arrow_counterclockwise,
                      size: 11,
                      color: _zoomLevel > 1.02
                          ? const Color(0xFF32D2FE)
                          : Colors.white70,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '1:1',
                      style: TextStyle(
                        fontSize: 11,
                        color: _zoomLevel > 1.02
                            ? const Color(0xFF32D2FE)
                            : Colors.white70,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              CupertinoCrystalPill(
                padding: const EdgeInsets.all(7),
                borderRadius: 10,
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                borderColor: Colors.white.withValues(alpha: 0.16),
                onTap: () => Navigator.of(context).pop(),
                child: const Icon(
                  CupertinoIcons.xmark,
                  size: 16,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
        ),

        // 2. Time Range Selector
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: StationTimeRange.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final r = StationTimeRange.values[index];
                final isSelected = _range == r;

                return _CrystalRangePill(
                  label: r.label,
                  isSelected: isSelected,
                  fontSize: 12,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _range = r;
                      if (r != StationTimeRange.oneDay && _tab > 1) {
                        _tab = 0;
                      }
                      _zoomLevel = 1.0;
                      _panFraction = 0.0;
                    });
                  },
                );
              },
            ),
          ),
        ),

        // 3. Variable Tabs Selector
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: CupertinoSlidingPillControl<int>(
            selectedValue: _tab,
            onValueChanged: (val) {
              HapticFeedback.selectionClick();
              setState(() {
                _tab = val;
                _zoomLevel = 1.0;
                _panFraction = 0.0;
              });
            },
            options: [
              const CupertinoPillOption<int>(
                value: 0,
                label: 'Precipitació',
                icon: CupertinoIcons.drop_fill,
              ),
              CupertinoPillOption<int>(
                value: 1,
                label: is1D ? 'Temp. / Humitat' : 'Temperatures',
                icon: CupertinoIcons.thermometer,
              ),
              if (is1D)
                const CupertinoPillOption<int>(
                  value: 2,
                  label: 'Vent & Ratxa',
                  icon: CupertinoIcons.wind,
                ),
            ],
          ),
        ),

        // 4. Instructions hint badge
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              Icon(
                is1D ? CupertinoIcons.hand_draw : CupertinoIcons.zoom_in,
                size: 12,
                color: Colors.white.withValues(alpha: 0.45),
              ),
              const SizedBox(width: 5),
              Text(
                is1D ? 'Toca el gràfic per consultar les dades hora a hora' : 'Pessiga l\'eix temporal per ampliar detall o llisca el selector',
                style: TextStyle(
                  fontSize: 10.5,
                  color: Colors.white.withValues(alpha: 0.45),
                ),
              ),
            ],
          ),
        ),

        // 5. Expanded Pannable & Zoomable Chart Area
        Expanded(
          child: CupertinoGlassContainer(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            borderRadius: 20,
            enableBlur: false,
            backgroundGradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0x3A1E2C40), Color(0x22152022)],
            ),
            borderGradient: AppGlassTheme.specularRim(topAlpha: 0.20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
            padding: const EdgeInsets.all(14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (is1D) {
                  return _buildFullscreen1DChart(constraints);
                } else {
                  return _buildFullscreenHistoricalChart(
                    constraints,
                    isLandscape: false,
                  );
                }
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLandscapeTabItem(String title, int index, IconData icon) {
    final isSelected = _tab == index;
    return BouncyPressable(
      scaleDown: 0.95,
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          _tab = index;
          _zoomLevel = 1.0;
          _panFraction = 0.0;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          color: isSelected ? const Color(0xFF007AFF) : Colors.transparent,
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF007AFF).withValues(alpha: 0.4),
                    blurRadius: 5,
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 11,
              color: isSelected ? Colors.white : Colors.white60,
            ),
            const SizedBox(width: 4),
            Text(
              title,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: isSelected ? Colors.white : Colors.white60,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFullscreen1DChart(BoxConstraints constraints) {
    final details = widget.initialDetails;
    if (details == null) {
      return const Center(
        child: Text('Sense dades', style: TextStyle(color: Colors.white54)),
      );
    }

    return RepaintBoundary(
      child: SizedBox(
        width: constraints.maxWidth,
        height: constraints.maxHeight,
        child: _tab == 0
            ? StationChartRenderer.buildPrecipitationChart(
                details.precipitationSeries,
              )
            : (_tab == 1
                  ? StationChartRenderer.buildTemperatureHumidityChart(
                      details.temperatureSeries,
                      details.humiditySeries,
                    )
                  : StationChartRenderer.buildWindChart(
                      details.windSpeedSeries,
                    )),
      ),
    );
  }

  Widget _buildFullscreenHistoricalChart(
    BoxConstraints constraints, {
    bool isLandscape = false,
  }) {
    final historicalAsync = ref.watch(
      stationHistoricalDataProvider((
        stationCode: widget.station.code,
        range: _range,
      )),
    );

    return historicalAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          color: Color(0xFF007AFF),
        ),
      ),
      error: (err, _) => const Center(
        child: Text(
          'No s\'han pogut carregar les dades històriques.',
          style: TextStyle(color: Colors.white70),
        ),
      ),
      data: (days) {
        if (days.isEmpty) {
          return const Center(
            child: Text(
              'Sense dades per al període',
              style: TextStyle(color: Colors.white54),
            ),
          );
        }

        final visibleDays = _computeVisibleDays(days);
        final isZoomed = visibleDays.length < days.length;
        final windowFraction = (visibleDays.length / days.length).clamp(
          0.01,
          1.0,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Dynamic Zoom status badge when zoomed in
            if (isZoomed)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF007AFF).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFF32D2FE)
                              .withValues(alpha: 0.40),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            CupertinoIcons.zoom_in,
                            size: 12,
                            color: Color(0xFF32D2FE),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${DateFormat('dd/MM/yy').format(visibleDays.first.date)} – ${DateFormat('dd/MM/yy').format(visibleDays.last.date)}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF007AFF)
                                  .withValues(alpha: 0.40),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${visibleDays.length} d · ${_zoomLevel.toStringAsFixed(1)}x',
                              style: const TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF32D2FE),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // Main Chart Canvas rendered with native 1:1 scale and pinch gesture
            Expanded(
              child: _wrapWithPinchZoom(
                RepaintBoundary(
                  child: _tab == 0
                      ? StationChartRenderer.buildHistoricalPrecipitationChart(
                          visibleDays,
                          isFullscreen: true,
                          isLandscape: isLandscape,
                        )
                      : StationChartRenderer.buildHistoricalTemperatureChart(
                          visibleDays,
                          isFullscreen: true,
                          isLandscape: isLandscape,
                        ),
                ),
                days.length,
              ),
            ),

            // Liquid Crystal Timeline Scrubber Bar
            if (days.length > 7) ...[
              const SizedBox(height: 6),
              _HistoricalTimelineScrubber(
                startDate: days.first.date,
                endDate: days.last.date,
                visibleStartDate: visibleDays.first.date,
                visibleEndDate: visibleDays.last.date,
                panFraction: _panFraction,
                windowFraction: windowFraction,
                onPanChanged: (newPan) {
                  setState(() {
                    _panFraction = newPan;
                  });
                },
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Liquid Crystal Timeline Scrubber for horizontal navigation across historical data.
class _HistoricalTimelineScrubber extends StatelessWidget {
  final DateTime startDate;
  final DateTime endDate;
  final DateTime visibleStartDate;
  final DateTime visibleEndDate;
  final double panFraction;
  final double windowFraction;
  final ValueChanged<double> onPanChanged;

  const _HistoricalTimelineScrubber({
    required this.startDate,
    required this.endDate,
    required this.visibleStartDate,
    required this.visibleEndDate,
    required this.panFraction,
    required this.windowFraction,
    required this.onPanChanged,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final capsuleWidth = (totalWidth * windowFraction).clamp(
          24.0,
          totalWidth,
        );
        final availableTrack = math.max(1.0, totalWidth - capsuleWidth);
        final capsuleLeft = (availableTrack * panFraction).clamp(
          0.0,
          availableTrack,
        );

        return Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0x30182438),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.10),
              width: 0.6,
            ),
          ),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (details) {
              if (availableTrack <= 0) return;
              final deltaFraction = details.delta.dx / availableTrack;
              final newPan = (panFraction + deltaFraction).clamp(0.0, 1.0);
              onPanChanged(newPan);
            },
            onTapDown: (details) {
              if (availableTrack <= 0) return;
              final tapX = details.localPosition.dx;
              final targetLeft = tapX - (capsuleWidth / 2);
              final newPan = (targetLeft / availableTrack).clamp(0.0, 1.0);
              HapticFeedback.selectionClick();
              onPanChanged(newPan);
            },
            child: Stack(
              children: [
                // Track line background
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                // Start and End labels
                Positioned(
                  left: 6,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: Text(
                      DateFormat('dd/MM/yy').format(startDate),
                      style: TextStyle(
                        fontSize: 9,
                        color: Colors.white.withValues(alpha: 0.35),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 6,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: Text(
                      DateFormat('dd/MM/yy').format(endDate),
                      style: TextStyle(
                        fontSize: 9,
                        color: Colors.white.withValues(alpha: 0.35),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                // Active window capsule
                Positioned(
                  left: capsuleLeft,
                  width: capsuleWidth,
                  top: 1,
                  bottom: 1,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF007AFF).withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: const Color(0xFF32D2FE).withValues(alpha: 0.70),
                        width: 0.8,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF007AFF)
                              .withValues(alpha: 0.30),
                          blurRadius: 5,
                        ),
                      ],
                    ),
                    child: Center(
                      child: Container(
                        width: 14,
                        height: 3,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(1.5),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Static helper class for rendering unified FlCharts for XEMA stations.
class StationChartRenderer {
  static Widget buildPrecipitationChart(
    List<double> precip, {
    bool Function(FlTouchEvent)? shouldTriggerChartHaptic,
  }) {
    if (precip.isEmpty) {
      return const Center(
        child: Text(
          'Sense dades de pluja',
          style: TextStyle(color: Colors.white54),
        ),
      );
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

    int? lastTouchedSpotIndex;

    return BarChart(
      BarChartData(
        maxY: (maxVal * 1.3).clamp(1.0, 200.0),
        barTouchData: BarTouchData(
          enabled: true,
          touchCallback: (event, response) {
            if (response == null || response.spot == null) {
              lastTouchedSpotIndex = null;
              return;
            }
            final spotIndex = response.spot!.touchedBarGroupIndex;
            if (spotIndex != lastTouchedSpotIndex) {
              lastTouchedSpotIndex = spotIndex;
              if (shouldTriggerChartHaptic?.call(event) ?? false) {
                HapticFeedback.selectionClick();
              }
            }
          },
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => const Color(0xE8142232),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
            tooltipMargin: 8,
            tooltipBorder: BorderSide(
              color: Colors.white.withValues(alpha: 0.22),
              width: 0.8,
            ),
            tooltipBorderRadius: BorderRadius.circular(12),
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final hour = (group.x * 0.5).floor();
              final min = ((group.x % 2) * 30).toInt();
              final timeStr =
                  '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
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
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
                      color: Colors.white38,
                    ),
                  ),
                );
              },
            ),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        borderData: FlBorderData(show: false),
        barGroups: barGroups,
      ),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  static Widget buildTemperatureHumidityChart(
    List<double> temps,
    List<double> hums, {
    bool Function(FlTouchEvent)? shouldTriggerChartHaptic,
  }) {
    if (temps.isEmpty && hums.isEmpty) {
      return const Center(
        child: Text(
          'Sense dades de temperatura',
          style: TextStyle(color: Colors.white54),
        ),
      );
    }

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

    final humSpots = <FlSpot>[];
    for (var i = 0; i < hums.length; i++) {
      final normalizedHum =
          tempMinY + (hums[i].clamp(0.0, 100.0) / 100.0) * tempSpan;
      humSpots.add(FlSpot(i.toDouble(), normalizedHum));
    }

    int? lastTouchedSpotIndex;

    return LineChart(
      LineChartData(
        minY: tempMinY,
        maxY: tempMaxY,
        lineTouchData: LineTouchData(
          enabled: true,
          touchCallback: (event, response) {
            if (response == null ||
                response.lineBarSpots == null ||
                response.lineBarSpots!.isEmpty) {
              lastTouchedSpotIndex = null;
              return;
            }
            final spotIndex = response.lineBarSpots!.first.spotIndex;
            if (spotIndex != lastTouchedSpotIndex) {
              lastTouchedSpotIndex = spotIndex;
              if (shouldTriggerChartHaptic?.call(event) ?? false) {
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
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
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
                final timeStr =
                    '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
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
                  final origHum = ((spot.y - tempMinY) / tempSpan * 100.0)
                      .clamp(0.0, 100.0);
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
              interval: math.max(
                1.0,
                ((tempMaxY - tempMinY) / 4).roundToDouble(),
              ),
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
              interval: math.max(
                1.0,
                ((tempMaxY - tempMinY) / 4).roundToDouble(),
              ),
              getTitlesWidget: (val, meta) {
                final humPercent = ((val - tempMinY) / tempSpan * 100.0)
                    .clamp(0.0, 100.0)
                    .round();
                return Text(
                  '$humPercent%',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFF5AC8FA),
                  ),
                );
              },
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
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
                      color: Colors.white38,
                    ),
                  ),
                );
              },
            ),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: tempSpots,
            isCurved: true,
            curveSmoothness: 0.2,
            color: const Color(0xFFFF9500),
            barWidth: 2.5,
            isStrokeCapRound: true,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0xFFFF9500).withValues(alpha: 0.25),
                  const Color(0xFFFF9500).withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          LineChartBarData(
            spots: humSpots,
            isCurved: true,
            curveSmoothness: 0.2,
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

  static Widget buildWindChart(
    List<double> winds, {
    bool Function(FlTouchEvent)? shouldTriggerChartHaptic,
  }) {
    if (winds.isEmpty) {
      return const Center(
        child: Text(
          'Sense dades de vent',
          style: TextStyle(color: Colors.white54),
        ),
      );
    }

    final spots = <FlSpot>[];
    for (var i = 0; i < winds.length; i++) {
      spots.add(FlSpot(i.toDouble(), winds[i]));
    }

    int? lastTouchedSpotIndex;

    return LineChart(
      LineChartData(
        lineTouchData: LineTouchData(
          enabled: true,
          touchCallback: (event, response) {
            if (response == null ||
                response.lineBarSpots == null ||
                response.lineBarSpots!.isEmpty) {
              lastTouchedSpotIndex = null;
              return;
            }
            final spotIndex = response.lineBarSpots!.first.spotIndex;
            if (spotIndex != lastTouchedSpotIndex) {
              lastTouchedSpotIndex = spotIndex;
              if (shouldTriggerChartHaptic?.call(event) ?? false) {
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
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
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
                final timeStr =
                    '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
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
                '${val.toInt()} k',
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
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
                      color: Colors.white38,
                    ),
                  ),
                );
              },
            ),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.2,
            color: const Color(0xFFAF52DE),
            barWidth: 2.2,
            isStrokeCapRound: true,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0xFFAF52DE).withValues(alpha: 0.25),
                  const Color(0xFFAF52DE).withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ],
      ),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  static AxisTitles buildHistoricalBottomTitles(
    List<HistoricalStationDay> days, {
    bool isFullscreen = false,
    bool isLandscape = false,
  }) {
    if (days.isEmpty) {
      return const AxisTitles(sideTitles: SideTitles(showTitles: false));
    }

    final isUltraDetailed = days.length <= 12;
    final bool useMonthYear = days.length > 120;

    final targetLabelCount = isLandscape
        ? (isFullscreen ? (isUltraDetailed ? 12 : 10) : 7)
        : (isFullscreen ? (days.length <= 7 ? 7 : 5) : 4);

    final step = math.max(1, (days.length / targetLabelCount).round());
    const catWeekdays = ['dl', 'dt', 'dc', 'dj', 'dv', 'ds', 'dg'];

    return AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: isFullscreen ? 24 : 22,
        interval: step.toDouble(),
        getTitlesWidget: (val, meta) {
          final idx = val.round();
          if (idx < 0 || idx >= days.length) return const SizedBox.shrink();

          final isStepIndex = (idx % step == 0);
          final isLast = (idx == days.length - 1);

          if (!isStepIndex) {
            if (!isLast || ((days.length - 1) % step) < (step * 0.55)) {
              return const SizedBox.shrink();
            }
          }

          final d = days[idx];
          final weekdayStr = catWeekdays[(d.date.weekday - 1) % 7];
          final String label = isUltraDetailed
              ? '$weekdayStr ${DateFormat('dd/MM').format(d.date)}'
              : (useMonthYear
                    ? DateFormat('MMM yy').format(d.date)
                    : DateFormat('dd/MM').format(d.date));

          return Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              label,
              style: TextStyle(
                fontSize: isFullscreen ? (isUltraDetailed ? 9.5 : 9.0) : 8.5,
                fontWeight: isUltraDetailed ? FontWeight.w600 : FontWeight.w500,
                color: isUltraDetailed ? Colors.white70 : Colors.white38,
              ),
            ),
          );
        },
      ),
    );
  }

  static Widget buildHistoricalPrecipitationChart(
    List<HistoricalStationDay> days, {
    bool isFullscreen = false,
    bool isLandscape = false,
    bool Function(FlTouchEvent)? shouldTriggerChartHaptic,
  }) {
    final totalPrecip = days.fold<double>(
      0.0,
      (acc, d) => acc + (d.totalPrecipitationMm ?? 0.0),
    );
    final rainyDays = days
        .where((d) => (d.totalPrecipitationMm ?? 0.0) >= 0.1)
        .length;
    HistoricalStationDay? maxDay;
    for (final d in days) {
      if (d.totalPrecipitationMm != null) {
        if (maxDay == null ||
            (d.totalPrecipitationMm! > (maxDay.totalPrecipitationMm ?? 0.0))) {
          maxDay = d;
        }
      }
    }

    final barGroups = <BarChartGroupData>[];
    var maxVal = 1.0;
    final rodWidth = isFullscreen
        ? (days.length <= 10
              ? (isLandscape ? 28.0 : 20.0)
              : (days.length <= 25
                    ? (isLandscape ? 16.0 : 12.0)
                    : (days.length <= 60
                          ? (isLandscape ? 9.0 : 7.0)
                          : (days.length <= 120
                                ? 4.5
                                : (days.length <= 365 ? 2.5 : 1.5)))))
        : (220.0 / days.length).clamp(1.5, 10.0);

    for (var i = 0; i < days.length; i++) {
      final val = days[i].totalPrecipitationMm ?? 0.0;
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
              color: val > 0 ? null : Colors.white10,
              width: rodWidth,
              borderRadius: BorderRadius.circular(math.min(rodWidth / 2, 6.0)),
            ),
          ],
        ),
      );
    }

    int? lastTouchedSpotIndex;

    final chart = BarChart(
      BarChartData(
        maxY: (maxVal * 1.25).clamp(1.0, 500.0),
        barTouchData: BarTouchData(
          enabled: true,
          touchCallback: (event, response) {
            if (response == null || response.spot == null) {
              lastTouchedSpotIndex = null;
              return;
            }
            final spotIndex = response.spot!.touchedBarGroupIndex;
            if (spotIndex != lastTouchedSpotIndex) {
              lastTouchedSpotIndex = spotIndex;
              if (shouldTriggerChartHaptic?.call(event) ?? false) {
                HapticFeedback.selectionClick();
              }
            }
          },
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => const Color(0xE8142232),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 7,
            ),
            tooltipMargin: 8,
            tooltipBorder: BorderSide(
              color: Colors.white.withValues(alpha: 0.22),
              width: 0.8,
            ),
            tooltipBorderRadius: BorderRadius.circular(10),
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final d = (group.x >= 0 && group.x < days.length)
                  ? days[group.x]
                  : null;
              final dateStr = d != null
                  ? DateFormat('dd/MM/yyyy').format(d.date)
                  : '';
              return BarTooltipItem(
                '$dateStr\n',
                TextStyle(
                  color: Colors.white.withValues(alpha: 0.65),
                  fontWeight: FontWeight.w500,
                  fontSize: 10,
                ),
                children: [
                  TextSpan(
                    text: '${rod.toY.toStringAsFixed(1)} mm',
                    style: const TextStyle(
                      color: Color(0xFF00D4FF),
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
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
                val.toStringAsFixed(0),
                style: const TextStyle(fontSize: 9, color: Colors.white38),
              ),
            ),
          ),
          bottomTitles: buildHistoricalBottomTitles(
            days,
            isFullscreen: isFullscreen,
            isLandscape: isLandscape,
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        borderData: FlBorderData(show: false),
        barGroups: barGroups,
      ),
      duration: days.length <= 90
          ? const Duration(milliseconds: 300)
          : Duration.zero,
      curve: Curves.easeOutCubic,
    );

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: isLandscape ? 4 : 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildHistoricalStatPill(
                'Acumulada',
                '${totalPrecip.toStringAsFixed(1)} mm',
                const Color(0xFF00D4FF),
              ),
              _buildHistoricalStatPill(
                'Dies pluja',
                '$rainyDays d',
                const Color(0xFF60A5FA),
              ),
              if (maxDay != null)
                _buildHistoricalStatPill(
                  'Màxim diari',
                  '${(maxDay.totalPrecipitationMm ?? 0).toStringAsFixed(1)} mm',
                  const Color(0xFF38BDF8),
                ),
            ],
          ),
        ),
        Expanded(child: chart),
      ],
    );
  }

  static Widget buildHistoricalTemperatureChart(
    List<HistoricalStationDay> days, {
    bool isFullscreen = false,
    bool isLandscape = false,
    bool Function(FlTouchEvent)? shouldTriggerChartHaptic,
  }) {
    final maxSpots = <FlSpot>[];
    final meanSpots = <FlSpot>[];
    final minSpots = <FlSpot>[];

    var minT = 100.0;
    var maxT = -100.0;
    var sumMean = 0.0;
    var countMean = 0;
    HistoricalStationDay? maxDay;
    HistoricalStationDay? minDay;

    for (var i = 0; i < days.length; i++) {
      final d = days[i];
      if (d.maxTemp != null) {
        maxSpots.add(FlSpot(i.toDouble(), d.maxTemp!));
        if (d.maxTemp! > maxT) {
          maxT = d.maxTemp!;
          maxDay = d;
        }
      }
      if (d.meanTemp != null) {
        meanSpots.add(FlSpot(i.toDouble(), d.meanTemp!));
        sumMean += d.meanTemp!;
        countMean++;
      }
      if (d.minTemp != null) {
        minSpots.add(FlSpot(i.toDouble(), d.minTemp!));
        if (d.minTemp! < minT) {
          minT = d.minTemp!;
          minDay = d;
        }
      }
    }

    if (minT > maxT) {
      minT = 0.0;
      maxT = 25.0;
    }
    final avgPeriod = countMean > 0 ? (sumMean / countMean) : 0.0;
    final tPadding = math.max(2.0, (maxT - minT) * 0.12);
    final chartMinY = (minT - tPadding).floorToDouble();
    final chartMaxY = (maxT + tPadding).ceilToDouble();

    int? lastTouchedSpotIndex;

    final showDots = isFullscreen && days.length <= 25;
    FlDotData buildDotData(Color color) {
      if (!showDots) return const FlDotData(show: false);
      return FlDotData(
        show: true,
        getDotPainter: (spot, percent, barData, index) {
          return FlDotCirclePainter(
            radius: days.length <= 10 ? 4.0 : 2.8,
            color: color,
            strokeWidth: 1.5,
            strokeColor: Colors.white.withValues(alpha: 0.9),
          );
        },
      );
    }

    final chart = LineChart(
      LineChartData(
        minY: chartMinY,
        maxY: chartMaxY,
        lineTouchData: LineTouchData(
          enabled: true,
          touchCallback: (event, response) {
            if (response == null ||
                response.lineBarSpots == null ||
                response.lineBarSpots!.isEmpty) {
              lastTouchedSpotIndex = null;
              return;
            }
            final spotIndex = response.lineBarSpots!.first.spotIndex;
            if (spotIndex != lastTouchedSpotIndex) {
              lastTouchedSpotIndex = spotIndex;
              if (shouldTriggerChartHaptic?.call(event) ?? false) {
                HapticFeedback.selectionClick();
              }
            }
          },
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => const Color(0xE8142232),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 7,
            ),
            tooltipMargin: 8,
            tooltipBorder: BorderSide(
              color: Colors.white.withValues(alpha: 0.22),
              width: 0.8,
            ),
            tooltipBorderRadius: BorderRadius.circular(10),
            getTooltipItems: (touchedSpots) {
              if (touchedSpots.isEmpty) return [];
              final idx = touchedSpots.first.x.round();
              final d = (idx >= 0 && idx < days.length) ? days[idx] : null;
              final dateStr = d != null
                  ? DateFormat('dd/MM/yyyy').format(d.date)
                  : '';

              return touchedSpots.map((spot) {
                final isMax = spot.barIndex == 0;
                final isMean = spot.barIndex == 1;
                final label = isMax ? 'Màx' : (isMean ? 'Mitj' : 'Mín');
                final col = isMax
                    ? const Color(0xFFFF5252)
                    : (isMean
                          ? const Color(0xFFFFA726)
                          : const Color(0xFF00D4FF));

                return LineTooltipItem(
                  spot.barIndex == 0
                      ? '$dateStr\n$label: ${spot.y.toStringAsFixed(1)} °C'
                      : '$label: ${spot.y.toStringAsFixed(1)} °C',
                  TextStyle(
                    color: col,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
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
              reservedSize: 30,
              getTitlesWidget: (val, meta) => Text(
                '${val.toStringAsFixed(0)}°',
                style: const TextStyle(fontSize: 9, color: Colors.white38),
              ),
            ),
          ),
          bottomTitles: buildHistoricalBottomTitles(
            days,
            isFullscreen: isFullscreen,
            isLandscape: isLandscape,
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: maxSpots,
            isCurved: days.length <= 90,
            curveSmoothness: 0.18,
            color: const Color(0xFFFF5252),
            barWidth: isFullscreen ? (days.length <= 25 ? 3.0 : 2.5) : 1.8,
            isStrokeCapRound: true,
            dotData: buildDotData(const Color(0xFFFF5252)),
          ),
          LineChartBarData(
            spots: meanSpots,
            isCurved: days.length <= 90,
            curveSmoothness: 0.18,
            color: const Color(0xFFFFA726),
            barWidth: isFullscreen ? (days.length <= 25 ? 2.6 : 2.2) : 1.6,
            isStrokeCapRound: true,
            dotData: buildDotData(const Color(0xFFFFA726)),
          ),
          LineChartBarData(
            spots: minSpots,
            isCurved: days.length <= 90,
            curveSmoothness: 0.18,
            color: const Color(0xFF00D4FF),
            barWidth: isFullscreen ? (days.length <= 25 ? 3.0 : 2.5) : 1.8,
            isStrokeCapRound: true,
            dotData: buildDotData(const Color(0xFF00D4FF)),
          ),
        ],
      ),
      duration: days.length <= 90
          ? const Duration(milliseconds: 300)
          : Duration.zero,
      curve: Curves.easeOutCubic,
    );

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: isLandscape ? 4 : 8),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildHistoricalStatPill(
                    'Mitjana',
                    '${avgPeriod.toStringAsFixed(1)} °C',
                    const Color(0xFFFFA726),
                  ),
                  if (maxDay != null)
                    _buildHistoricalStatPill(
                      'Màxima',
                      '${maxT.toStringAsFixed(1)} °C',
                      const Color(0xFFFF5252),
                    ),
                  if (minDay != null)
                    _buildHistoricalStatPill(
                      'Mínima',
                      '${minT.toStringAsFixed(1)} °C',
                      const Color(0xFF00D4FF),
                    ),
                ],
              ),
              if (!isLandscape) ...[
                const SizedBox(height: 5),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildLegendItem('Màxima', const Color(0xFFFF5252)),
                    const SizedBox(width: 12),
                    _buildLegendItem('Mitjana', const Color(0xFFFFA726)),
                    const SizedBox(width: 12),
                    _buildLegendItem('Mínima', const Color(0xFF00D4FF)),
                  ],
                ),
              ],
            ],
          ),
        ),
        Expanded(child: chart),
      ],
    );
  }

  static Widget _buildHistoricalStatPill(
    String title,
    String value,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.30), width: 0.6),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 9,
              color: Colors.white60,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  static Widget _buildLegendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            color: Colors.white.withValues(alpha: 0.7),
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

/// Pinned glass chrome delegate for the station detail morphing sheet header.
class _StationPinnedHeaderDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;

  _StationPinnedHeaderDelegate({required this.child});

  static const double _extent = 84.0;

  @override
  double get minExtent => _extent;

  @override
  double get maxExtent => _extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return SizedBox(height: _extent, width: double.infinity, child: child);
  }

  @override
  bool shouldRebuild(covariant _StationPinnedHeaderDelegate oldDelegate) {
    return oldDelegate.child != child;
  }
}
