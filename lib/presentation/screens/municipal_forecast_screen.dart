import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_glass_theme.dart';
import '../../core/utils/weather_symbol_helper.dart';
import '../../data/datasources/database/app_database.dart';
import '../../data/datasources/meteocat_municipalities_static_data.dart';
import '../../domain/entities/forecast_entities.dart';
import '../providers/favorites_providers.dart';
import '../providers/forecast_providers.dart';
import '../providers/location_providers.dart';
import '../widgets/apple_weather_components.dart';
import '../widgets/timeline_slider.dart';
import '../widgets/cupertino_glass.dart';
import '../widgets/glass_feedback.dart';
import '../widgets/meteocon_loader.dart';

// ─── Semantic Apple Weather Color Tokens ──────────────────────────────────────
const _kAppleBlue = Color(0xFF007AFF);
const _kAppleSky = Color(0xFF38BDF8);
const _kAppleYellow = Color(0xFFFFCC00);

/// Motion gate shared by every new loop/entrance on this screen: honor the
/// OS reduced-motion setting, and stay static under the test binding so
/// `pumpAndSettle` remains deterministic.
bool get _motionAllowed =>
    !WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations &&
    !WidgetsBinding.instance.runtimeType.toString().contains('Test');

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
  int _tabSwitchDirection = 1;
  String? _tappedKeyCity;
  final MapController _miniMapController = MapController();

  /// Route entrance animation (eased) driving the content fade-in of the
  /// swap transition. Null when the screen is not under a Navigator route.
  CurvedAnimation? _routeEntrance;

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    final entrance = ModalRoute.of(context)?.animation;
    if (entrance == null) {
      _routeEntrance?.dispose();
      _routeEntrance = null;
    } else if (_routeEntrance?.parent != entrance) {
      _routeEntrance?.dispose();
      _routeEntrance = CurvedAnimation(parent: entrance, curve: Curves.easeOut);
    }
  }

  @override
  void dispose() {
    _routeEntrance?.dispose();
    _miniMapController.dispose();
    super.dispose();
  }

  /// Fades [child] with the route's entrance animation. The pinned top
  /// navigation bar (pill control + container) is deliberately NOT wrapped:
  /// it stays fixed in place while the rest of the screen swaps in.
  Widget _fadeWithRouteEntrance(Widget child) {
    final curve = _routeEntrance;
    if (curve == null || !_motionAllowed) return child;
    return FadeTransition(opacity: curve, child: child);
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
    if (widget.municipalityCode != null &&
        widget.municipalityCode!.isNotEmpty) {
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

  void _switchTab(int tab) {
    if (tab == _selectedTab) return;
    setState(() {
      _tabSwitchDirection = tab > _selectedTab ? 1 : -1;
      _selectedTab = tab;
    });
  }

  void _showToast(
    String msg, {
    GlassToastVariant variant = GlassToastVariant.info,
    IconData? icon,
  }) {
    if (!mounted) return;
    GlassToast.show(context, message: msg, variant: variant, icon: icon);
  }

  void _openCityManagerSheet() {
    AppGlassTheme.hapticSelect();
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

    final page = GestureDetector(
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
              colors: [Color(0xFF0F1826), Color(0xFF0A101A), Color(0xFF060B12)],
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
                    // Top Apple Liquid Navigation Bar — pinned chrome: never
                    // wrapped in the route entrance fade, so the pill control
                    // and its container stay fixed in place while the screen
                    // swaps in behind them.
                    _buildTopNavigationBar(isFavorited),

                    // Forecast View Content — fades in with the route entrance.
                    Expanded(
                      child: _fadeWithRouteEntrance(
                        AnimatedSwitcher(
                          duration: _motionAllowed
                              ? const Duration(milliseconds: 320)
                              : Duration.zero,
                          switchInCurve: AppGlassTheme.spring,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) {
                            // Directional slide synced to the pill travel: the
                            // incoming tab slides in from the travel side while
                            // the outgoing one fades out the opposite way.
                            final incoming =
                                child.key == ValueKey<int>(_selectedTab);
                            return FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: incoming
                                      ? Offset(_tabSwitchDirection * 0.05, 0)
                                      : Offset(-_tabSwitchDirection * 0.02, 0),
                                  end: Offset.zero,
                                ).animate(animation),
                                child: child,
                              ),
                            );
                          },
                          child: KeyedSubtree(
                            key: ValueKey<int>(_selectedTab),
                            child: _selectedTab == 0
                                ? _buildMunicipalTab()
                                : _buildCatalunyaGeneralTab(),
                          ),
                        ),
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
                  child: _fadeWithRouteEntrance(
                    RadarPredictionSwitcher(
                      isPredictionActive: true,
                      onTapRadar: () => Navigator.of(context).maybePop(),
                      onTapPrediction: () =>
                          _switchTab(_selectedTab == 0 ? 1 : 0),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // Swap entrance (LiquidSwapPageRoute applies no route-level transform):
    // the pinned pill bar covers the previous screen in place from the first
    // frame while only the content fades in above. On pop the whole page
    // fades out as one, revealing the frozen previous screen beneath.
    final entrance = ModalRoute.of(context)?.animation;
    if (entrance == null || !_motionAllowed) return page;
    return AnimatedBuilder(
      animation: entrance,
      child: page,
      builder: (context, child) => entrance.status == AnimationStatus.reverse
          ? FadeTransition(opacity: entrance, child: child)
          : child!,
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
              onValueChanged: _switchTab,
              options: const [
                CupertinoPillOption<int>(
                  value: 0,
                  label: 'Per municipi',
                  icon: CupertinoIcons.location_fill,
                  iconSize: 15,
                ),
                CupertinoPillOption<int>(
                  value: 1,
                  label: 'Catalunya',
                  icon: CupertinoIcons.map_fill,
                  iconSize: 15,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Favorite Star Toggle (adds burst 1.0→1.28→1.0 spring 360 ms)
          _StarBurstButton(
            isFavorited: isFavorited,
            onRemove: () async {
              final match = favListMatching();
              if (match != null) {
                await ref
                    .read(favoritesControllerProvider)
                    .removeFavorite(match.id);
              }
            },
            onAdd: () async {
              await ref
                  .read(favoritesControllerProvider)
                  .addFavorite(
                    name: _displayName,
                    displayName: _displayComarca != null
                        ? '$_displayName ($_displayComarca)'
                        : _displayName,
                    latitude: _activeLat,
                    longitude: _activeLon,
                  );
              AppGlassTheme.hapticImpact();
              _showToast(
                'Afegit "$_displayName" als preferits',
                icon: CupertinoIcons.star_fill,
              );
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

    return AnimatedSwitcher(
      duration: _motionAllowed
          ? const Duration(milliseconds: 300)
          : Duration.zero,
      switchInCurve: AppGlassTheme.spring,
      switchOutCurve: Curves.easeInCubic,
      child: forecastAsync.when(
        data: (forecast) => KeyedSubtree(
          key: const ValueKey('muni-data'),
          child: _buildMunicipalContent(forecast, activeAlerts),
        ),
        loading: () => const KeyedSubtree(
          key: ValueKey('muni-loading'),
          child: _ForecastLoader(),
        ),
        error: (err, _) => KeyedSubtree(
          key: const ValueKey('muni-error'),
          child: _MuniErrorCard(
            title: "No s'ha pogut carregar la predicció",
            onRetry: () async =>
                ref.refresh(municipalForecastProvider(_activeCode).future),
          ),
        ),
      ),
    );
  }

  Widget _buildMunicipalContent(
    MunicipalForecast forecast,
    List<SmpAlert> activeAlerts,
  ) {
    final currentHour = forecast.currentHourForecast;
    final todayDaily = forecast.daily.isNotEmpty ? forecast.daily.first : null;

    final currentTemp =
        currentHour?.temperature ??
        (todayDaily != null ? todayDaily.maxTemp.toDouble() : 20.0);

    final condition =
        currentHour?.skyCondition ??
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

    // V4: pull-to-refresh via CupertinoSliverRefreshControl inside a
    // CustomScrollView (no Material RefreshIndicator spinners).
    return CustomScrollView(
      key: const PageStorageKey('municipal_list'),
      physics: const BouncingScrollPhysics(),
      slivers: [
        CupertinoSliverRefreshControl(
          onRefresh: () {
            AppGlassTheme.hapticSelect();
            return ref.refresh(municipalForecastProvider(_activeCode).future);
          },
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              // 1. Severe Weather SMP Warning Banner (if active)
              if (activeAlerts.isNotEmpty) ...[
                AppleSmpWarningBanner(alerts: activeAlerts),
                const SizedBox(height: 10),
              ],

              // 2. Apple Weather Hero Header — fades + slides up ~6 px on
              //    municipality switch (keyed on code); temperature counts up
              //    over 450 ms.
              AnimatedSwitcher(
                duration: _motionAllowed
                    ? const Duration(milliseconds: 300)
                    : Duration.zero,
                switchInCurve: AppGlassTheme.spring,
                switchOutCurve: Curves.easeOut,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.04),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: _TempCountUp(
                  key: ValueKey('hero-$_activeCode'),
                  target: currentTemp,
                  builder: (t) => AppleWeatherHeroDisplay(
                    locationName: _displayName,
                    comarca: _displayComarca,
                    currentTemp: t,
                    condition: condition,
                    minTemp: todayDaily?.minTemp,
                    maxTemp: todayDaily?.maxTemp,
                    feelsLike: feelsLike,
                    skyCode: currentHour?.skyIconUrl ?? todayDaily?.skyIconUrl,
                  ),
                ),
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
                precipitationMm:
                    currentHour?.precipitationMm ??
                    (todayDaily?.precipProbability != null &&
                            todayDaily!.precipProbability > 0
                        ? 0.5
                        : 0.0),
                precipProbability: todayDaily?.precipProbability,
                humidity: null, // live humidity will be displayed in XEMA card
              ),
              const SizedBox(height: 14),

              // 6. Nearest Live XEMA Automatic Weather Station Card
              AppleLiveXemaStationCard(lat: _activeLat, lon: _activeLon),
            ]),
          ),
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

    return AnimatedSwitcher(
      duration: _motionAllowed
          ? const Duration(milliseconds: 300)
          : Duration.zero,
      switchInCurve: AppGlassTheme.spring,
      switchOutCurve: Curves.easeInCubic,
      child: generalAsync.when(
        data: (forecasts) {
          if (forecasts.isEmpty) {
            return const KeyedSubtree(
              key: ValueKey('cat-empty'),
              child: _GeneralEmptyCard(),
            );
          }

          final safeDayIdx = selectedDayIdx.clamp(0, forecasts.length - 1);
          final currentDay = forecasts[safeDayIdx];

          return KeyedSubtree(
            key: const ValueKey('cat-data'),
            child: CustomScrollView(
              key: const PageStorageKey('catalunya_list'),
              physics: const BouncingScrollPhysics(),
              slivers: [
                CupertinoSliverRefreshControl(
                  onRefresh: () {
                    AppGlassTheme.hapticSelect();
                    return ref.refresh(generalForecastProvider.future);
                  },
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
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
                    ]),
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const KeyedSubtree(
          key: ValueKey('cat-loading'),
          child: _ForecastLoader(),
        ),
        error: (err, _) => KeyedSubtree(
          key: const ValueKey('cat-error'),
          child: _MuniErrorCard(
            title: 'Error en carregar la predicció general',
            onRetry: () async => ref.refresh(generalForecastProvider.future),
          ),
        ),
      ),
    );
  }

  Widget _buildDaySelector(List<GeneralForecast> forecasts, int selectedIdx) {
    const labels = ['Avui', 'Demà', 'Passat demà'];
    final options = <CupertinoPillOption<int>>[];

    for (var i = 0; i < forecasts.length && i < 3; i++) {
      final f = forecasts[i];
      final dayName = i < labels.length
          ? labels[i]
          : DateFormat('dd/MM').format(f.date);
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
        ref.read(selectedGeneralDayIndexProvider.notifier).state = idx;
      },
      options: options,
    );
  }

  Widget _buildCataloniaSymbolsMapCard(
    GeneralForecast forecast,
    int periodIdx,
  ) {
    final isMati = periodIdx == 0;
    final periodData = isMati ? forecast.morning : forecast.afternoon;
    final skyMarkers = periodData.sky;

    // enableBlur: false — the live map inside must never sit under another
    // BackdropFilter (no nested blurs); a stronger opaque-ish tint + rim
    // carries the crystal look instead.
    return CupertinoGlassContainer(
      borderRadius: 22,
      enableBlur: false,
      backgroundColor: const Color(0x3C18253A),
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
                  // CupertinoGlassIconButton already fires its own tap
                  // haptic — do not add another one here.
                  CameraFlyTo.animateToBounds(
                    mapController: _miniMapController,
                    bounds: LatLngBounds(
                      const LatLng(40.48, 0.12),
                      const LatLng(42.90, 3.35),
                    ),
                    maxZoom: 9.5,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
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

          // Mini Map (isolated in a RepaintBoundary: tile/marker repaints
          // must not invalidate the rest of the sheet)
          RepaintBoundary(
            child: ClipRRect(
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
                    onMapEvent: (event) {
                      // Kill any running camera flight the instant the user
                      // grabs the map (controller-driven moves keep flying).
                      if (event.source != MapEventSource.mapController) {
                        CameraFlyTo.cancel();
                      }
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: AppConstants.cartoLightUrl,
                      subdomains: AppConstants.cartoSubdomains,
                      userAgentPackageName: 'cat.meteo.radarcat',
                    ),
                    MarkerLayer(
                      markers: [
                        for (var i = 0; i < skyMarkers.length; i++)
                          Marker(
                            point: LatLng(skyMarkers[i].lat, skyMarkers[i].lon),
                            width: 32,
                            height: 32,
                            child: _MapMarkerEntrance(
                              index: i,
                              child: Container(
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
                                  child: AppleWeatherIcon(
                                    code: skyMarkers[i].code,
                                    size: 20,
                                  ),
                                ),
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
        ],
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
              enableBlur: false,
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
      enableBlur: false,
      backgroundColor: const Color(0x2E18253A),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(CupertinoIcons.location_fill, color: _kAppleSky, size: 14),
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
              final glowing = _tappedKeyCity == name;
              return BouncyPressable(
                onTap: () {
                  AppGlassTheme.hapticSelect();
                  setState(() => _tappedKeyCity = name);
                  Future<void>.delayed(const Duration(milliseconds: 600), () {
                    if (mounted && _tappedKeyCity == name) {
                      setState(() => _tappedKeyCity = null);
                    }
                  });
                  final matches = MeteocatMunicipalitiesStaticData.search(
                    name,
                    limit: 1,
                  );
                  if (matches.isNotEmpty) {
                    _switchMunicipality(matches.first);
                  }
                },
                child: AnimatedContainer(
                  duration: _motionAllowed
                      ? const Duration(milliseconds: 280)
                      : Duration.zero,
                  curve: AppGlassTheme.spring,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: _kAppleBlue.withValues(alpha: glowing ? 0.28 : 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _kAppleBlue.withValues(
                        alpha: glowing ? 0.70 : 0.35,
                      ),
                      width: 0.8,
                    ),
                    boxShadow: glowing
                        ? [
                            BoxShadow(
                              color: _kAppleBlue.withValues(alpha: 0.45),
                              blurRadius: 12,
                              spreadRadius: 1,
                            ),
                          ]
                        : const [],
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
  //  ERROR STATE → _MuniErrorCard (see bottom of file)
  // ═══════════════════════════════════════════════════════════════════════════
}

// ─── Screen-local micro-widgets (municipal screen) ───────────────────────────

/// Favorite star toggle: burst 1.0→1.28→1.0 spring (360 ms) + white→yellow
/// color tween when a favorite lands. The button's built-in BouncyPressable
/// owns tap haptics; the add flow fires the single medium impact itself.
class _StarBurstButton extends StatefulWidget {
  final bool isFavorited;
  final Future<void> Function() onAdd;
  final Future<void> Function() onRemove;

  const _StarBurstButton({
    required this.isFavorited,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  State<_StarBurstButton> createState() => _StarBurstButtonState();
}

class _StarBurstButtonState extends State<_StarBurstButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _burst;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _burst = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
  }

  @override
  void didUpdateWidget(covariant _StarBurstButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isFavorited && !oldWidget.isFavorited) {
      if (_motionAllowed) _burst.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _burst.dispose();
    super.dispose();
  }

  Future<void> _handleToggle() async {
    if (_busy) return;
    _busy = true;
    try {
      if (widget.isFavorited) {
        await widget.onRemove();
      } else {
        await widget.onAdd();
      }
    } catch (_) {
      if (mounted) {
        // GlassToast(error) fires its own error haptic — no extra one here.
        GlassToast.show(
          context,
          message: "No s'ha pogut actualitzar els preferits",
          variant: GlassToastVariant.error,
        );
      }
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _burst,
        builder: (context, _) {
          final t = _burst.value;
          final scale = 1.0 + 0.28 * math.sin(math.pi * t);
          final Color color;
          if (widget.isFavorited && t > 0 && t < 1) {
            color = Color.lerp(
              Colors.white,
              _kAppleYellow,
              math.min(1.0, t * 2),
            )!;
          } else {
            color = widget.isFavorited ? _kAppleYellow : Colors.white;
          }
          return Transform.scale(
            scale: _motionAllowed ? scale : 1.0,
            child: CupertinoGlassIconButton(
              icon: widget.isFavorited
                  ? CupertinoIcons.star_fill
                  : CupertinoIcons.star,
              tooltip: widget.isFavorited
                  ? 'Eliminar dels preferits'
                  : 'Desar als preferits',
              size: 40,
              iconSize: 18,
              isActive: widget.isFavorited,
              iconColor: color,
              onPressed: _handleToggle,
            ),
          );
        },
      ),
    );
  }
}

/// Temperature count-up (450 ms easeOutCubic). First mount lands directly on
/// the target; subsequent target changes (same municipality) count from the
/// current displayed value.
class _TempCountUp extends StatelessWidget {
  final double target;
  final Widget Function(double animatedTemp) builder;

  const _TempCountUp({super.key, required this.target, required this.builder});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: target, end: target),
      duration: _motionAllowed
          ? const Duration(milliseconds: 450)
          : Duration.zero,
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => builder(value),
    );
  }
}

/// Loading state: hero-shaped crystal skeleton with an 1,100 ms breathing
/// tint, faded in over 300 ms. Replaces the bare activity indicators (V7).
class _ForecastLoader extends StatefulWidget {
  const _ForecastLoader();

  @override
  State<_ForecastLoader> createState() => _ForecastLoaderState();
}

class _ForecastLoaderState extends State<_ForecastLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breathe;

  @override
  void initState() {
    super.initState();
    _breathe = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    if (_motionAllowed) {
      _breathe.repeat(reverse: true);
    } else {
      _breathe.value = 0.5;
    }
  }

  @override
  void dispose() {
    _breathe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: _motionAllowed
          ? const Duration(milliseconds: 300)
          : Duration.zero,
      curve: Curves.easeOut,
      builder: (context, fadeIn, child) =>
          Opacity(opacity: fadeIn, child: child),
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _breathe,
          builder: (context, _) {
            final b = _breathe.value;
            final glowAlpha = 0.10 + 0.08 * b;
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Crystal lens: breathing ambient glow behind a random
                  // animated Meteocons glyph (exclusive rotation per load).
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 148,
                        height: 148,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              _kAppleBlue.withValues(alpha: glowAlpha),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                      Container(
                        width: 132,
                        height: 132,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0x26182438),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                            width: 1,
                          ),
                        ),
                        child: const Center(child: MeteoconLoader(size: 84)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const LiquidProgressRing(
                    size: 18,
                    strokeWidth: 2,
                    color: _kAppleBlue,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Carregant la predicció...',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.45),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.1,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Error card: glass chip, medium-impact haptic + ±6 px ×3 icon shake
/// (300 ms, damped) on appear, and "Reintentar" label↔ring swap while
/// refetching.
class _MuniErrorCard extends StatefulWidget {
  final String title;
  final Future<void> Function() onRetry;

  const _MuniErrorCard({required this.title, required this.onRetry});

  @override
  State<_MuniErrorCard> createState() => _MuniErrorCardState();
}

class _MuniErrorCardState extends State<_MuniErrorCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shake;
  bool _isRetrying = false;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    AppGlassTheme.hapticImpact();
    if (_motionAllowed) _shake.forward(from: 0);
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  Future<void> _handleRetry() async {
    if (_isRetrying) return;
    setState(() => _isRetrying = true);
    try {
      await widget.onRetry();
    } catch (_) {
      // Still failing: the card stays; no stacked haptic here.
    }
    if (mounted) setState(() => _isRetrying = false);
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: CupertinoGlassContainer(
          borderRadius: 24,
          enableBlur: false,
          backgroundColor: const Color(0x3C18253A),
          borderColor: Colors.white.withValues(alpha: 0.16),
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _shake,
                  builder: (context, child) {
                    final t = _shake.value;
                    final dx = _motionAllowed
                        ? 6 * math.sin(3 * 2 * math.pi * t) * (1 - t)
                        : 0.0;
                    return Transform.translate(
                      offset: Offset(dx, 0),
                      child: child,
                    );
                  },
                  child: const Icon(
                    CupertinoIcons.exclamationmark_triangle_fill,
                    color: Color(0xFFFF9500),
                    size: 40,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                widget.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              BouncyPressable(
                enableHaptic: false,
                onTap: _handleRetry,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 11,
                  ),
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
                  child: SizedBox(
                    height: 18,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: _isRetrying
                          ? const LiquidProgressRing(
                              key: ValueKey('muni-retry-busy'),
                              size: 14,
                              strokeWidth: 2,
                              color: Colors.white,
                            )
                          : const Text(
                              key: ValueKey('muni-retry-idle'),
                              'Reintentar',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// General-tab empty state as a crystal card instead of a bare Text.
class _GeneralEmptyCard extends StatelessWidget {
  const _GeneralEmptyCard();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: CupertinoGlassContainer(
          borderRadius: 24,
          enableBlur: false,
          backgroundColor: const Color(0x3C18253A),
          borderColor: Colors.white.withValues(alpha: 0.14),
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 28),
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(CupertinoIcons.map, color: _kAppleSky, size: 36),
              SizedBox(height: 14),
              Text(
                'No hi ha dades de predicció general disponibles.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Symbols-map markers pop in 0.4→1.0 (300 ms easeOutBack), staggered 25 ms
/// per marker (cap 240 ms). Instant under reduced motion / test binding.
class _MapMarkerEntrance extends StatefulWidget {
  final int index;
  final Widget child;

  const _MapMarkerEntrance({required this.index, required this.child});

  @override
  State<_MapMarkerEntrance> createState() => _MapMarkerEntranceState();
}

class _MapMarkerEntranceState extends State<_MapMarkerEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    if (!_motionAllowed) {
      _controller.value = 1.0;
      return;
    }
    final delay = Duration(milliseconds: math.min(widget.index * 25, 240));
    if (delay == Duration.zero) {
      _controller.forward();
    } else {
      Future<void>.delayed(delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeOutBack.transform(_controller.value);
        return Transform.scale(scale: 0.4 + 0.6 * t, child: child);
      },
      child: widget.child,
    );
  }
}
