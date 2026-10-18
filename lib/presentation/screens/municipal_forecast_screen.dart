import 'dart:math';
import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/utils/geo_math.dart';
import '../../core/utils/weather_symbol_helper.dart';
import '../../data/datasources/meteocat_municipalities_static_data.dart';
import '../../domain/entities/forecast_entities.dart';
import 'package:geolocator/geolocator.dart';
import '../providers/favorites_providers.dart';
import '../providers/forecast_providers.dart';
import '../providers/location_providers.dart';
import '../providers/xema_providers.dart';
import '../widgets/cupertino_glass.dart';
import 'station_detail_screen.dart';

// ─── Accent colour tokens ─────────────────────────────────────────────────────
const _kBlue   = Color(0xFF007AFF);
const _kCyan   = Color(0xFF32D2FE);
const _kAmber  = Color(0xFFFFCC00);
const _kBg0    = Color(0xFF0E1520);
const _kBg1    = Color(0xFF131D2E);
const _kGlass  = Color(0x2814203A);
const _kRim    = Color(0x55FFFFFF);

/// Screen displaying comprehensive municipal weather prediction, fast favourites
/// switching, and live XEMA station linkage.  Adheres to Apple Liquid Crystal UI.
class MunicipalForecastScreen extends ConsumerStatefulWidget {
  final String? municipalityCode;
  final String? municipalityName;
  final String? comarca;
  final double? lat;
  final double? lon;

  const MunicipalForecastScreen({
    super.key,
    this.municipalityCode,
    this.municipalityName,
    this.comarca,
    this.lat,
    this.lon,
  });

  @override
  ConsumerState<MunicipalForecastScreen> createState() =>
      _MunicipalForecastScreenState();
}

class _MunicipalForecastScreenState
    extends ConsumerState<MunicipalForecastScreen>
    with SingleTickerProviderStateMixin {
  late String _activeCode;
  late String _displayName;
  late String? _displayComarca;
  late double _activeLat;
  late double _activeLon;

  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  List<MeteocatMunicipality> _searchResults = [];

  late final AnimationController _searchAnim;
  late final Animation<double> _searchFade;

  @override
  void initState() {
    super.initState();
    _resolveMunicipality();
    _searchAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _searchFade = CurvedAnimation(parent: _searchAnim, curve: Curves.easeOut);

    if (widget.municipalityCode == null &&
        widget.lat == null &&
        widget.municipalityName == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _detectCurrentLocation();
      });
    }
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
              timeLimit: Duration(seconds: 3),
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
        widget.lat!, widget.lon!,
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
        widget.municipalityName!, limit: 1,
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
    final userPos = ref.read(userPositionStreamProvider).value;
    if (userPos != null) {
      final nearest = MeteocatMunicipalitiesStaticData.findNearest(
        userPos.latitude, userPos.longitude,
      );
      _activeCode = nearest.code;
      _displayName = nearest.name;
      _displayComarca = nearest.comarcaName;
      _activeLat = nearest.lat;
      _activeLon = nearest.lon;
      return;
    }
    _activeCode = '080193';
    _displayName = 'Barcelona';
    _displayComarca = 'Barcelonès';
    _activeLat = 41.3879;
    _activeLon = 2.1699;
  }

  void _switchMunicipality(MeteocatMunicipality mun) {
    HapticFeedback.selectionClick();
    setState(() {
      _activeCode = mun.code;
      _displayName = mun.name;
      _displayComarca = mun.comarcaName;
      _activeLat = mun.lat;
      _activeLon = mun.lon;
      _isSearching = false;
      _searchController.clear();
      _searchResults = [];
    });
    _searchAnim.reverse();
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      if (!_isSearching) {
        _searchController.clear();
        _searchResults = [];
        _searchAnim.reverse();
      } else {
        _searchAnim.forward();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchAnim.dispose();
    super.dispose();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  ROOT BUILD
  // ═══════════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final forecastAsync = ref.watch(municipalForecastProvider(_activeCode));
    final favoritesAsync = ref.watch(favoritesStreamProvider);
    final favList = favoritesAsync.value ?? const [];

    final isFavorited = favList.any((f) {
      final n   = f.name.toLowerCase();
      final dn  = f.displayName.toLowerCase();
      final tgt = _displayName.toLowerCase();
      return n == tgt || dn.contains(tgt) || tgt.contains(dn);
    });

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF101826), _kBg0, Color(0xFF090F1A)],
            stops: [0.0, 0.5, 1.0],
          ),
        ),
        child: Stack(
          children: [
            // ── Main content ──────────────────────────────────────────────
            SafeArea(
              bottom: false,
              child: Column(
                children: [
                  _buildNavBar(isFavorited),
                  // Search panel (animated)
                  FadeTransition(
                    opacity: _searchFade,
                    child: SizeTransition(
                      sizeFactor: _searchFade,
                      child: _buildSearchPanel(),
                    ),
                  ),
                  // Forecast body
                  Expanded(
                    child: forecastAsync.when(
                      data: (fc) => _buildContent(fc),
                      loading: () => const Center(
                        child: CupertinoActivityIndicator(
                          color: _kBlue, radius: 14,
                        ),
                      ),
                      error: (err, _) => _buildErrorState(),
                    ),
                  ),
                ],
              ),
            ),
            // ── Floating bottom mode pill ─────────────────────────────────
            if (!_isSearching)
              Positioned(
                bottom: MediaQuery.of(context).padding.bottom + 14,
                left: 0, right: 0,
                child: Center(child: _buildModeSwitcher()),
              ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  NAV BAR
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildNavBar(bool isFavorited) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: [
          // Back button
          _CircleIconBtn(
            icon: CupertinoIcons.chevron_back,
            onTap: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 12),
          // Title
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _displayName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                    height: 1.1,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (_displayComarca != null)
                  Text(
                    _displayComarca!,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.45),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Star button: opens favorites selector modal
          _CircleIconBtn(
            icon: isFavorited ? CupertinoIcons.star_fill : CupertinoIcons.star,
            iconColor: isFavorited ? _kAmber : Colors.white70,
            tintColor: isFavorited ? const Color(0x35FFCC00) : null,
            rimColor: isFavorited ? const Color(0xAAFFCC00) : null,
            onTap: _showFavoritesModal,
          ),
          const SizedBox(width: 8),
          // Search button
          _CircleIconBtn(
            icon: _isSearching ? CupertinoIcons.xmark : CupertinoIcons.search,
            tintColor: _isSearching ? _kBlue.withValues(alpha: 0.3) : null,
            rimColor: _isSearching ? _kBlue.withValues(alpha: 0.7) : null,
            onTap: _toggleSearch,
          ),
        ],
      ),
    );
  }

  void _showFavoritesModal() {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (sheetContext) => _FavoritesModalSheet(
        currentCode: _activeCode,
        currentName: _displayName,
        currentComarca: _displayComarca,
        currentLat: _activeLat,
        currentLon: _activeLon,
        onSelectMunicipality: (mun) {
          Navigator.of(sheetContext).pop();
          _switchMunicipality(mun);
        },
        onOpenSearch: () {
          Navigator.of(sheetContext).pop();
          if (!_isSearching) {
            _toggleSearch();
          }
        },
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  SEARCH PANEL
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildSearchPanel() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Column(
        children: [
          // Search field
          CupertinoGlassContainer(
            height: 46,
            borderRadius: 16,
            blurSigma: 14,
            backgroundColor: const Color(0x50152030),
            child: Row(
              children: [
                const SizedBox(width: 14),
                const Icon(CupertinoIcons.search, color: Colors.white38, size: 17),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    autofocus: true,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                    cursorColor: _kBlue,
                    decoration: const InputDecoration(
                      hintText: 'Cerca un municipi…',
                      hintStyle: TextStyle(color: Colors.white30, fontSize: 14.5),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                    onChanged: (val) {
                      setState(() {
                        _searchResults = val.isEmpty
                            ? []
                            : MeteocatMunicipalitiesStaticData.search(val);
                      });
                    },
                  ),
                ),
                if (_searchController.text.isNotEmpty)
                  GestureDetector(
                    onTap: () => setState(() {
                      _searchController.clear();
                      _searchResults = [];
                    }),
                    child: const Padding(
                      padding: EdgeInsets.only(right: 12),
                      child: Icon(CupertinoIcons.clear_circled_solid,
                          color: Colors.white24, size: 18),
                    ),
                  ),
              ],
            ),
          ),
          // Results
          if (_searchResults.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 5),
              constraints: const BoxConstraints(maxHeight: 240),
              decoration: BoxDecoration(
                color: const Color(0xF0101820),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withValues(alpha: 0.14), width: 0.8),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: 20, offset: const Offset(0, 6)),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  shrinkWrap: true,
                  physics: const BouncingScrollPhysics(),
                  itemCount: _searchResults.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 0.5, thickness: 0.5,
                    color: Colors.white.withValues(alpha: 0.07),
                    indent: 50,
                  ),
                  itemBuilder: (context, idx) {
                    final mun = _searchResults[idx];
                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => _switchMunicipality(mun),
                        highlightColor: Colors.white.withValues(alpha: 0.05),
                        splashColor: Colors.transparent,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                          child: Row(
                            children: [
                              Container(
                                width: 30, height: 30,
                                decoration: BoxDecoration(
                                  color: _kBlue.withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(CupertinoIcons.building_2_fill,
                                    color: _kBlue, size: 14),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      mun.name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      mun.comarcaName,
                                      style: const TextStyle(
                                          color: Colors.white38, fontSize: 11.5),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(CupertinoIcons.chevron_right,
                                  color: Colors.white24, size: 13),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  ERROR STATE
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(CupertinoIcons.exclamationmark_triangle_fill,
                color: Color(0xFFFF9500), size: 42),
            const SizedBox(height: 14),
            Text(
              'No s\'ha pogut carregar la predicció de $_displayName',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            BouncyPressable(
              onTap: () => ref.refresh(municipalForecastProvider(_activeCode)),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 11),
                decoration: BoxDecoration(
                  color: _kBlue,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  'Reintentar',
                  style: TextStyle(
                    color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  MAIN CONTENT
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildContent(MunicipalForecast forecast) {
    final currentHour = forecast.currentHourForecast;
    final currentTemp = currentHour?.temperature ??
        (forecast.daily.isNotEmpty
            ? forecast.daily.first.maxTemp.toDouble()
            : 20.0);
    final todayDaily =
        forecast.daily.isNotEmpty ? forecast.daily.first : null;

    final nearest = GeoMath.findNearestStation(LatLng(_activeLat, _activeLon));
    final stationDetailsAsync = nearest != null
        ? ref.watch(xemaStationDetailsProvider(nearest.station.code))
        : null;
    final stationDetails = stationDetailsAsync?.value;
    final lastPeriod = stationDetails?.periods.isNotEmpty == true
        ? stationDetails!.periods.last
        : null;
    final liveHumidity =
        lastPeriod?.humidity ?? stationDetails?.summary.avgHumidity;

    final nowH = DateTime.now().hour;
    final futureHourly = forecast.hourly.where((h) {
      return h.isTomorrow ? true : h.hour >= nowH;
    }).toList();
    final effectiveHourly =
        futureHourly.isNotEmpty ? futureHourly : forecast.hourly;

    return RefreshIndicator(
      color: _kBlue,
      backgroundColor: _kBg1,
      onRefresh: () =>
          ref.refresh(municipalForecastProvider(_activeCode).future),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
        physics: const BouncingScrollPhysics(),
        children: [
          _buildHeroCard(
            currentHour,
            currentTemp,
            todayDaily,
            humidity: liveHumidity,
          ),
          const SizedBox(height: 12),
          if (effectiveHourly.isNotEmpty) ...[
            _buildHourlyScroller(effectiveHourly),
            const SizedBox(height: 12),
          ],
          _buildNearestStationCard(),
          const SizedBox(height: 12),
          if (forecast.daily.isNotEmpty) ...[
            _buildWeekOutlook(forecast.daily),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  static String _degreesToCardinal(int degrees) {
    const directions = ['N', 'NE', 'E', 'SE', 'S', 'SO', 'O', 'NO'];
    final index = ((degrees + 22.5) % 360 ~/ 45);
    return directions[index];
  }

  static double _calculateFeelsLike(double tempC, double windKmh, double? humidity) {
    if (tempC <= 10.0 && windKmh >= 4.8) {
      final v016 = pow(windKmh, 0.16);
      return 13.12 + 0.6215 * tempC - 11.37 * v016 + 0.3965 * tempC * v016;
    } else if (tempC >= 20.0 && humidity != null) {
      final h = humidity / 100.0;
      final e = 6.105 * exp((17.27 * tempC) / (237.7 + tempC)) * h;
      return tempC + 0.33 * e - 0.70 * (windKmh / 3.6) - 4.0;
    }
    return tempC - (windKmh > 10.0 ? (windKmh - 10.0) * 0.08 : 0.0);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  HERO CARD
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildHeroCard(
    MunicipalHourlyForecast? h,
    double temp,
    MunicipalDailyForecast? today, {
    double? humidity,
  }) {
    final iconUrl = h?.skyIconUrl ?? today?.skyIconUrl;
    final condition = h?.skyCondition ??
        (today != null
            ? 'Màx. ${today.maxTemp}° · Mín. ${today.minTemp}°'
            : 'Previsió oficial Meteocat');

    final windSpeed = h?.windSpeedKmH ?? 0.0;
    final feelsLike = _calculateFeelsLike(temp, windSpeed, humidity);
    final windDirection = h?.windDirectionDegrees != null
        ? ' ${_degreesToCardinal(h!.windDirectionDegrees!)}'
        : '';
    final windLabel = 'Vent$windDirection';
    final windValue = '${windSpeed.round()} km/h';

    final precipValue = '${(h?.precipitationMm ?? 0.0).toStringAsFixed(1)} mm';
    final precipProb = today?.precipProbability != null
        ? '${today!.precipProbability}%'
        : ((h?.precipitationMm ?? 0.0) > 0 ? '> 80%' : '0%');

    final hasHumidity = humidity != null;
    final fourthValue = hasHumidity ? '${humidity.round()}%' : '${feelsLike.round()}°';
    final fourthLabel = hasHumidity ? 'Humitat' : 'Sensació';
    final fourthIcon = hasHumidity ? CupertinoIcons.gauge : CupertinoIcons.thermometer;
    final fourthColor = hasHumidity ? const Color(0xFF34D399) : const Color(0xFFFF9F0A);

    return CupertinoGlassContainer(
      borderRadius: 28,
      blurSigma: 22,
      backgroundColor: _kGlass,
      backgroundGradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0x3A1C3052), Color(0x1C0E1828)],
      ),
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Temperature + weather icon row ───────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Big temperature
                    Text(
                      '${temp.round()}°',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 76,
                        fontWeight: FontWeight.w200,
                        letterSpacing: -4,
                        height: 0.9,
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Condition description
                    Text(
                      condition,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        letterSpacing: -0.2,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (today != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Màx. ${today.maxTemp}°  Mín. ${today.minTemp}°  ·  Sensació ${feelsLike.round()}°',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.50),
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              // Sky icon
              if (iconUrl != null)
                _WeatherIcon(url: WeatherSymbolHelper.getEstatCelUrl(iconUrl), size: 72),
            ],
          ),
          // ── 4 Hero Metrics Row ─────────────────────────────────────────
          const SizedBox(height: 16),
          _HairlineDivider(),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _HeroMetric(
                icon: CupertinoIcons.wind,
                value: windValue,
                label: windLabel,
                color: _kCyan,
              ),
              _HeroMetric(
                icon: CupertinoIcons.drop_fill,
                value: precipValue,
                label: 'Precipitació',
                color: const Color(0xFF60A5FA),
              ),
              _HeroMetric(
                icon: CupertinoIcons.umbrella_fill,
                value: precipProb,
                label: 'Prob. pluja',
                color: const Color(0xFFA78BFA),
              ),
              _HeroMetric(
                icon: fourthIcon,
                value: fourthValue,
                label: fourthLabel,
                color: fourthColor,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  HOURLY SCROLLER
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildHourlyScroller(List<MunicipalHourlyForecast> hourly) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(
          icon: CupertinoIcons.clock,
          label: 'PROPERES HORES',
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 136,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: hourly.length,
            itemBuilder: (context, idx) {
              final h = hourly[idx];
              final isNow = idx == 0 && !h.isTomorrow;
              final label = isNow
                  ? 'Ara'
                  : (h.isTomorrow ? '${h.hour}h\nDemà' : '${h.hour}h');
              return Padding(
                padding: EdgeInsets.only(right: 8, left: idx == 0 ? 0 : 0),
                child: _HourlyCell(
                  label: label,
                  isNow: isNow,
                  isTwoLine: h.isTomorrow,
                  iconUrl: h.skyIconUrl,
                  temp: h.temperature,
                  precipMm: h.precipitationMm,
                  windKmh: h.windSpeedKmH,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  NEAREST XEMA STATION CARD
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildNearestStationCard() {
    final nearest = GeoMath.findNearestStation(LatLng(_activeLat, _activeLon));
    if (nearest == null) return const SizedBox.shrink();

    final detailsAsync =
        ref.watch(xemaStationDetailsProvider(nearest.station.code));

    return CupertinoGlassContainer(
      borderRadius: 24,
      blurSigma: 16,
      backgroundColor: const Color(0x221E3050),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                width: 30, height: 30,
                decoration: BoxDecoration(
                  color: _kBlue.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(CupertinoIcons.antenna_radiowaves_left_right,
                    color: _kBlue, size: 14),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ESTACIÓ MÉS PROPERA',
                      style: TextStyle(
                        color: Color(0xFF64A8F5),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    Text(
                      nearest.station.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Text(
                '${nearest.distanceKm.toStringAsFixed(1)} km',
                style: const TextStyle(
                  color: Colors.white38, fontSize: 12, fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Live metrics
          detailsAsync.when(
            data: (details) {
              final last = details.periods.isNotEmpty ? details.periods.last : null;
              final tVal = last?.tempAvg ??
                  details.station.currentTemperature ??
                  details.summary.avgTemp;
              final hVal = last?.humidity ?? details.summary.avgHumidity;
              final wVal = last?.windSpeed ?? details.summary.maxWindGust;
              final pVal = details.summary.totalPrecipitationMm;
              return Row(
                children: [
                  _LiveMetric(
                    icon: CupertinoIcons.thermometer,
                    value: tVal != null ? '${tVal.toStringAsFixed(1)}°' : '--°',
                    label: 'Temp.',
                    color: const Color(0xFFFF9A3C),
                  ),
                  _LiveMetric(
                    icon: CupertinoIcons.drop_fill,
                    value: hVal != null ? '${hVal.round()}%' : '--%',
                    label: 'Humitat',
                    color: const Color(0xFF60A5FA),
                  ),
                  _LiveMetric(
                    icon: CupertinoIcons.wind,
                    value: wVal != null ? '${wVal.round()} km/h' : '--',
                    label: 'Vent',
                    color: _kCyan,
                  ),
                  _LiveMetric(
                    icon: CupertinoIcons.cloud_rain_fill,
                    value: '${pVal.toStringAsFixed(1)} mm',
                    label: 'Pluja avui',
                    color: const Color(0xFF38BDF8),
                  ),
                ],
              );
            },
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: CupertinoActivityIndicator(radius: 8),
              ),
            ),
            error: (_, _) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 12),
          // CTA button
          BouncyPressable(
            onTap: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).push(CupertinoPageRoute(
                builder: (_) => StationDetailScreen(
                  station: nearest.station,
                  distanceKm: nearest.distanceKm,
                ),
              ));
            },
            child: Container(
              height: 38,
              decoration: BoxDecoration(
                color: _kBlue.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _kBlue.withValues(alpha: 0.35), width: 0.8,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(CupertinoIcons.chart_bar_alt_fill, color: Color(0xFF90CAF9), size: 13),
                  SizedBox(width: 7),
                  Text(
                    'Dades en directe i sèries històriques',
                    style: TextStyle(
                      color: Color(0xFF90CAF9),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(CupertinoIcons.chevron_right, color: Color(0xFF90CAF9), size: 11),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  7-DAY OUTLOOK
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildWeekOutlook(List<MunicipalDailyForecast> daily) {
    int globalMin = 100, globalMax = -100;
    for (final d in daily) {
      if (d.minTemp < globalMin) globalMin = d.minTemp;
      if (d.maxTemp > globalMax) globalMax = d.maxTemp;
    }
    if (globalMin >= globalMax) { globalMin = 10; globalMax = 28; }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(icon: CupertinoIcons.calendar, label: '7 DIES SEGUENTS'),
        const SizedBox(height: 10),
        CupertinoGlassContainer(
          borderRadius: 24,
          blurSigma: 16,
          backgroundColor: _kGlass,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          child: Column(
            children: [
              for (var i = 0; i < daily.length; i++) ...[
                _DailyRow(d: daily[i], globalMin: globalMin, globalMax: globalMax),
                if (i < daily.length - 1)
                  Divider(
                    height: 0.5, thickness: 0.5,
                    color: Colors.white.withValues(alpha: 0.07),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  BOTTOM MODE SWITCHER
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildModeSwitcher() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          height: 44,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _kRim, width: 0.8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Radar (inactive)
              BouncyPressable(
                scaleDown: 0.93,
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.of(context).maybePop();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    color: Colors.transparent,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(CupertinoIcons.antenna_radiowaves_left_right,
                          size: 13, color: Colors.white.withValues(alpha: 0.65)),
                      const SizedBox(width: 6),
                      Text(
                        'Radar',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.65),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Predicció (active)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                decoration: BoxDecoration(
                  color: _kBlue,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: _kBlue.withValues(alpha: 0.55),
                      blurRadius: 12,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(CupertinoIcons.cloud_sun_fill, size: 13, color: Colors.white),
                    SizedBox(width: 6),
                    Text(
                      'Predicció',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Private sub-widgets ─────────────────────────────────────────────────────

/// Circular glass icon button used in the nav bar.
class _CircleIconBtn extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final Color? tintColor;
  final Color? rimColor;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;

  const _CircleIconBtn({
    required this.icon,
    this.iconColor,
    this.tintColor,
    this.rimColor,
    this.onTap,
    this.size = 40,
    this.iconSize = 18,
  });

  @override
  Widget build(BuildContext context) {
    return BouncyPressable(
      onTap: onTap,
      child: Container(
        width: size, height: size,
        decoration: BoxDecoration(
          color: tintColor ?? Colors.white.withValues(alpha: 0.08),
          shape: BoxShape.circle,
          border: Border.all(
            color: rimColor ?? Colors.white.withValues(alpha: 0.18),
            width: 0.8,
          ),
        ),
        child: Icon(icon, color: iconColor ?? Colors.white, size: iconSize),
      ),
    );
  }
}

/// Labelled icon + value used in the hero card.
class _HeroMetric extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;

  const _HeroMetric({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, color: color, size: 14),
        const SizedBox(width: 4.5),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.40),
                fontSize: 10.0,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Live metric for the station card.
class _LiveMetric extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;

  const _LiveMetric({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(height: 3),
          Text(value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              )),
          Text(label,
              style: const TextStyle(color: Colors.white30, fontSize: 9.5),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

/// Single hourly forecast pill cell.
class _HourlyCell extends StatelessWidget {
  final String label;
  final bool isNow;
  final bool isTwoLine;
  final String? iconUrl;
  final double? temp;
  final double? precipMm;
  final double? windKmh;

  const _HourlyCell({
    required this.label,
    required this.isNow,
    required this.isTwoLine,
    this.iconUrl,
    this.temp,
    this.precipMm,
    this.windKmh,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 68,
      decoration: BoxDecoration(
        color: isNow
            ? const Color(0xFF007AFF).withValues(alpha: 0.80)
            : Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isNow
              ? const Color(0xFF60A5FA).withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.10),
          width: 0.8,
        ),
        boxShadow: isNow
            ? [
                BoxShadow(
                  color: const Color(0xFF007AFF).withValues(alpha: 0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Label
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isNow ? Colors.white : Colors.white70,
              fontSize: 11,
              fontWeight: isNow ? FontWeight.w800 : FontWeight.w500,
              height: 1.2,
            ),
          ),
          // Weather icon
          if (iconUrl != null)
            Image.network(
              iconUrl!,
              width: 32, height: 32,
              errorBuilder: (_, _, _) =>
                  const Icon(CupertinoIcons.cloud, color: Colors.white38, size: 26),
            )
          else
            const Icon(CupertinoIcons.cloud, color: Colors.white38, size: 26),
          // Temp
          Text(
            temp != null ? '${temp!.round()}°' : '--°',
            style: TextStyle(
              color: isNow ? Colors.white : Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          // Precip or wind
          if ((precipMm ?? 0) > 0)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(CupertinoIcons.drop_fill,
                    color: Color(0xFF38BDF8), size: 8),
                const SizedBox(width: 2),
                Text(
                  '${precipMm!.toStringAsFixed(1)} mm',
                  style: const TextStyle(
                    color: Color(0xFF38BDF8),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            )
          else if (windKmh != null)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(CupertinoIcons.wind,
                    color: Colors.white.withValues(alpha: 0.35), size: 9),
                const SizedBox(width: 2),
                Text(
                  '${windKmh!.round()}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.35),
                    fontSize: 9.5,
                  ),
                ),
              ],
            )
          else
            const SizedBox(height: 12),
        ],
      ),
    );
  }
}

/// One row in the 7-day outlook.
class _DailyRow extends StatelessWidget {
  final MunicipalDailyForecast d;
  final int globalMin;
  final int globalMax;

  const _DailyRow({
    required this.d,
    required this.globalMin,
    required this.globalMax,
  });

  @override
  Widget build(BuildContext context) {
    final span = (globalMax - globalMin).clamp(1, 60);
    final leftFrac = ((d.minTemp - globalMin) / span).clamp(0.0, 1.0);
    final rightFrac = ((d.maxTemp - globalMin) / span).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          // Day label
          SizedBox(
            width: 62,
            child: Text(
              d.dayLabel,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          // Sky icon
          if (d.skyIconUrl != null)
            Image.network(
              WeatherSymbolHelper.getEstatCelUrl(d.skyIconUrl),
              width: 26, height: 26,
              errorBuilder: (_, _, _) =>
                  const Icon(CupertinoIcons.cloud_sun, color: Colors.amber, size: 20),
            )
          else
            const Icon(CupertinoIcons.cloud_sun, color: Colors.amber, size: 20),
          const SizedBox(width: 8),
          // Rain probability
          SizedBox(
            width: 38,
            child: d.precipProbability > 0
                ? Row(
                    children: [
                      const Icon(CupertinoIcons.drop_fill,
                          size: 9, color: Color(0xFF60A5FA)),
                      const SizedBox(width: 2),
                      Text(
                        '${d.precipProbability}%',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF60A5FA),
                        ),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(width: 4),
          // Min
          SizedBox(
            width: 28,
            child: Text(
              '${d.minTemp}°',
              textAlign: TextAlign.right,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.42),
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Temperature range bar
          Expanded(
            child: SizedBox(
              height: 4,
              child: Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: rightFrac,
                    child: FractionallySizedBox(
                      alignment: Alignment.centerRight,
                      widthFactor: rightFrac > 0 ? 1 - (leftFrac / rightFrac) : 1,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF38BDF8), Color(0xFFFF7A59)],
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Max
          SizedBox(
            width: 28,
            child: Text(
              '${d.maxTemp}°',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Section label with leading SF-icon.
class _SectionLabel extends StatelessWidget {
  final IconData icon;
  final String label;

  const _SectionLabel({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: Colors.white.withValues(alpha: 0.45), size: 13),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.45),
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
      ],
    );
  }
}

/// Hairline divider consistent with Liquid Crystal system.
class _HairlineDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 0.5,
      color: Colors.white.withValues(alpha: 0.12),
    );
  }
}

/// Weather icon with fallback.
class _WeatherIcon extends StatelessWidget {
  final String url;
  final double size;

  const _WeatherIcon({required this.url, required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size, height: size,
      child: Image.network(
        url,
        width: size, height: size,
        errorBuilder: (_, _, _) => Icon(
          CupertinoIcons.cloud_sun_fill,
          color: Colors.amber,
          size: size * 0.65,
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  FAVORITES SELECTOR MODAL SHEET
// ═══════════════════════════════════════════════════════════════════════════

class _FavoritesModalSheet extends ConsumerWidget {
  final String currentCode;
  final String currentName;
  final String? currentComarca;
  final double currentLat;
  final double currentLon;
  final ValueChanged<MeteocatMunicipality> onSelectMunicipality;
  final VoidCallback onOpenSearch;

  const _FavoritesModalSheet({
    required this.currentCode,
    required this.currentName,
    required this.currentComarca,
    required this.currentLat,
    required this.currentLon,
    required this.onSelectMunicipality,
    required this.onOpenSearch,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mediaQuery = MediaQuery.of(context);
    final favoritesAsync = ref.watch(favoritesStreamProvider);
    final favList = favoritesAsync.value ?? const [];
    final userPos = ref.watch(userPositionStreamProvider).value;

    final currentFavIndex = favList.indexWhere((f) {
      final n   = f.name.toLowerCase();
      final dn  = f.displayName.toLowerCase();
      final tgt = currentName.toLowerCase();
      return n == tgt || dn.contains(tgt) || tgt.contains(dn);
    });
    final isFavorited = currentFavIndex != -1;
    final currentFav = isFavorited ? favList[currentFavIndex] : null;

    final panelWidth = min(mediaQuery.size.width, 500.0);
    final maxHeight = mediaQuery.size.height * 0.82;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: panelWidth,
          maxHeight: maxHeight,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xF2121A26),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(
                color: Colors.white.withValues(alpha: 0.28),
                width: 1.0,
              ),
              left: BorderSide(
                color: Colors.white.withValues(alpha: 0.12),
                width: 0.8,
              ),
              right: BorderSide(
                color: Colors.white.withValues(alpha: 0.12),
                width: 0.8,
              ),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 35,
                offset: const Offset(0, -8),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top grab handle
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 8),
                    width: 38,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.30),
                      borderRadius: BorderRadius.circular(2.25),
                    ),
                  ),
                ),

                // Modal Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 16, 12),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: _kAmber.withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _kAmber.withValues(alpha: 0.40),
                            width: 0.8,
                          ),
                        ),
                        child: const Icon(
                          CupertinoIcons.star_fill,
                          size: 16,
                          color: _kAmber,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Municipis preferits',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),
                      _CircleIconBtn(
                        icon: CupertinoIcons.xmark,
                        size: 30,
                        iconSize: 14,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),

                // Active Municipality Card
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isFavorited
                            ? _kAmber.withValues(alpha: 0.35)
                            : Colors.white.withValues(alpha: 0.12),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: isFavorited
                                ? _kAmber.withValues(alpha: 0.18)
                                : _kBlue.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: isFavorited
                                  ? _kAmber.withValues(alpha: 0.45)
                                  : _kBlue.withValues(alpha: 0.40),
                              width: 0.8,
                            ),
                          ),
                          child: Icon(
                            isFavorited
                                ? CupertinoIcons.star_fill
                                : CupertinoIcons.location_solid,
                            size: 18,
                            color: isFavorited ? _kAmber : _kCyan,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      currentName,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.3,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _kBlue.withValues(alpha: 0.30),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'Actual',
                                      style: TextStyle(
                                        color: _kCyan,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (currentComarca != null)
                                Text(
                                  currentComarca!,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.45),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        BouncyPressable(
                          scaleDown: 0.93,
                          onTap: () async {
                            HapticFeedback.lightImpact();
                            if (isFavorited && currentFav != null) {
                              await ref
                                  .read(favoritesControllerProvider)
                                  .removeFavorite(currentFav.id);
                            } else {
                              await ref
                                  .read(favoritesControllerProvider)
                                  .addFavorite(
                                    name: currentName,
                                    displayName: currentComarca != null
                                        ? '$currentName ($currentComarca)'
                                        : currentName,
                                    latitude: currentLat,
                                    longitude: currentLon,
                                  );
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7.5,
                            ),
                            decoration: BoxDecoration(
                              color: isFavorited
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : _kAmber.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isFavorited
                                    ? Colors.white.withValues(alpha: 0.18)
                                    : _kAmber.withValues(alpha: 0.65),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isFavorited
                                      ? CupertinoIcons.star_slash
                                      : CupertinoIcons.star_fill,
                                  size: 13,
                                  color: isFavorited
                                      ? Colors.white60
                                      : _kAmber,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  isFavorited ? 'Treure' : 'Afegir',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: isFavorited
                                        ? Colors.white70
                                        : _kAmber,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Quick Navigation Actions (Ubicació actual & Cercar)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: Row(
                    children: [
                      // Ubicació actual
                      Expanded(
                        child: BouncyPressable(
                          scaleDown: 0.95,
                          onTap: () async {
                            HapticFeedback.selectionClick();
                            if (userPos != null) {
                              final nearest =
                                  MeteocatMunicipalitiesStaticData.findNearest(
                                userPos.latitude,
                                userPos.longitude,
                              );
                              onSelectMunicipality(nearest);
                            } else {
                              try {
                                final pos =
                                    await Geolocator.getCurrentPosition(
                                  locationSettings: const LocationSettings(
                                    accuracy: LocationAccuracy.medium,
                                  ),
                                );
                                final nearest =
                                    MeteocatMunicipalitiesStaticData
                                        .findNearest(
                                  pos.latitude,
                                  pos.longitude,
                                );
                                onSelectMunicipality(nearest);
                              } catch (_) {}
                            }
                          },
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                            ),
                            decoration: BoxDecoration(
                              color: _kBlue.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _kBlue.withValues(alpha: 0.35),
                                width: 0.8,
                              ),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  CupertinoIcons.location_fill,
                                  size: 13,
                                  color: _kCyan,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Ubicació actual',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Cercar municipi
                      Expanded(
                        child: BouncyPressable(
                          scaleDown: 0.95,
                          onTap: onOpenSearch,
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                                width: 0.8,
                              ),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  CupertinoIcons.search,
                                  size: 13,
                                  color: Colors.white70,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Cercar municipi',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Saved Favorites Section Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
                  child: Row(
                    children: [
                      Text(
                        'PREFERITS GUARDATS (${favList.length})',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.45),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),

                // Saved Favorites List or Empty State
                Expanded(
                  child: favList.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 52,
                                  height: 52,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.05),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white
                                          .withValues(alpha: 0.12),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Icon(
                                    CupertinoIcons.star,
                                    size: 26,
                                    color: Colors.white.withValues(alpha: 0.35),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'Cap municipi a preferits',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  'Afegeix els teus municipis preferits per saltar i consultar la seva predicció fàcilment.',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.40),
                                    fontSize: 12.5,
                                    height: 1.3,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                          physics: const BouncingScrollPhysics(),
                          itemCount: favList.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 7),
                          itemBuilder: (context, idx) {
                            final fav = favList[idx];
                            final isThisActive = fav.name.toLowerCase() ==
                                    currentName.toLowerCase() ||
                                fav.displayName
                                    .toLowerCase()
                                    .contains(currentName.toLowerCase());

                            return Container(
                              decoration: BoxDecoration(
                                color: isThisActive
                                    ? _kBlue.withValues(alpha: 0.18)
                                    : Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isThisActive
                                      ? _kBlue.withValues(alpha: 0.50)
                                      : Colors.white.withValues(alpha: 0.09),
                                  width: 0.8,
                                ),
                              ),
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    final mun = MeteocatMunicipalitiesStaticData
                                        .findNearest(
                                      fav.latitude,
                                      fav.longitude,
                                    );
                                    onSelectMunicipality(mun);
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          isThisActive
                                              ? CupertinoIcons.location_fill
                                              : CupertinoIcons.star_fill,
                                          size: 15,
                                          color: isThisActive
                                              ? _kCyan
                                              : _kAmber,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                fav.name,
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 14.5,
                                                  fontWeight: isThisActive
                                                      ? FontWeight.w700
                                                      : FontWeight.w600,
                                                ),
                                              ),
                                              if (fav.displayName != fav.name)
                                                Text(
                                                  fav.displayName,
                                                  style: TextStyle(
                                                    color: Colors.white
                                                        .withValues(alpha: 0.40),
                                                    fontSize: 11.5,
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                            ],
                                          ),
                                        ),
                                        if (isThisActive) ...[
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _kBlue
                                                  .withValues(alpha: 0.35),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              'Actiu',
                                              style: TextStyle(
                                                color: _kCyan,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                        // Delete favorite button
                                        BouncyPressable(
                                          scaleDown: 0.88,
                                          onTap: () async {
                                            HapticFeedback.lightImpact();
                                            await ref
                                                .read(favoritesControllerProvider)
                                                .removeFavorite(fav.id);
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: Colors.transparent,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Icon(
                                              CupertinoIcons.trash,
                                              size: 15,
                                              color: Colors.white
                                                  .withValues(alpha: 0.35),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

