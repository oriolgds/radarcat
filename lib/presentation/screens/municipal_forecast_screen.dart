import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/utils/geo_math.dart';
import '../../core/utils/weather_symbol_helper.dart';
import '../../data/datasources/database/app_database.dart';
import '../../data/datasources/meteocat_municipalities_static_data.dart';
import '../../domain/entities/forecast_entities.dart';
import 'package:geolocator/geolocator.dart';
import '../providers/favorites_providers.dart';
import '../providers/forecast_providers.dart';
import '../providers/location_providers.dart';
import '../providers/xema_providers.dart';
import '../widgets/cupertino_glass.dart';
import 'station_detail_screen.dart';

/// Screen displaying comprehensive municipal weather prediction (24-36h future hourly & 7-day outlook),
/// fast favorites switching, and real-time live connection to the nearest official Meteocat XEMA station.
/// Adheres strictly to the Apple Liquid Crystal UI design system.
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
    extends ConsumerState<MunicipalForecastScreen> {
  late String _activeCode;
  late String _displayName;
  late String? _displayComarca;
  late double _activeLat;
  late double _activeLon;
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  List<MeteocatMunicipality> _searchResults = [];

  @override
  void initState() {
    super.initState();
    _resolveMunicipality();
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

    // Try current user location if available right away
    final userPos = ref.read(userPositionStreamProvider).value;
    if (userPos != null) {
      final nearest = MeteocatMunicipalitiesStaticData.findNearest(
        userPos.latitude,
        userPos.longitude,
      );
      _activeCode = nearest.code;
      _displayName = nearest.name;
      _displayComarca = nearest.comarcaName;
      _activeLat = nearest.lat;
      _activeLon = nearest.lon;
      return;
    }

    // Default fallback to Barcelona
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
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final forecastAsync = ref.watch(municipalForecastProvider(_activeCode));
    final favoritesAsync = ref.watch(favoritesStreamProvider);
    final favList = favoritesAsync.value ?? const [];

    final isFavorited = favList.any((f) {
      final n = f.name.toLowerCase();
      final dn = f.displayName.toLowerCase();
      final target = _displayName.toLowerCase();
      return n == target || dn.contains(target) || target.contains(dn);
    });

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
        child: Stack(
          children: [
            SafeArea(
              bottom: false,
              child: Column(
                children: [
                  // 1. Top Glass Navigation Bar
                  _buildTopBar(isFavorited, favList),

                  // 2. Favorites Horizontal Quick Strip
                  if (favList.isNotEmpty && !_isSearching)
                    _buildFavoritesStrip(favList),

                  // 3. Quick Search Overlay
                  if (_isSearching) _buildSearchOverlay(),

                  // 4. Main Scrollable Forecast Content
                  Expanded(
                    child: forecastAsync.when(
                      data: (forecast) => _buildForecastContent(forecast),
                      loading: () => const Center(
                        child: CupertinoActivityIndicator(
                          color: Color(0xFF007AFF),
                          radius: 14,
                        ),
                      ),
                      error: (err, _) => Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                CupertinoIcons.exclamationmark_triangle_fill,
                                color: Color(0xFFFF9500),
                                size: 38,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'No s\'ha pogut carregar la predicció per $_displayName',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 12),
                              CupertinoButton(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 8,
                                ),
                                color: const Color(0xFF007AFF),
                                onPressed: () => ref.refresh(
                                  municipalForecastProvider(_activeCode),
                                ),
                                child: const Text('Reintentar'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Floating Bottom Mode Switcher (Radar | Predicció)
            if (!_isSearching)
              Positioned(
                bottom: MediaQuery.of(context).padding.bottom + 12,
                left: 0,
                right: 0,
                child: Center(
                  child: _buildRadarPredictionBottomSwitcher(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRadarPredictionBottomSwitcher() {
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: const Color(0x60142032),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.16),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.40),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. Radar (tap to return to radar)
          BouncyPressable(
            scaleDown: 0.94,
            onTap: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).maybePop();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    CupertinoIcons.radiowaves_right,
                    size: 13,
                    color: Colors.white.withValues(alpha: 0.75),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Radar',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.75),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 2),
          // 2. Predicció (active in this view)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF007AFF),
              borderRadius: BorderRadius.circular(15),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF007AFF).withValues(alpha: 0.45),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  CupertinoIcons.cloud_sun_fill,
                  size: 13,
                  color: Colors.white,
                ),
                SizedBox(width: 5),
                Text(
                  'Predicció',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(bool isFavorited, List<FavoriteLocation> favList) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          BouncyPressable(
            onTap: () => Navigator.of(context).maybePop(),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0x30182438),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.20),
                  width: 0.8,
                ),
              ),
              child: const Icon(
                CupertinoIcons.chevron_back,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _displayName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (_displayComarca != null)
                  Text(
                    '$_displayComarca · Predicció municipal',
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ),

          // Favorite Toggle Button
          BouncyPressable(
            onTap: () async {
              HapticFeedback.lightImpact();
              await ref.read(favoritesControllerProvider).toggleFavorite(
                    name: _displayName,
                    displayName: _displayName,
                    latitude: _activeLat,
                    longitude: _activeLon,
                  );
            },
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: isFavorited
                    ? const Color(0x35FFCC00)
                    : const Color(0x30182438),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isFavorited
                      ? const Color(0xFFFFCC00).withValues(alpha: 0.7)
                      : Colors.white.withValues(alpha: 0.20),
                  width: 0.8,
                ),
              ),
              child: Icon(
                isFavorited
                    ? CupertinoIcons.star_fill
                    : CupertinoIcons.star,
                color: isFavorited ? const Color(0xFFFFCC00) : Colors.white70,
                size: 18,
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Search Toggle Button
          BouncyPressable(
            onTap: () {
              setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) {
                  _searchController.clear();
                  _searchResults = [];
                }
              });
            },
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: _isSearching
                    ? const Color(0xFF007AFF)
                    : const Color(0x30182438),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.20),
                  width: 0.8,
                ),
              ),
              child: Icon(
                _isSearching ? CupertinoIcons.xmark : CupertinoIcons.search,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFavoritesStrip(List<FavoriteLocation> favList) {
    return Container(
      height: 34,
      margin: const EdgeInsets.only(bottom: 4),
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: favList.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, idx) {
          final fav = favList[idx];
          final isSelected = fav.name.toLowerCase() == _displayName.toLowerCase();

          return BouncyPressable(
            scaleDown: 0.94,
            onTap: () {
              final mun = MeteocatMunicipalitiesStaticData.findNearest(
                fav.latitude,
                fav.longitude,
              );
              _switchMunicipality(mun);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? const Color(0xFF007AFF)
                    : Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFF60A5FA).withValues(alpha: 0.8)
                      : Colors.white.withValues(alpha: 0.14),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    CupertinoIcons.star_fill,
                    size: 10,
                    color: isSelected ? Colors.white : const Color(0xFFFFCC00),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    fav.name,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w600,
                      color: isSelected ? Colors.white : Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSearchOverlay() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          CupertinoGlassContainer(
            height: 44,
            borderRadius: 14,
            blurSigma: 12,
            backgroundColor: const Color(0x50162232),
            child: Row(
              children: [
                const SizedBox(width: 12),
                const Icon(
                  CupertinoIcons.search,
                  color: Colors.white54,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    autofocus: true,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    cursorColor: const Color(0xFF007AFF),
                    decoration: const InputDecoration(
                      hintText: 'Cerca entre 947 municipis de Catalunya...',
                      hintStyle:
                          TextStyle(color: Colors.white38, fontSize: 13.5),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                    onChanged: (val) {
                      setState(() {
                        _searchResults =
                            MeteocatMunicipalitiesStaticData.search(val);
                      });
                    },
                  ),
                ),
              ],
            ),
          ),
          if (_searchResults.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 6),
              constraints: const BoxConstraints(maxHeight: 220),
              decoration: BoxDecoration(
                color: const Color(0xE8141E2B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.2),
                  width: 0.8,
                ),
              ),
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 6),
                shrinkWrap: true,
                itemCount: _searchResults.length,
                itemBuilder: (context, idx) {
                  final mun = _searchResults[idx];
                  return ListTile(
                    dense: true,
                    title: Text(
                      mun.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${mun.comarcaName} · INE ${mun.code}',
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                    trailing: const Icon(
                      CupertinoIcons.chevron_right,
                      color: Colors.white38,
                      size: 14,
                    ),
                    onTap: () => _switchMunicipality(mun),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildForecastContent(MunicipalForecast forecast) {
    final currentHour = forecast.currentHourForecast;
    final currentTemp = currentHour?.temperature ??
        (forecast.daily.isNotEmpty ? forecast.daily.first.maxTemp.toDouble() : 20.0);
    final todayDaily = forecast.daily.isNotEmpty ? forecast.daily.first : null;

    // Filter out past hours of today (start strictly from current hour onwards into tomorrow)
    final nowH = DateTime.now().hour;
    final futureHourly = forecast.hourly.where((h) {
      if (!h.isTomorrow) {
        return h.hour >= nowH;
      }
      return true; // All tomorrow hours are future
    }).toList();

    final effectiveHourly =
        futureHourly.isNotEmpty ? futureHourly : forecast.hourly;

    return RefreshIndicator(
      color: const Color(0xFF007AFF),
      backgroundColor: const Color(0xFF1C2738),
      onRefresh: () async {
        return ref.refresh(municipalForecastProvider(_activeCode).future);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 80),
        children: [
          // 1. Hero Card: Current Conditions & Temperature
          _buildHeroCard(currentHour, currentTemp, todayDaily),
          const SizedBox(height: 14),

          // 2. Nearest Official XEMA Weather Station (Live real-time observation)
          _buildNearestStationCard(),
          const SizedBox(height: 14),

          // 3. Hourly Forecast Carousel (Strictly future hours onwards)
          if (effectiveHourly.isNotEmpty) ...[
            _buildHourlyCarousel(effectiveHourly),
            const SizedBox(height: 14),
          ],

          // 4. Multi-day Outlook (7-day trend with temperature ranges)
          if (forecast.daily.isNotEmpty) ...[
            _buildMultiDayOutlook(forecast.daily),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }

  Widget _buildHeroCard(
    MunicipalHourlyForecast? currentHour,
    double currentTemp,
    MunicipalDailyForecast? todayDaily,
  ) {
    final iconUrl = currentHour?.skyIconUrl ?? todayDaily?.skyIconUrl;
    final conditionDesc = currentHour?.skyCondition ??
        (todayDaily != null
            ? 'Màx. ${todayDaily.maxTemp}° · Mín. ${todayDaily.minTemp}°'
            : 'Previsió oficial Meteocat');

    return CupertinoGlassContainer(
      borderRadius: 24,
      blurSigma: 20,
      backgroundColor: const Color(0x35182438),
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${currentTemp.round()}°',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 56,
                        fontWeight: FontWeight.w200,
                        letterSpacing: -2,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      conditionDesc,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (todayDaily != null)
                      Text(
                        'Màx. ${todayDaily.maxTemp}° · Mín. ${todayDaily.minTemp}° · Prob. pluja: ${todayDaily.precipProbability}%',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    if (currentHour?.windSpeedKmH != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Transform.rotate(
                            angle: ((currentHour?.windDirectionDegrees ?? 0) *
                                    math.pi /
                                    180),
                            child: const Icon(
                              CupertinoIcons.arrow_up,
                              color: Color(0xFF60A5FA),
                              size: 13,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Vent ${currentHour!.windSpeedKmH!.round()} km/h',
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 12.5,
                            ),
                          ),
                          if (currentHour.precipitationMm != null &&
                              currentHour.precipitationMm! > 0) ...[
                            const SizedBox(width: 10),
                            const Icon(
                              CupertinoIcons.drop_fill,
                              color: Color(0xFF38BDF8),
                              size: 12,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '${currentHour.precipitationMm!.toStringAsFixed(1)} mm',
                              style: const TextStyle(
                                color: Color(0xFF38BDF8),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              // Sky Condition Symbol
              if (iconUrl != null)
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Image.network(
                      WeatherSymbolHelper.getEstatCelUrl(iconUrl),
                      width: 56,
                      height: 56,
                      errorBuilder: (_, _, _) => const Icon(
                        CupertinoIcons.cloud_sun_fill,
                        color: Colors.amber,
                        size: 44,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNearestStationCard() {
    final nearest = GeoMath.findNearestStation(LatLng(_activeLat, _activeLon));
    if (nearest == null) return const SizedBox.shrink();

    final detailsAsync = ref.watch(xemaStationDetailsProvider(nearest.station.code));

    return CupertinoGlassContainer(
      borderRadius: 18,
      blurSigma: 14,
      backgroundColor: const Color(0x30182438),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                CupertinoIcons.antenna_radiowaves_left_right,
                size: 14,
                color: Color(0xFF007AFF),
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'ESTACIÓ METEOROLÒGICA MÉS PROPERA',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: Color(0xFF90CAF9),
                  ),
                ),
              ),
              Text(
                'a ${nearest.distanceKm.toStringAsFixed(1)} km',
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.white54,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            nearest.station.name,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),

          // Live Metrics Pills
          detailsAsync.when(
            data: (details) {
              final lastRow = details.periods.isNotEmpty
                  ? details.periods.last
                  : null;
              final tVal = lastRow?.tempAvg ?? details.station.currentTemperature ?? details.summary.avgTemp;
              final hVal = lastRow?.humidity ?? details.summary.avgHumidity;
              final wVal = lastRow?.windSpeed ?? details.summary.maxWindGust;
              final pVal = details.summary.totalPrecipitationMm;

              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildMetricPill(
                    icon: CupertinoIcons.thermometer,
                    val: tVal != null ? '${tVal.toStringAsFixed(1)}°' : '--°',
                    label: 'Temp',
                    color: const Color(0xFFFFA726),
                  ),
                  _buildMetricPill(
                    icon: CupertinoIcons.drop,
                    val: hVal != null ? '$hVal%' : '--%',
                    label: 'Humitat',
                    color: const Color(0xFF60A5FA),
                  ),
                  _buildMetricPill(
                    icon: CupertinoIcons.wind,
                    val: wVal != null ? '${wVal.round()} km/h' : '--',
                    label: 'Vent',
                    color: const Color(0xFF38BDF8),
                  ),
                  _buildMetricPill(
                    icon: CupertinoIcons.cloud_rain_fill,
                    val: '${pVal.toStringAsFixed(1)} mm',
                    label: 'Pluja avui',
                    color: const Color(0xFF00D4FF),
                  ),
                ],
              );
            },
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Center(
                child: CupertinoActivityIndicator(radius: 8),
              ),
            ),
            error: (_, _) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 10),

          // Action Button linking to Station Detail Screen
          BouncyPressable(
            onTap: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) => StationDetailScreen(
                    station: nearest.station,
                    distanceKm: nearest.distanceKm,
                  ),
                ),
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF007AFF).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFF007AFF).withValues(alpha: 0.45),
                  width: 0.8,
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    CupertinoIcons.chart_bar_alt_fill,
                    size: 13,
                    color: Color(0xFF90CAF9),
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Veure dades en directe i sèries històriques (1D - 5A)',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF90CAF9),
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(
                    CupertinoIcons.chevron_right,
                    size: 11,
                    color: Color(0xFF90CAF9),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricPill({
    required IconData icon,
    required String val,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 10, color: color),
              const SizedBox(width: 3),
              Text(
                val,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          Text(
            label,
            style: const TextStyle(fontSize: 9, color: Colors.white38),
          ),
        ],
      ),
    );
  }

  Widget _buildHourlyCarousel(List<MunicipalHourlyForecast> hourly) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(
              CupertinoIcons.time,
              color: Color(0xFF007AFF),
              size: 16,
            ),
            SizedBox(width: 6),
            Text(
              'PROPERES HORES (PREVISIÓ FUTURA)',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 146,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: hourly.length,
            itemBuilder: (context, idx) {
              final h = hourly[idx];
              final isNow = idx == 0 && !h.isTomorrow;

              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Container(
                  width: 72,
                  decoration: BoxDecoration(
                    color: isNow
                        ? const Color(0x50007AFF)
                        : const Color(0x35182438),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isNow
                          ? const Color(0xFF007AFF).withValues(alpha: 0.75)
                          : Colors.white.withValues(alpha: 0.14),
                      width: isNow ? 1.4 : 1.0,
                    ),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Header: "Ara", "14 h", or "Demà 2h"
                      Text(
                        isNow
                            ? 'Ara'
                            : (h.isTomorrow ? 'Demà ${h.hour}h' : '${h.hour} h'),
                        style: TextStyle(
                          color: isNow ? const Color(0xFF90CAF9) : Colors.white70,
                          fontSize: isNow ? 12 : 11,
                          fontWeight:
                              isNow ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),

                      // Sky Icon
                      if (h.skyIconUrl != null)
                        Image.network(
                          WeatherSymbolHelper.getEstatCelUrl(h.skyIconUrl),
                          width: 30,
                          height: 30,
                          errorBuilder: (_, _, _) => const Icon(
                            CupertinoIcons.cloud_sun,
                            color: Colors.amber,
                            size: 24,
                          ),
                        )
                      else
                        const Icon(
                          CupertinoIcons.cloud_sun,
                          color: Colors.amber,
                          size: 24,
                        ),

                      // Weather description subtitle (if available)
                      if (h.skyCondition != null && h.skyCondition!.isNotEmpty)
                        Text(
                          h.skyCondition!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 8.5,
                            color: Colors.white60,
                          ),
                        ),

                      // Temperature
                      Text(
                        h.temperature != null
                            ? '${h.temperature!.round()}°'
                            : '--°',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      // Rain or Wind bottom indicator
                      if (h.precipitationMm != null && h.precipitationMm! > 0.0)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              CupertinoIcons.drop_fill,
                              color: Color(0xFF38BDF8),
                              size: 9,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              '${h.precipitationMm!.toStringAsFixed(1)}m',
                              style: const TextStyle(
                                color: Color(0xFF38BDF8),
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        )
                      else if (h.windSpeedKmH != null)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Transform.rotate(
                              angle: ((h.windDirectionDegrees ?? 0) *
                                      math.pi /
                                      180),
                              child: const Icon(
                                CupertinoIcons.arrow_up,
                                color: Colors.white38,
                                size: 10,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Text(
                              '${h.windSpeedKmH!.round()}k',
                              style: const TextStyle(
                                color: Colors.white38,
                                fontSize: 9.5,
                              ),
                            ),
                          ],
                        )
                      else
                        const SizedBox(height: 12),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMultiDayOutlook(List<MunicipalDailyForecast> daily) {
    var minSpan = 100;
    var maxSpan = -100;
    for (final d in daily) {
      if (d.minTemp < minSpan) minSpan = d.minTemp;
      if (d.maxTemp > maxSpan) maxSpan = d.maxTemp;
    }
    if (minSpan >= maxSpan) {
      minSpan = 10;
      maxSpan = 25;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(
              CupertinoIcons.calendar,
              color: Color(0xFF007AFF),
              size: 16,
            ),
            SizedBox(width: 6),
            Text(
              'DIES SEGÜENTS (PRONÒSTIC A 7 DIES)',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        CupertinoGlassContainer(
          borderRadius: 20,
          blurSigma: 16,
          backgroundColor: const Color(0x35182438),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            children: [
              for (var i = 0; i < daily.length; i++) ...[
                _buildDailyRow(daily[i], minSpan, maxSpan),
                if (i < daily.length - 1)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: CupertinoHairlineDivider(indent: 0),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDailyRow(MunicipalDailyForecast d, int globalMin, int globalMax) {
    final span = (globalMax - globalMin).clamp(1, 60);
    final leftFrac = ((d.minTemp - globalMin) / span).clamp(0.0, 1.0);
    final rightFrac = ((d.maxTemp - globalMin) / span).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 76,
            child: Text(
              d.dayLabel,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (d.skyIconUrl != null)
            Image.network(
              WeatherSymbolHelper.getEstatCelUrl(d.skyIconUrl),
              width: 28,
              height: 28,
              errorBuilder: (_, _, _) => const Icon(
                CupertinoIcons.cloud_sun,
                color: Colors.amber,
                size: 20,
              ),
            )
          else
            const Icon(
              CupertinoIcons.cloud_sun,
              color: Colors.amber,
              size: 20,
            ),
          const SizedBox(width: 8),

          // Rain Probability Pill
          SizedBox(
            width: 44,
            child: d.precipProbability > 0
                ? Row(
                    children: [
                      const Icon(
                        CupertinoIcons.drop_fill,
                        size: 9,
                        color: Color(0xFF38BDF8),
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '${d.precipProbability}%',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF38BDF8),
                        ),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(width: 8),

          // Min Temperature
          SizedBox(
            width: 28,
            child: Text(
              '${d.minTemp}°',
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Visual Temperature Bar
          Expanded(
            child: SizedBox(
              height: 5,
              child: Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                  Positioned(
                    left: leftFrac * 100,
                    right: (1.0 - rightFrac) * 100,
                    top: 0,
                    bottom: 0,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF38BDF8), Color(0xFFFF7A59)],
                        ),
                        borderRadius: BorderRadius.circular(2.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Max Temperature
          SizedBox(
            width: 28,
            child: Text(
              '${d.maxTemp}°',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
