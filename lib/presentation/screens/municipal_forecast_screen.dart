import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/weather_symbol_helper.dart';
import '../../data/datasources/meteocat_municipalities_static_data.dart';
import '../../domain/entities/forecast_entities.dart';
import '../providers/forecast_providers.dart';
import '../widgets/cupertino_glass.dart';

/// Screen displaying detailed municipal weather prediction (24h hourly & 7-day outlook).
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
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  List<MeteocatMunicipality> _searchResults = [];

  @override
  void initState() {
    super.initState();
    _resolveMunicipality();
  }

  void _resolveMunicipality() {
    if (widget.municipalityCode != null && widget.municipalityCode!.isNotEmpty) {
      _activeCode = widget.municipalityCode!;
      final found = MeteocatMunicipalitiesStaticData.findByCode(_activeCode);
      _displayName = widget.municipalityName ?? found?.name ?? _activeCode;
      _displayComarca = widget.comarca ?? found?.comarcaName;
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
        return;
      }
    }

    // Default to Barcelona
    _activeCode = '080193';
    _displayName = 'Barcelona';
    _displayComarca = 'Barcelonès';
  }

  void _switchMunicipality(MeteocatMunicipality mun) {
    setState(() {
      _activeCode = mun.code;
      _displayName = mun.name;
      _displayComarca = mun.comarcaName;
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
          bottom: false,
          child: Column(
            children: [
              // Top Glass Bar
              _buildTopBar(),

              // Quick Search Dropdown
              if (_isSearching) _buildSearchOverlay(),

              // Main Content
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
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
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
                      hintText: 'Cerca un altre municipi...',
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
                      mun.comarcaName,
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

    return RefreshIndicator(
      color: const Color(0xFF007AFF),
      backgroundColor: const Color(0xFF1C2738),
      onRefresh: () async {
        return ref.refresh(municipalForecastProvider(_activeCode).future);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          // 1. Hero Card: Current Conditions & Temperature
          _buildHeroCard(currentHour, currentTemp, todayDaily),
          const SizedBox(height: 16),

          // 2. Hourly Forecast Carousel (Properes 24 hores)
          if (forecast.hourly.isNotEmpty) ...[
            _buildHourlyCarousel(forecast.hourly),
            const SizedBox(height: 16),
          ],

          // 3. Multi-day Outlook (Dies següents a 7 dies)
          if (forecast.daily.isNotEmpty) ...[
            _buildMultiDayOutlook(forecast.daily),
            const SizedBox(height: 16),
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
                      todayDaily != null
                          ? 'Màx. ${todayDaily.maxTemp}° · Mín. ${todayDaily.minTemp}°'
                          : 'Previsió oficial Meteocat',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (currentHour?.windSpeedKmH != null) ...[
                      const SizedBox(height: 4),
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
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              // Sky Condition Symbol
              if (iconUrl != null)
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Image.network(
                      WeatherSymbolHelper.getEstatCelUrl(iconUrl),
                      width: 52,
                      height: 52,
                      errorBuilder: (_, _, _) => const Icon(
                        CupertinoIcons.cloud_sun_fill,
                        color: Colors.amber,
                        size: 42,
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
              'PROPERES 24 HORES',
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
          height: 136,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: hourly.length,
            itemBuilder: (context, idx) {
              final h = hourly[idx];
              final isCurrent = h.hour == DateTime.now().hour;

              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Container(
                  width: 66,
                  decoration: BoxDecoration(
                    color: isCurrent
                        ? const Color(0x50007AFF)
                        : const Color(0x35182438),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isCurrent
                          ? const Color(0xFF007AFF).withValues(alpha: 0.6)
                          : Colors.white.withValues(alpha: 0.14),
                      width: 1.0,
                    ),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isCurrent ? 'Ara' : '${h.hour} h',
                        style: TextStyle(
                          color: isCurrent ? Colors.white : Colors.white70,
                          fontSize: 12,
                          fontWeight:
                              isCurrent ? FontWeight.bold : FontWeight.w500,
                        ),
                      ),
                      if (h.skyIconUrl != null)
                        Image.network(
                          WeatherSymbolHelper.getEstatCelUrl(h.skyIconUrl),
                          width: 28,
                          height: 28,
                          errorBuilder: (_, _, _) => const Icon(
                            CupertinoIcons.cloud_sun,
                            color: Colors.amber,
                            size: 22,
                          ),
                        )
                      else
                        const Icon(
                          CupertinoIcons.cloud_sun,
                          color: Colors.amber,
                          size: 22,
                        ),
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
                      if (h.precipitationMm != null && h.precipitationMm! > 0.0)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              CupertinoIcons.drop_fill,
                              color: Color(0xFF38BDF8),
                              size: 9,
                            ),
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
                            Text(
                              '${h.windSpeedKmH!.round()}',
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
                _buildDailyRow(daily[i]),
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

  Widget _buildDailyRow(MunicipalDailyForecast d) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 72,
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
          const SizedBox(width: 12),
          // Precip chance
          SizedBox(
            width: 50,
            child: d.precipProbability > 0
                ? Row(
                    children: [
                      const Icon(
                        CupertinoIcons.drop_fill,
                        color: Color(0xFF38BDF8),
                        size: 11,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '${d.precipProbability}%',
                        style: const TextStyle(
                          color: Color(0xFF38BDF8),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
          const Spacer(),
          // Min Temp
          Text(
            '${d.minTemp}°',
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 8),
          // Temperature bar visual
          Container(
            width: 70,
            height: 5,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              gradient: const LinearGradient(
                colors: [Color(0xFF38BDF8), Color(0xFFF97316)],
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Max Temp
          Text(
            '${d.maxTemp}°',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
