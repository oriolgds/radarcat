import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/weather_symbol_helper.dart';
import '../../data/datasources/database/app_database.dart';
import '../../data/datasources/meteocat_municipalities_static_data.dart';
import '../../domain/entities/forecast_entities.dart';
import '../providers/favorites_providers.dart';
import '../providers/forecast_providers.dart';
import '../providers/location_providers.dart';
import '../widgets/apple_weather_components.dart';
import '../widgets/cupertino_glass.dart';

// ─── Semantic Apple Weather Color Tokens ──────────────────────────────────────
const _kAppleBlue   = Color(0xFF007AFF);
const _kAppleSky    = Color(0xFF38BDF8);
const _kAppleYellow = Color(0xFFFFCC00);

/// Authentic Apple Liquid Glass Prediction Screen for RadarCAT.
/// Unifies local municipal forecast (24h hourly + 7-day outlook + 2x2 modular grid + live XEMA)
/// and Catalonia synoptic general prediction (symbols map + active SMP alerts)
/// with seamless Cupertino sliding segmented control.
class MunicipalForecastScreen extends ConsumerStatefulWidget {
  final String? municipalityCode;
  final String? municipalityName;
  final String? comarca;
  final double? lat;
  final double? lon;
  final int initialTabIndex;

  const MunicipalForecastScreen({
    super.key,
    this.municipalityCode,
    this.municipalityName,
    this.comarca,
    this.lat,
    this.lon,
    this.initialTabIndex = 0,
  });

  @override
  ConsumerState<MunicipalForecastScreen> createState() =>
      _MunicipalForecastScreenState();
}

class _MunicipalForecastScreenState
    extends ConsumerState<MunicipalForecastScreen> {
  late String _activeCode;
  late String _displayName;
  late String? _displayComarca;
  late double _activeLat;
  late double _activeLon;

  late int _selectedTab;
  final MapController _miniMapController = MapController();

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTabIndex;
    _resolveMunicipality();

    // Ensure any virtual keyboard from previous route is dismissed
    FocusManager.instance.primaryFocus?.unfocus();
    SystemChannels.textInput.invokeMethod('TextInput.hide');

    WidgetsBinding.instance.addPostFrameCallback((_) {
      FocusManager.instance.primaryFocus?.unfocus();
      SystemChannels.textInput.invokeMethod('TextInput.hide');
      if (widget.municipalityCode == null &&
          widget.lat == null &&
          widget.municipalityName == null) {
        _detectCurrentLocation();
      }
    });
  }

  @override
  void dispose() {
    _miniMapController.dispose();
    super.dispose();
  }

  Future<void> _detectCurrentLocation() async {
    try {
      Position? pos = ref.read(userPositionStreamProvider).value;
      if (pos == null) {
        final hasPerm = await LocationHelper.hasPermission();
        if (hasPerm) {
          pos = await Geolocator.getLastKnownPosition();
          pos ??= await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              timeLimit: Duration(seconds: 4),
            ),
          );
        }
      }
      if (pos != null && mounted) {
        final nearest = MeteocatMunicipalitiesStaticData.findNearest(
          pos.latitude,
          pos.longitude,
        );
        if (nearest.code != _activeCode) {
          setState(() {
            _activeCode = nearest.code;
            _displayName = nearest.name;
            _displayComarca = nearest.comarcaName;
            _activeLat = nearest.lat;
            _activeLon = nearest.lon;
          });
        }
      }
    } catch (_) {}
  }

  void _resolveMunicipality() {
    if (widget.municipalityCode != null && widget.municipalityCode!.isNotEmpty) {
      _activeCode = widget.municipalityCode!;
      final found = MeteocatMunicipalitiesStaticData.findByCode(_activeCode);
      _displayName = widget.municipalityName ?? found?.name ?? _activeCode;
      _displayComarca = widget.comarca ?? found?.comarcaName;
      _activeLat = found?.lat ?? widget.lat ?? 41.3879;
      _activeLon = found?.lon ?? widget.lon ?? 2.1699;
      return;
    }
    if (widget.lat != null && widget.lon != null) {
      final nearest = MeteocatMunicipalitiesStaticData.findNearest(
        widget.lat!,
        widget.lon!,
      );
      _activeCode = nearest.code;
      _displayName = nearest.name;
      _displayComarca = nearest.comarcaName;
      _activeLat = nearest.lat;
      _activeLon = nearest.lon;
      return;
    }
    if (widget.municipalityName != null) {
      final matches = MeteocatMunicipalitiesStaticData.search(
        widget.municipalityName!,
        limit: 1,
      );
      if (matches.isNotEmpty) {
        _activeCode = matches.first.code;
        _displayName = matches.first.name;
        _displayComarca = matches.first.comarcaName;
        _activeLat = matches.first.lat;
        _activeLon = matches.first.lon;
        return;
      }
    }
    // Default fallback: Barcelona
    _activeCode = '080193';
    _displayName = 'Barcelona';
    _displayComarca = 'Barcelonès';
    _activeLat = 41.3879;
    _activeLon = 2.1699;
  }

  void _switchMunicipality(MeteocatMunicipality mun) {
    setState(() {
      _activeCode = mun.code;
      _displayName = mun.name;
      _displayComarca = mun.comarcaName;
      _activeLat = mun.lat;
      _activeLon = mun.lon;
      _selectedTab = 0; // jump back to municipal tab
    });
  }

  void _openCityManagerSheet() {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (sheetCtx) => AppleCityManagerSheet(
        currentCode: _activeCode,
        currentName: _displayName,
        currentComarca: _displayComarca,
        currentLat: _activeLat,
        currentLon: _activeLon,
        onSelectMunicipality: (mun) {
          Navigator.of(sheetCtx).pop();
          _switchMunicipality(mun);
        },
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ═══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final favList = ref.watch(favoritesStreamProvider).value ?? const [];
    final isFavorited = favList.any((f) {
      final n = f.name.toLowerCase();
      final tgt = _displayName.toLowerCase();
      return n == tgt || f.displayName.toLowerCase().contains(tgt);
    });

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      behavior: HitTestBehavior.translucent,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: Colors.transparent,
        body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF0F1826),
              Color(0xFF0A101A),
              Color(0xFF060B12),
            ],
            stops: [0.0, 0.45, 1.0],
          ),
        ),
        child: Stack(
          children: [
            // ── Main scroll content ─────────────────────────────────────────
            SafeArea(
              bottom: false,
              child: Column(
                children: [
                  // Top Apple Liquid Navigation Bar
                  _buildTopNavigationBar(isFavorited),

                  // Forecast View Content
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      child: _selectedTab == 0
                          ? _buildMunicipalTab()
                          : _buildCatalunyaGeneralTab(),
                    ),
                  ),
                ],
              ),
            ),

            // ── Floating Bottom Mode Switcher Capsule ───────────────────────
            Positioned(
              bottom: MediaQuery.of(context).padding.bottom + 14,
              left: 0,
              right: 0,
              child: Center(
                child: ApplePredictionBottomModeSwitcher(
                  onTapRadar: () => Navigator.of(context).maybePop(),
                  onTapPrediction: () {
                    // Toggle between municipal & Catalunya general if already on prediction
                    setState(() {
                      _selectedTab = _selectedTab == 0 ? 1 : 0;
                    });
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  TOP NAVIGATION BAR
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildTopNavigationBar(bool isFavorited) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      child: Row(
        children: [
          // Back button
          CupertinoGlassIconButton(
            icon: CupertinoIcons.chevron_back,
            tooltip: 'Tornar al Radar',
            size: 40,
            iconSize: 20,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 8),

          // Central Apple Sliding Segmented Control
          Expanded(
            child: CupertinoSlidingPillControl<int>(
              selectedValue: _selectedTab,
              onValueChanged: (tab) {
                HapticFeedback.selectionClick();
                setState(() => _selectedTab = tab);
              },
              options: const [
                CupertinoPillOption<int>(
                  value: 0,
                  label: 'Per municipi',
                  icon: CupertinoIcons.building_2_fill,
                ),
                CupertinoPillOption<int>(
                  value: 1,
                  label: 'Catalunya',
                  icon: CupertinoIcons.map_fill,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Favorite Star Toggle
          CupertinoGlassIconButton(
            icon: isFavorited ? CupertinoIcons.star_fill : CupertinoIcons.star,
            tooltip: isFavorited ? 'Eliminar dels preferits' : 'Desar als preferits',
            size: 40,
            iconSize: 18,
            isActive: isFavorited,
            iconColor: isFavorited ? _kAppleYellow : Colors.white,
            onPressed: () async {
              HapticFeedback.selectionClick();
              final favController = ref.read(favoritesControllerProvider);
              if (isFavorited) {
                final match = favListMatching();
                if (match != null) {
                  await favController.removeFavorite(match.id);
                }
              } else {
                await favController.addFavorite(
                  name: _displayName,
                  displayName: _displayComarca != null
                      ? '$_displayName ($_displayComarca)'
                      : _displayName,
                  latitude: _activeLat,
                  longitude: _activeLon,
                );
              }
            },
          ),
          const SizedBox(width: 6),

          // City List / Search Sheet Button
          CupertinoGlassIconButton(
            icon: CupertinoIcons.list_bullet,
            tooltip: 'Llista de municipis',
            size: 40,
            iconSize: 18,
            onPressed: _openCityManagerSheet,
          ),
        ],
      ),
    );
  }

  FavoriteLocation? favListMatching() {
    final favList = ref.read(favoritesStreamProvider).value ?? const [];
    for (final f in favList) {
      if (f.name.toLowerCase() == _displayName.toLowerCase()) return f;
    }
    return null;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  TAB 0: LOCAL MUNICIPAL FORECAST
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildMunicipalTab() {
    final forecastAsync = ref.watch(municipalForecastProvider(_activeCode));
    final generalAsync = ref.watch(generalForecastProvider);

    // Active SMP alerts for this comarca or general
    final activeAlerts = <SmpAlert>[];
    if (generalAsync.value != null && generalAsync.value!.isNotEmpty) {
      final todayAlerts = generalAsync.value!.first.alerts;
      for (final a in todayAlerts) {
        if (a.isActive) {
          activeAlerts.add(a);
        }
      }
    }

    return forecastAsync.when(
      data: (forecast) => RefreshIndicator(
        color: _kAppleBlue,
        backgroundColor: const Color(0xFF141F30),
        onRefresh: () async {
          return ref.refresh(municipalForecastProvider(_activeCode).future);
        },
        child: _buildMunicipalContent(forecast, activeAlerts),
      ),
      loading: () => const Center(
        child: CupertinoActivityIndicator(
          color: _kAppleBlue,
          radius: 14,
        ),
      ),
      error: (err, _) => _buildErrorCard(
        title: 'No s\'ha pogut carregar la predicció',
        onRetry: () => ref.refresh(municipalForecastProvider(_activeCode)),
      ),
    );
  }

  Widget _buildMunicipalContent(
    MunicipalForecast forecast,
    List<SmpAlert> activeAlerts,
  ) {
    final currentHour = forecast.currentHourForecast;
    final todayDaily =
        forecast.daily.isNotEmpty ? forecast.daily.first : null;

    final currentTemp = currentHour?.temperature ??
        (todayDaily != null ? todayDaily.maxTemp.toDouble() : 20.0);

    final condition = currentHour?.skyCondition ??
        (todayDaily != null
            ? WeatherSymbolHelper.getConditionDescription(todayDaily.skyIconUrl)
            : 'Previsió oficial Meteocat');

    final windSpeed = currentHour?.windSpeedKmH ?? 0.0;
    final feelsLike = WeatherSymbolHelper.calculateFeelsLike(
      currentTemp,
      windSpeed,
      null,
    );

    // Filter future hourly items (strictly next 24 consecutive hours starting from current hour)
    final nowH = DateTime.now().hour;
    final futureHourly = <MunicipalHourlyForecast>[];
    for (final h in forecast.hourly) {
      if (!h.isTomorrow && h.hour < nowH) continue;
      futureHourly.add(h);
      if (futureHourly.length == 24) break;
    }
    final effectiveHourly = futureHourly.isNotEmpty
        ? futureHourly
        : forecast.hourly.take(24).toList();

    return ListView(
      key: const ValueKey('municipal_list'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
      physics: const BouncingScrollPhysics(),
      children: [
        // 1. Severe Weather SMP Warning Banner (if active)
        if (activeAlerts.isNotEmpty) ...[
          AppleSmpWarningBanner(alerts: activeAlerts),
          const SizedBox(height: 10),
        ],

        // 2. Apple Weather Hero Header
        AppleWeatherHeroDisplay(
          locationName: _displayName,
          comarca: _displayComarca,
          currentTemp: currentTemp,
          condition: condition,
          minTemp: todayDaily?.minTemp,
          maxTemp: todayDaily?.maxTemp,
          feelsLike: feelsLike,
          skyCode: currentHour?.skyIconUrl ?? todayDaily?.skyIconUrl,
        ),
        const SizedBox(height: 20),

        // 3. Hourly Forecast Card (Next 24h)
        if (effectiveHourly.isNotEmpty) ...[
          AppleHourlyForecastCard(hourly: effectiveHourly),
          const SizedBox(height: 14),
        ],

        // 4. 7-Day Outlook Card with continuous temperature range bar
        if (forecast.daily.isNotEmpty) ...[
          Apple7DayOutlookCard(
            daily: forecast.daily,
            currentTemp: currentTemp,
          ),
          const SizedBox(height: 14),
        ],

        // 5. Apple 2x2 Weather Modular Metric Grid
        AppleWeatherGrid2x2(
          currentTemp: currentTemp,
          windSpeedKmh: windSpeed,
          windDirectionDegrees: currentHour?.windDirectionDegrees,
          precipitationMm: currentHour?.precipitationMm ??
              (todayDaily?.precipProbability != null && todayDaily!.precipProbability > 0 ? 0.5 : 0.0),
          precipProbability: todayDaily?.precipProbability,
          humidity: null, // live humidity will be displayed in XEMA card
        ),
        const SizedBox(height: 14),

        // 6. Nearest Live XEMA Automatic Weather Station Card
        AppleLiveXemaStationCard(
          lat: _activeLat,
          lon: _activeLon,
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  TAB 1: CATALUNYA GENERAL OUTLOOK & SYMBOLS MAP
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildCatalunyaGeneralTab() {
    final generalAsync = ref.watch(generalForecastProvider);
    final selectedDayIdx = ref.watch(selectedGeneralDayIndexProvider);
    final selectedPeriod = ref.watch(selectedGeneralPeriodProvider);

    return generalAsync.when(
      data: (forecasts) {
        if (forecasts.isEmpty) {
          return const Center(
            child: Text(
              'No hi ha dades de predicció general disponibles.',
              style: TextStyle(color: Colors.white70),
            ),
          );
        }

        final safeDayIdx = selectedDayIdx.clamp(0, forecasts.length - 1);
        final currentDay = forecasts[safeDayIdx];

        return RefreshIndicator(
          color: _kAppleBlue,
          backgroundColor: const Color(0xFF141F30),
          onRefresh: () async => ref.refresh(generalForecastProvider.future),
          child: ListView(
            key: const ValueKey('catalunya_list'),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            physics: const BouncingScrollPhysics(),
            children: [
              // 1. Day Selector Pills
              _buildDaySelector(forecasts, safeDayIdx),
              const SizedBox(height: 14),

              // 2. Active SMP Alerts Banner across Catalonia
              if (currentDay.alerts.isNotEmpty) ...[
                AppleSmpWarningBanner(alerts: currentDay.alerts),
                const SizedBox(height: 10),
              ],

              // 3. Official Symbols Mini-Map of Catalonia
              _buildCataloniaSymbolsMapCard(currentDay, selectedPeriod),
              const SizedBox(height: 14),

              // 4. Official Synoptic Variable Cards
              _buildVariablesCards(currentDay.variables),
              const SizedBox(height: 14),

              // 5. Quick Jump to Key Catalonia Cities
              _buildKeyCitiesSection(),
            ],
          ),
        );
      },
      loading: () => const Center(
        child: CupertinoActivityIndicator(
          color: _kAppleBlue,
          radius: 14,
        ),
      ),
      error: (err, _) => _buildErrorCard(
        title: 'Error en carregar la predicció general',
        onRetry: () => ref.refresh(generalForecastProvider),
      ),
    );
  }

  Widget _buildDaySelector(List<GeneralForecast> forecasts, int selectedIdx) {
    const labels = ['Avui', 'Demà', 'Passat demà'];
    final options = <CupertinoPillOption<int>>[];

    for (var i = 0; i < forecasts.length && i < 3; i++) {
      final f = forecasts[i];
      final dayName = i < labels.length ? labels[i] : DateFormat('dd/MM').format(f.date);
      options.add(
        CupertinoPillOption<int>(
          value: i,
          label: '$dayName (${f.date.day}/${f.date.month})',
          icon: CupertinoIcons.calendar,
        ),
      );
    }

    return CupertinoSlidingPillControl<int>(
      selectedValue: selectedIdx,
      onValueChanged: (idx) {
        HapticFeedback.selectionClick();
        ref.read(selectedGeneralDayIndexProvider.notifier).state = idx;
      },
      options: options,
    );
  }

  Widget _buildCataloniaSymbolsMapCard(GeneralForecast forecast, int periodIdx) {
    final isMati = periodIdx == 0;
    final periodData = isMati ? forecast.morning : forecast.afternoon;
    final skyMarkers = periodData.sky;

    return CupertinoGlassContainer(
      borderRadius: 22,
      blurSigma: 18,
      backgroundColor: const Color(0x2E18253A),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Row: Title and Recenter Button
          Row(
            children: [
              const Icon(CupertinoIcons.map_fill, color: _kAppleSky, size: 16),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Mapa de Símbols de Catalunya',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              CupertinoGlassIconButton(
                size: 32,
                iconSize: 14,
                icon: CupertinoIcons.arrow_counterclockwise,
                tooltip: 'Centrar mapa',
                onPressed: () {
                  HapticFeedback.lightImpact();
                  _miniMapController.fitCamera(
                    CameraFit.bounds(
                      bounds: LatLngBounds(
                        const LatLng(40.48, 0.12),
                        const LatLng(42.90, 3.35),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Prominent Period Sliding Pill Toggle (Matí / Tarda)
          CupertinoSlidingPillControl<int>(
            selectedValue: periodIdx,
            onValueChanged: (newIdx) {
              HapticFeedback.selectionClick();
              ref.read(selectedGeneralPeriodProvider.notifier).state = newIdx;
            },
            options: const [
              CupertinoPillOption<int>(
                value: 0,
                label: 'Matí',
                icon: CupertinoIcons.sun_max_fill,
              ),
              CupertinoPillOption<int>(
                value: 1,
                label: 'Tarda',
                icon: CupertinoIcons.sunset_fill,
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Mini Map
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 290,
              child: FlutterMap(
                mapController: _miniMapController,
                options: MapOptions(
                  initialCameraFit: CameraFit.bounds(
                    bounds: LatLngBounds(
                      const LatLng(40.48, 0.12),
                      const LatLng(42.90, 3.35),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  minZoom: 5.8,
                  maxZoom: 9.5,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
                  ),
                ),
                children: [
                  TileLayer(
                    urlTemplate: AppConstants.cartoLightUrl,
                    subdomains: AppConstants.cartoSubdomains,
                    userAgentPackageName: 'cat.meteo.radarcat',
                  ),
                  MarkerLayer(
                    markers: [
                      for (final pt in skyMarkers)
                        Marker(
                          point: LatLng(pt.lat, pt.lon),
                          width: 32,
                          height: 32,
                          child: Builder(
                            builder: (context) {
                              final visuals = WeatherSymbolHelper.getAppleWeatherVisuals(
                                pt.code,
                                forceNight: false,
                              );
                              return Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xCC0E1724),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.25),
                                    width: 0.8,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Colors.black45,
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: Icon(
                                    visuals.icon,
                                    color: visuals.primaryColor,
                                    size: 18,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodPill(String title, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: active ? _kAppleBlue : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          title,
          style: TextStyle(
            color: active ? Colors.white : Colors.white60,
            fontSize: 11.5,
            fontWeight: active ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildVariablesCards(GeneralForecastVariables vars) {
    final sections = [
      if (vars.skyState != null && vars.skyState!.isNotEmpty)
        (
          title: 'Estat del cel',
          icon: CupertinoIcons.cloud_sun_fill,
          color: _kAppleSky,
          content: vars.skyState!,
        ),
      if (vars.precipitation != null && vars.precipitation!.isNotEmpty)
        (
          title: 'Precipitacions',
          icon: CupertinoIcons.cloud_rain_fill,
          color: _kAppleBlue,
          content: vars.precipitation!,
        ),
      if (vars.temperature != null && vars.temperature!.isNotEmpty)
        (
          title: 'Temperatures',
          icon: CupertinoIcons.thermometer,
          color: const Color(0xFFFF9F0A),
          content: vars.temperature!,
        ),
      if (vars.visibility != null && vars.visibility!.isNotEmpty)
        (
          title: 'Visibilitat',
          icon: CupertinoIcons.eye_fill,
          color: const Color(0xFFA5B4FC),
          content: vars.visibility!,
        ),
      if (vars.wind != null && vars.wind!.isNotEmpty)
        (
          title: 'Vent',
          icon: CupertinoIcons.wind,
          color: const Color(0xFF32D2FE),
          content: vars.wind!,
        ),
    ];

    return Column(
      children: [
        for (final sec in sections) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: CupertinoGlassContainer(
              borderRadius: 20,
              blurSigma: 16,
              backgroundColor: const Color(0x2E18253A),
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: sec.color.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(sec.icon, color: sec.color, size: 15),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        sec.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    sec.content,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.80),
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildKeyCitiesSection() {
    final keyNames = [
      'Barcelona',
      'Girona',
      'Tarragona',
      'Lleida',
      'Vic',
      'Puigcerdà',
      'Manresa',
      'Tortosa',
    ];

    return CupertinoGlassContainer(
      borderRadius: 20,
      blurSigma: 16,
      backgroundColor: const Color(0x2E18253A),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(CupertinoIcons.building_2_fill, color: _kAppleSky, size: 14),
              SizedBox(width: 6),
              Text(
                'Municipis principals',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: keyNames.map((name) {
              return BouncyPressable(
                onTap: () {
                  HapticFeedback.selectionClick();
                  final matches = MeteocatMunicipalitiesStaticData.search(
                    name,
                    limit: 1,
                  );
                  if (matches.isNotEmpty) {
                    _switchMunicipality(matches.first);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: _kAppleBlue.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _kAppleBlue.withValues(alpha: 0.35),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  ERROR STATE CARD
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildErrorCard({
    required String title,
    required VoidCallback onRetry,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              CupertinoIcons.exclamationmark_triangle_fill,
              color: Color(0xFFFF9500),
              size: 40,
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            BouncyPressable(
              onTap: onRetry,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 11),
                decoration: BoxDecoration(
                  color: _kAppleBlue,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: _kAppleBlue.withValues(alpha: 0.45),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Text(
                  'Reintentar',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
