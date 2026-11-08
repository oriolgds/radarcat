import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import 'package:latlong2/latlong.dart';

import '../../core/utils/geo_math.dart';
import '../../core/utils/weather_symbol_helper.dart';
import '../../data/datasources/database/app_database.dart';
import '../../data/datasources/meteocat_municipalities_static_data.dart';
import '../../domain/entities/forecast_entities.dart';
import '../providers/favorites_providers.dart';
import '../providers/location_providers.dart';
import '../providers/xema_providers.dart';
import '../screens/station_detail_screen.dart';
import 'apple_weather_icon.dart';
import 'cupertino_glass.dart';

export 'apple_weather_icon.dart';

// ─── Semantic Apple Weather Color Tokens ──────────────────────────────────────
const _kAppleBlue    = Color(0xFF007AFF);
const _kAppleSky     = Color(0xFF38BDF8);
const _kAppleSkyBlue = Color(0xFF5AC8FA);
const _kAppleCyan    = Color(0xFF32D2FE);
const _kAppleAmber   = Color(0xFFFF9F0A);
const _kAppleYellow  = Color(0xFFFFCC00);

// ═══════════════════════════════════════════════════════════════════════════════
//  1. APPLE WEATHER HERO DISPLAY
// ═══════════════════════════════════════════════════════════════════════════════

/// Hero weather summary with Apple's iconic ultra-light numeral typography,
/// condition label, and high/low/feels-like inline caption.
class AppleWeatherHeroDisplay extends StatelessWidget {
  final String locationName;
  final String? comarca;
  final double currentTemp;
  final String condition;
  final int? minTemp;
  final int? maxTemp;
  final double? feelsLike;
  final dynamic skyCode;

  const AppleWeatherHeroDisplay({
    super.key,
    required this.locationName,
    this.comarca,
    required this.currentTemp,
    required this.condition,
    this.minTemp,
    this.maxTemp,
    this.feelsLike,
    this.skyCode,
  });

  @override
  Widget build(BuildContext context) {
    final visuals = WeatherSymbolHelper.getAppleWeatherVisuals(skyCode);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Location Title
        Text(
          locationName,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            height: 1.15,
          ),
          textAlign: TextAlign.center,
        ),
        if (comarca != null && comarca!.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            comarca!,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.55),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
        const SizedBox(height: 6),

        // Big Apple Weather Temperature with ambient condition glow
        Stack(
          alignment: Alignment.center,
          children: [
            // Atmospheric subtle glow
            Container(
              width: 140,
              height: 90,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: visuals.ambientGlow,
                    blurRadius: 48,
                    spreadRadius: 8,
                  ),
                ],
              ),
            ),
            // Ultra-light tabular temperature
            Text(
              '${currentTemp.round()}°',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 82,
                fontWeight: FontWeight.w200,
                letterSpacing: -3.5,
                height: 1.0,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),

        const SizedBox(height: 6),

        // Sky Condition String
        Text(
          condition,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.95),
            fontSize: 18,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.3,
          ),
          textAlign: TextAlign.center,
        ),

        const SizedBox(height: 4),

        // High / Low / Feels-like Summary
        if (minTemp != null && maxTemp != null)
          Text(
            feelsLike != null
                ? 'Màx. $maxTemp°  ·  Mín. $minTemp°  ·  Sensació ${feelsLike!.round()}°'
                : 'Màx. $maxTemp°  ·  Mín. $minTemp°',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.60),
              fontSize: 14,
              fontWeight: FontWeight.w400,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  2. APPLE HOURLY FORECAST CARD (24h)
// ═══════════════════════════════════════════════════════════════════════════════

class AppleHourlyForecastCard extends StatelessWidget {
  final List<MunicipalHourlyForecast> hourly;

  const AppleHourlyForecastCard({super.key, required this.hourly});

  @override
  Widget build(BuildContext context) {
    if (hourly.isEmpty) return const SizedBox.shrink();

    // Strictly limit to at most the next 24 consecutive hours
    final displayHourly = hourly.take(24).toList();

    return CupertinoGlassContainer(
      borderRadius: 22,
      blurSigma: 20,
      backgroundGradient: kAppleCardBackgroundGradient,
      borderGradient: kAppleCardBorderGradient,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Apple Section Header
          _AppleCardSectionHeader(
            icon: CupertinoIcons.clock_fill,
            title: 'PROPERES 24 HORES',
          ),
          const SizedBox(height: 10),
          Divider(
            height: 1,
            thickness: 0.5,
            color: Colors.white.withValues(alpha: 0.10),
          ),
          const SizedBox(height: 12),

          // Horizontal Hourly Scroller
          SizedBox(
            height: 130,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: displayHourly.length,
              itemBuilder: (context, idx) {
                final h = displayHourly[idx];
                final isNow = idx == 0;
                final label = isNow
                    ? 'Ara'
                    : (h.isTomorrow ? '${h.hour}h\nDemà' : '${h.hour}h');
                final isNight = h.hour < 7 || h.hour >= 21;

                final visuals = WeatherSymbolHelper.getAppleWeatherVisuals(
                  h.skyIconUrl,
                  forceNight: isNight,
                );

                return Padding(
                  padding: EdgeInsets.only(right: idx == displayHourly.length - 1 ? 0 : 8),
                  child: _AppleHourlyCell(
                    label: label,
                    isNow: isNow,
                    visuals: visuals,
                    skyIconUrl: h.skyIconUrl ?? '${h.skyCode}',
                    isNight: isNight,
                    temperature: h.temperature,
                    precipMm: h.precipitationMm,
                    windKmh: h.windSpeedKmH,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AppleHourlyCell extends StatelessWidget {
  final String label;
  final bool isNow;
  final AppleWeatherVisuals? visuals;
  final String? skyIconUrl;
  final bool isNight;
  final double? temperature;
  final double? precipMm;
  final double? windKmh;

  const _AppleHourlyCell({
    required this.label,
    required this.isNow,
    this.visuals,
    this.skyIconUrl,
    this.isNight = false,
    this.temperature,
    this.precipMm,
    this.windKmh,
  });

  @override
  Widget build(BuildContext context) {
    final hasRain = (precipMm ?? 0) > 0;

    final cellContent = SizedBox(
      width: double.infinity,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Hour Label
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isNow ? Colors.white : Colors.white.withValues(alpha: 0.70),
              fontSize: 12,
              fontWeight: isNow ? FontWeight.w700 : FontWeight.w500,
              height: 1.15,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),

          // Weather Vector Icon (Apple Multi-Layer)
          AppleWeatherIcon(
            code: skyIconUrl ?? visuals?.icon,
            isNight: isNight,
            size: 24,
          ),

          // Rain Indicator under icon: if > 0, 11px #5AC8FA; otherwise transparent space
          if (hasRain)
            Text(
              precipMm!.toStringAsFixed(1),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _kAppleSkyBlue,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            )
          else
            const SizedBox(height: 14),

          // Temperature
          Text(
            temperature != null ? '${temperature!.round()}°' : '--°',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: isNow ? FontWeight.w700 : FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );

    if (isNow) {
      return Container(
        width: 62,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF2997FF),
              Color(0xFF0071E3),
              Color(0xFF0051B3),
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF007AFF).withValues(alpha: 0.45),
              blurRadius: 12,
              spreadRadius: 1,
              offset: const Offset(0, 2),
            ),
            BoxShadow(
              color: const Color(0xFF00D4FF).withValues(alpha: 0.25),
              blurRadius: 6,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Top Bevel Specular Sheen (matching "Per municipi" tab)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 16,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withValues(alpha: 0.45),
                        Colors.white.withValues(alpha: 0.05),
                      ],
                    ),
                  ),
                ),
              ),
              cellContent,
            ],
          ),
        ),
      );
    }

    // Clean transparent column floating directly on parent glass
    return Container(
      width: 60,
      color: Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: cellContent,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  3. APPLE 7-DAY OUTLOOK CARD WITH CONTINUOUS TEMPERATURE RANGE BARS
// ═══════════════════════════════════════════════════════════════════════════════

class Apple7DayOutlookCard extends StatelessWidget {
  final List<MunicipalDailyForecast> daily;
  final double currentTemp;

  const Apple7DayOutlookCard({
    super.key,
    required this.daily,
    required this.currentTemp,
  });

  @override
  Widget build(BuildContext context) {
    if (daily.isEmpty) return const SizedBox.shrink();

    // Strictly limit to 7 days to match Apple Weather 7-day outlook card design
    final displayDaily = daily.length > 7 ? daily.take(7).toList() : daily;

    // Calculate global weekly min and max
    int globalMin = 100, globalMax = -100;
    for (final d in displayDaily) {
      if (d.minTemp < globalMin) globalMin = d.minTemp;
      if (d.maxTemp > globalMax) globalMax = d.maxTemp;
    }
    if (globalMin >= globalMax) {
      globalMin = 10;
      globalMax = 28;
    }

    return CupertinoGlassContainer(
      borderRadius: 22,
      blurSigma: 20,
      backgroundGradient: kAppleCardBackgroundGradient,
      borderGradient: kAppleCardBorderGradient,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Header
          _AppleCardSectionHeader(
            icon: CupertinoIcons.calendar,
            title: 'PREVISIÓ DE 7 DIES',
          ),
          const SizedBox(height: 10),
          Divider(
            height: 1,
            thickness: 0.5,
            color: Colors.white.withValues(alpha: 0.10),
          ),
          const SizedBox(height: 4),

          // Daily rows with hairline dividers
          for (int i = 0; i < displayDaily.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 0.5,
                color: Colors.white.withValues(alpha: 0.08),
                indent: 16,
                endIndent: 16,
              ),
            _AppleDailyRow(
              daily: displayDaily[i],
              isToday: i == 0,
              currentTemp: currentTemp,
              globalMin: globalMin,
              globalMax: globalMax,
            ),
          ],
        ],
      ),
    );
  }
}

class _AppleDailyRow extends StatelessWidget {
  final MunicipalDailyForecast daily;
  final bool isToday;
  final double currentTemp;
  final int globalMin;
  final int globalMax;

  const _AppleDailyRow({
    required this.daily,
    required this.isToday,
    required this.currentTemp,
    required this.globalMin,
    required this.globalMax,
  });

  @override
  Widget build(BuildContext context) {
    final span = (globalMax - globalMin).clamp(1, 60);
    final leftFrac = ((daily.minTemp - globalMin) / span).clamp(0.0, 1.0);
    final rightFrac = ((daily.maxTemp - globalMin) / span).clamp(0.0, 1.0);

    // Marker dot position for current temp if today
    final currentDotFrac = isToday
        ? ((currentTemp - globalMin) / span).clamp(0.0, 1.0)
        : null;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          // Day Label: width 58
          SizedBox(
            width: 58,
            child: Text(
              isToday ? 'Avui' : daily.dayLabel,
              style: TextStyle(
                color: Colors.white,
                fontSize: 14.5,
                fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),

          // Weather SF Symbol: width 36
          SizedBox(
            width: 36,
            child: Center(
              child: AppleWeatherIcon(
                code: daily.skyIconUrl,
                size: 22,
              ),
            ),
          ),

          // Rain Probability %: width 42
          SizedBox(
            width: 42,
            child: daily.precipProbability > 0
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          CupertinoIcons.drop_fill,
                          size: 10,
                          color: _kAppleSkyBlue,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${daily.precipProbability}%',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: _kAppleSkyBlue,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),

          // Min Temp: width 32
          SizedBox(
            width: 32,
            child: Text(
              '${daily.minTemp}°',
              textAlign: TextAlign.right,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.45),
                fontSize: 14,
                fontWeight: FontWeight.w500,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Apple Signature Continuous Temperature Gradient Bar: Expanded
          Expanded(
            child: SizedBox(
              height: 5,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  // Inactive Slot Track: ranura oscura translúcida
                  Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),

                  // Range Active Fill
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: rightFrac,
                    child: FractionallySizedBox(
                      alignment: Alignment.centerRight,
                      widthFactor: rightFrac > 0
                          ? (1 - (leftFrac / rightFrac)).clamp(0.05, 1.0)
                          : 1,
                      child: Container(
                        height: 5,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_kAppleSky, _kAppleAmber],
                          ),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),

                  // Today's Current Temperature White Indicator Dot (7px with 1.5px dark border)
                  if (currentDotFrac != null)
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: currentDotFrac,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.black.withValues(alpha: 0.85),
                              width: 1.5,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black54,
                                blurRadius: 3,
                                offset: Offset(0, 1),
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
          const SizedBox(width: 8),

          // Max Temp: width 32 right-aligned
          SizedBox(
            width: 32,
            child: Text(
              '${daily.maxTemp}°',
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  4. APPLE MODULAR 2x2 WEATHER METRIC GRID
// ═══════════════════════════════════════════════════════════════════════════════

class AppleWeatherGrid2x2 extends StatelessWidget {
  final double currentTemp;
  final double windSpeedKmh;
  final int? windDirectionDegrees;
  final double? precipitationMm;
  final int? precipProbability;
  final double? humidity;

  const AppleWeatherGrid2x2({
    super.key,
    required this.currentTemp,
    required this.windSpeedKmh,
    this.windDirectionDegrees,
    this.precipitationMm,
    this.precipProbability,
    this.humidity,
  });

  @override
  Widget build(BuildContext context) {
    final feelsLike = WeatherSymbolHelper.calculateFeelsLike(
      currentTemp,
      windSpeedKmh,
      humidity,
    );
    final dewPoint = WeatherSymbolHelper.calculateDewPoint(currentTemp, humidity);
    final windDir = WeatherSymbolHelper.formatWindDirection(windDirectionDegrees);
    final windDesc = WeatherSymbolHelper.getWindDescription(windSpeedKmh);

    final feelsDiff = (feelsLike - currentTemp).round();
    final feelsDesc = feelsDiff == 0
        ? 'Similar a la temperatura real'
        : (feelsDiff < 0
            ? 'El vent fa que la sensació sigui més fresca'
            : 'La humitat intensifica la xafogor');

    final precipVal = (precipitationMm ?? 0.0).toStringAsFixed(1);
    final precipDesc = precipProbability != null && precipProbability! > 0
        ? 'Probabilitat de pluja: $precipProbability%'
        : 'Sense precipitació esperada';

    final humDesc = dewPoint != null
        ? 'Punt de rosada a ${dewPoint.round()}° ara mateix'
        : 'Humitat relativa de l\'aire';

    return Column(
      children: [
        // Row 1: Vent & Sensació tèrmica
        Row(
          children: [
            Expanded(
              child: _AppleGridTile(
                icon: CupertinoIcons.wind,
                caption: 'VENT',
                mainValue: '${windSpeedKmh.round()} km/h',
                subHeader: '${windDir.cardinal} ${windDir.arrow}',
                footer: windDesc,
                accentColor: _kAppleCyan,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _AppleGridTile(
                icon: CupertinoIcons.thermometer,
                caption: 'SENSACIÓ',
                mainValue: '${feelsLike.round()}°',
                subHeader: 'Real ${currentTemp.round()}°',
                footer: feelsDesc,
                accentColor: _kAppleAmber,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Row 2: Precipitació & Humitat
        Row(
          children: [
            Expanded(
              child: _AppleGridTile(
                icon: CupertinoIcons.drop_fill,
                caption: 'PRECIPITACIÓ',
                mainValue: '$precipVal mm',
                subHeader: 'En 24 hores',
                footer: precipDesc,
                accentColor: _kAppleSky,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _AppleGridTile(
                icon: CupertinoIcons.gauge,
                caption: 'HUMITAT',
                mainValue: humidity != null ? '${humidity!.round()}%' : '--%',
                subHeader: 'Relativa',
                footer: humDesc,
                accentColor: _kAppleSky,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AppleGridTile extends StatelessWidget {
  final IconData icon;
  final String caption;
  final String mainValue;
  final String subHeader;
  final String footer;
  final Color accentColor;

  const _AppleGridTile({
    required this.icon,
    required this.caption,
    required this.mainValue,
    required this.subHeader,
    required this.footer,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return CupertinoGlassContainer(
      borderRadius: 22,
      blurSigma: 18,
      backgroundGradient: kAppleCardBackgroundGradient,
      borderGradient: kAppleCardBorderGradient,
      padding: const EdgeInsets.all(14),
      height: 146,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Caption header
          Row(
            children: [
              Icon(icon, color: Colors.white.withValues(alpha: 0.45), size: 13),
              const SizedBox(width: 5),
              Text(
                caption,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.45),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),

          // Big Metric Value
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mainValue,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 27,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.8,
                  height: 1.1,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subHeader,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.65),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),

          // Footer explanation
          Text(
            footer,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.50),
              fontSize: 11,
              fontWeight: FontWeight.w400,
              height: 1.2,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  5. APPLE LIVE XEMA AUTOMATIC WEATHER STATION CARD
// ═══════════════════════════════════════════════════════════════════════════════

class AppleLiveXemaStationCard extends ConsumerWidget {
  final double lat;
  final double lon;

  const AppleLiveXemaStationCard({
    super.key,
    required this.lat,
    required this.lon,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nearest = GeoMath.findNearestStation(LatLng(lat, lon));
    if (nearest == null) return const SizedBox.shrink();

    final detailsAsync =
        ref.watch(xemaStationDetailsProvider(nearest.station.code));

    return CupertinoGlassContainer(
      borderRadius: 22,
      blurSigma: 18,
      backgroundGradient: kAppleCardBackgroundGradient,
      borderGradient: kAppleCardBorderGradient,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: _kAppleBlue.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  CupertinoIcons.antenna_radiowaves_left_right,
                  color: _kAppleSky,
                  size: 15,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ESTACIÓ METEOCAT EN DIRECTE',
                      style: TextStyle(
                        color: _kAppleSky.withValues(alpha: 0.85),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    Text(
                      nearest.station.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${nearest.distanceKm.toStringAsFixed(1)} km',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.60),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Live Metrics Row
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
                  _LiveMetricPill(
                    label: 'Temp.',
                    value: tVal != null ? '${tVal.toStringAsFixed(1)}°' : '--°',
                    icon: CupertinoIcons.thermometer,
                  ),
                  _LiveMetricPill(
                    label: 'Humitat',
                    value: hVal != null ? '${hVal.round()}%' : '--%',
                    icon: CupertinoIcons.drop_fill,
                  ),
                  _LiveMetricPill(
                    label: 'Vent',
                    value: wVal != null ? '${wVal.round()} km/h' : '--',
                    icon: CupertinoIcons.wind,
                  ),
                  _LiveMetricPill(
                    label: 'Pluja avui',
                    value: '${pVal.toStringAsFixed(1)} mm',
                    icon: CupertinoIcons.cloud_rain_fill,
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

          // Apple-style tactile action button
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
              height: 38,
              decoration: BoxDecoration(
                color: _kAppleBlue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _kAppleBlue.withValues(alpha: 0.32),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(CupertinoIcons.chart_bar_alt_fill,
                      color: _kAppleSky, size: 13),
                  SizedBox(width: 7),
                  Text(
                    'Històrics i gràfiques de l\'estació',
                    style: TextStyle(
                      color: _kAppleSky,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(CupertinoIcons.chevron_right, color: _kAppleSky, size: 11),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveMetricPill extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _LiveMetricPill({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: Colors.white.withValues(alpha: 0.60), size: 14),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.40),
              fontSize: 10,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  6. APPLE SMP SEVERE WEATHER WARNING BANNER
// ═══════════════════════════════════════════════════════════════════════════════

class AppleSmpWarningBanner extends StatelessWidget {
  final List<SmpAlert> alerts;

  const AppleSmpWarningBanner({super.key, required this.alerts});

  @override
  Widget build(BuildContext context) {
    final active = alerts.where((a) => a.isActive).toList();
    if (active.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        for (final alert in active)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: CupertinoGlassContainer(
              borderRadius: 20,
              blurSigma: 18,
              backgroundColor: const Color(0x353A1C00),
              borderColor: const Color(0x90FF9500),
              borderGradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xCCFFB300), Color(0x40FF6F00)],
              ),
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF9500).withValues(alpha: 0.22),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      CupertinoIcons.exclamationmark_triangle_fill,
                      color: Color(0xFFFFB300),
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              alert.meteorName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: Color(alert.dangerColorHex),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Nivell ${alert.maxDanger.toInt()}/6',
                                style: const TextStyle(
                                  color: Colors.black,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (alert.comment != null && alert.comment!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            alert.comment!,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.75),
                              fontSize: 12,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  7. APPLE CITY MANAGER MODAL SHEET
// ═══════════════════════════════════════════════════════════════════════════════

class AppleCityManagerSheet extends ConsumerStatefulWidget {
  final String currentCode;
  final String currentName;
  final String? currentComarca;
  final double currentLat;
  final double currentLon;
  final ValueChanged<MeteocatMunicipality> onSelectMunicipality;

  const AppleCityManagerSheet({
    super.key,
    required this.currentCode,
    required this.currentName,
    required this.currentComarca,
    required this.currentLat,
    required this.currentLon,
    required this.onSelectMunicipality,
  });

  @override
  ConsumerState<AppleCityManagerSheet> createState() =>
      _AppleCityManagerSheetState();
}

class _AppleCityManagerSheetState extends ConsumerState<AppleCityManagerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  List<MeteocatMunicipality> _results = [];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String val) {
    setState(() {
      _query = val.trim();
      _results = _query.isEmpty
          ? []
          : MeteocatMunicipalitiesStaticData.search(_query);
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final isLandscape = media.orientation == Orientation.landscape;
    final sheetHeight = media.size.height * (isLandscape ? 0.94 : 0.82);

    final favList = ref.watch(favoritesStreamProvider).value ?? const [];
    final userPos = ref.watch(userPositionStreamProvider).value;

    final isFavorited = favList.any((f) {
      final n = f.name.toLowerCase();
      final tgt = widget.currentName.toLowerCase();
      return n == tgt || f.displayName.toLowerCase().contains(tgt);
    });

    return Container(
      height: sheetHeight,
      decoration: BoxDecoration(
        color: const Color(0xF2101826),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.18),
          width: 0.8,
        ),
        boxShadow: const [
          BoxShadow(color: Colors.black87, blurRadius: 40, offset: Offset(0, -6)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // Grab Handle
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                width: 36,
                height: 4.5,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(2.25),
                ),
              ),
            ),

            // Sheet Top Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 16, 12),
              child: Row(
                children: [
                  const Text(
                    'Municipis de Catalunya',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const Spacer(),
                  BouncyPressable(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.10),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                          width: 0.8,
                        ),
                      ),
                      child: const Icon(CupertinoIcons.xmark,
                          color: Colors.white70, size: 14),
                    ),
                  ),
                ],
              ),
            ),

            // Apple Cupertino Search Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                    width: 0.8,
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    Icon(CupertinoIcons.search,
                        color: Colors.white.withValues(alpha: 0.45), size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: _onSearchChanged,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                        ),
                        cursorColor: _kAppleBlue,
                        decoration: InputDecoration(
                          hintText: 'Cerca municipi (ex. Vic, Puigcerdà)...',
                          hintStyle: TextStyle(
                            color: Colors.white.withValues(alpha: 0.35),
                            fontSize: 14,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    if (_query.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          _searchCtrl.clear();
                          _onSearchChanged('');
                        },
                        child: Icon(CupertinoIcons.clear_circled_solid,
                            color: Colors.white.withValues(alpha: 0.40), size: 16),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Content: Search Results OR Favorites & GPS Shortcut
            Expanded(
              child: _query.isNotEmpty
                  ? _buildSearchResults()
                  : _buildDefaultOverview(
                      favList: favList,
                      userPos: userPos,
                      isFavorited: isFavorited,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchResults() {
    if (_results.isEmpty) {
      return Center(
        child: Text(
          'Cap municipi trobat per "$_query"',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.45),
            fontSize: 14,
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      physics: const BouncingScrollPhysics(),
      itemCount: _results.length,
      itemBuilder: (context, idx) {
        final mun = _results[idx];
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: BouncyPressable(
            onTap: () {
              HapticFeedback.selectionClick();
              widget.onSelectMunicipality(mun);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                  width: 0.8,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mun.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (mun.comarcaName.isNotEmpty)
                          Text(
                            mun.comarcaName,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.45),
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(
                    CupertinoIcons.chevron_right,
                    size: 13,
                    color: Colors.white.withValues(alpha: 0.35),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDefaultOverview({
    required List<FavoriteLocation> favList,
    required Position? userPos,
    required bool isFavorited,
  }) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      physics: const BouncingScrollPhysics(),
      children: [
        // 1. Current GPS Location Shortcut
        BouncyPressable(
          onTap: () {
            HapticFeedback.selectionClick();
            if (userPos != null) {
              final nearest = MeteocatMunicipalitiesStaticData.findNearest(
                userPos.latitude,
                userPos.longitude,
              );
              widget.onSelectMunicipality(nearest);
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: _kAppleBlue.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _kAppleBlue.withValues(alpha: 0.35),
                width: 0.8,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(
                    color: _kAppleBlue,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    CupertinoIcons.location_fill,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ubicació actual',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Predicció meteorològica on ets ara',
                        style: TextStyle(color: Colors.white54, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                Icon(
                  CupertinoIcons.chevron_right,
                  color: Colors.white.withValues(alpha: 0.40),
                  size: 13,
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 10),

        // 2. Favorite toggle for currently viewed municipality
        if (!isFavorited)
          BouncyPressable(
            onTap: () async {
              HapticFeedback.lightImpact();
              await ref.read(favoritesControllerProvider).addFavorite(
                    name: widget.currentName,
                    displayName: widget.currentComarca != null
                        ? '${widget.currentName} (${widget.currentComarca})'
                        : widget.currentName,
                    latitude: widget.currentLat,
                    longitude: widget.currentLon,
                  );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _kAppleYellow.withValues(alpha: 0.35),
                  width: 0.8,
                ),
              ),
              child: Row(
                children: [
                  const Icon(CupertinoIcons.star_fill,
                      color: _kAppleYellow, size: 16),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Desar "${widget.currentName}" als preferits',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Icon(CupertinoIcons.plus_circle_fill,
                      color: _kAppleYellow, size: 18),
                ],
              ),
            ),
          ),

        const SizedBox(height: 16),

        // 3. Saved Favorites Section
        _AppleCardSectionHeader(
          icon: CupertinoIcons.star,
          title: 'MUNICIPIS PREFERITS (${favList.length})',
        ),
        const SizedBox(height: 8),

        if (favList.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.06),
                width: 0.8,
              ),
            ),
            child: Center(
              child: Text(
                'Encara no has desat cap municipi als preferits.\nCerca a dalt per afegir-ne.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.40),
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
            ),
          )
        else
          for (final fav in favList)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _AppleFavoriteCityCard(
                fav: fav,
                isActive: fav.name.toLowerCase() == widget.currentName.toLowerCase(),
                onSelect: () {
                  HapticFeedback.selectionClick();
                  final mun = MeteocatMunicipalitiesStaticData.findNearest(
                    fav.latitude,
                    fav.longitude,
                  );
                  widget.onSelectMunicipality(mun);
                },
                onDelete: () {
                  HapticFeedback.lightImpact();
                  ref.read(favoritesControllerProvider).removeFavorite(fav.id);
                },
              ),
            ),
      ],
    );
  }
}

class _AppleFavoriteCityCard extends StatelessWidget {
  final FavoriteLocation fav;
  final bool isActive;
  final VoidCallback onSelect;
  final VoidCallback onDelete;

  const _AppleFavoriteCityCard({
    required this.fav,
    required this.isActive,
    required this.onSelect,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return BouncyPressable(
      onTap: onSelect,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isActive
              ? _kAppleBlue.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isActive
                ? _kAppleSky.withValues(alpha: 0.50)
                : Colors.white.withValues(alpha: 0.09),
            width: 0.8,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fav.name,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                  if (fav.displayName != fav.name)
                    Text(
                      fav.displayName,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.45),
                        fontSize: 12,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            if (isActive)
              Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: _kAppleBlue,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'Actiu',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onDelete,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  CupertinoIcons.trash,
                  size: 15,
                  color: Colors.white.withValues(alpha: 0.35),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  8. SHARED SECTION HEADER
// ═══════════════════════════════════════════════════════════════════════════════

class _AppleCardSectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;

  const _AppleCardSectionHeader({
    required this.icon,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: Colors.white.withValues(alpha: 0.45), size: 13),
        const SizedBox(width: 6),
        Text(
          title,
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

// ═══════════════════════════════════════════════════════════════════════════════
//  9. APPLE PREDICTION BOTTOM MODE SWITCHER
// ═══════════════════════════════════════════════════════════════════════════════

/// Floating Liquid Crystal mode switcher anchored at the bottom of the
/// Prediction screen. Its active capsule mirrors the Radar timeline switcher,
/// making the reverse navigation feel like the same control continues in place.
class ApplePredictionBottomModeSwitcher extends StatefulWidget {
  final VoidCallback onTapRadar;
  final VoidCallback? onTapPrediction;

  const ApplePredictionBottomModeSwitcher({
    super.key,
    required this.onTapRadar,
    this.onTapPrediction,
  });

  @override
  State<ApplePredictionBottomModeSwitcher> createState() =>
      _ApplePredictionBottomModeSwitcherState();
}

class _ApplePredictionBottomModeSwitcherState
    extends State<ApplePredictionBottomModeSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _position;
  late final Animation<double> _stretch;
  bool _isReturningToRadar = false;

  static const double _trackRadius = 24;
  static const double _pillRadius = 20;
  static const double _gap = 2;
  static const double _iconSize = 13;
  static const double _fontSize = 12.5;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 430),
    );
    _position = CurvedAnimation(
      parent: _controller,
      curve: const Cubic(0.16, 1, 0.3, 1),
    );
    _stretch = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1, end: 1.045)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 42,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.045, end: 1)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 58,
      ),
    ]).animate(_controller);
    _controller.value = 1;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _returnToRadar() {
    if (_isReturningToRadar) return;
    _isReturningToRadar = true;
    HapticFeedback.lightImpact();
    _controller.reverse();
    widget.onTapRadar();
  }

  Widget _option({
    required String label,
    required IconData icon,
    required Animation<double> activeProgress,
    required VoidCallback? onTap,
  }) {
    return Expanded(
      child: BouncyPressable(
        scaleDown: 0.96,
        onTap: onTap,
        child: SizedBox.expand(
          child: Center(
            child: AnimatedBuilder(
              animation: activeProgress,
              builder: (context, _) {
                final t = activeProgress.value;
                final active = t >= 0.5;
                final color = Color.lerp(
                  Colors.white.withValues(alpha: 0.70),
                  Colors.white,
                  t,
                )!;
                return Semantics(
                  button: true,
                  selected: active,
                  label: label,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: _iconSize, color: color),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: TextStyle(
                          color: color,
                          fontSize: _fontSize,
                          fontWeight:
                              active ? FontWeight.w700 : FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _activePill(double segmentWidth) {
    final pill = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_pillRadius),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF2997FF),
            Color(0xFF0071E3),
            Color(0xFF0051B3),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF007AFF).withValues(alpha: 0.55),
            blurRadius: 14,
            spreadRadius: 1,
            offset: const Offset(0, 2),
          ),
          BoxShadow(
            color: const Color(0xFF00D4FF).withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_pillRadius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x80FFFFFF), Color(0x0DFFFFFF)],
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: SpecularBorderPainter(
                    borderRadius: _pillRadius,
                    borderWidth: 0.7,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xA6FFFFFF),
                        Color(0x1AFFFFFF),
                        Color(0x4DFFFFFF),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return AnimatedBuilder(
      animation: _controller,
      child: pill,
      builder: (context, child) {
        return Positioned(
          left: _position.value * (segmentWidth + _gap),
          top: 0,
          bottom: 0,
          width: segmentWidth,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(_stretch.value, 1, 1),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Container(
        height: 48,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0x35141E2B),
          borderRadius: BorderRadius.circular(_trackRadius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final segmentWidth = (constraints.maxWidth - _gap) / 2;
            return Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: SpecularBorderPainter(
                        borderRadius: _trackRadius,
                        borderWidth: 0.8,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Colors.white.withValues(alpha: 0.32),
                            Colors.white.withValues(alpha: 0.05),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                _activePill(segmentWidth),
                Row(
                  children: [
                    _option(
                      label: 'Radar',
                      icon: CupertinoIcons.dot_radiowaves_left_right,
                      activeProgress: ReverseAnimation(_position),
                      onTap: _returnToRadar,
                    ),
                    const SizedBox(width: _gap),
                    _option(
                      label: 'Predicció',
                      icon: CupertinoIcons.cloud_sun_fill,
                      activeProgress: _position,
                      onTap: widget.onTapPrediction,
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
class _ApplePredictionBottomModeSwitcherState
    extends State<ApplePredictionBottomModeSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _position;
  late final Animation<double> _stretch;
  bool _isReturningToRadar = false;

  static const double _trackRadius = 24;
  static const double _pillRadius = 20;
  static const double _gap = 2;
  static const double _iconSize = 13;
  static const double _fontSize = 12.5;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 430),
    );
    _position = CurvedAnimation(
      parent: _controller,
      curve: const Cubic(0.16, 1, 0.3, 1),
    );
    _stretch = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1, end: 1.045)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 42,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.045, end: 1)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 58,
      ),
    ]).animate(_controller);
    _controller.value = 1;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _returnToRadar() {
    if (_isReturningToRadar) return;
    _isReturningToRadar = true;
    HapticFeedback.lightImpact();
    _controller.reverse();
    widget.onTapRadar();
  }

  Widget _option({
    required String label,
    required IconData icon,
    required bool active,
    required VoidCallback? onTap,
  }) {
    final color =
        active ? Colors.white : Colors.white.withValues(alpha: 0.70);
    return Expanded(
      child: Semantics(
        button: true,
        selected: active,
        label: label,
        child: BouncyPressable(
          scaleDown: 0.96,
          onTap: onTap,
          child: SizedBox.expand(
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: _iconSize, color: color),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontSize: _fontSize,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _activePill(double segmentWidth) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Positioned(
          left: _position.value * (segmentWidth + _gap),
          top: 0,
          bottom: 0,
          width: segmentWidth,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(_stretch.value, 1, 1),
            child: child,
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_pillRadius),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF2997FF),
              Color(0xFF0071E3),
              Color(0xFF0051B3),
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF007AFF).withValues(alpha: 0.55),
              blurRadius: 14,
              spreadRadius: 1,
              offset: const Offset(0, 2),
            ),
            BoxShadow(
              color: const Color(0xFF00D4FF).withValues(alpha: 0.35),
              blurRadius: 8,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_pillRadius),
          child: Stack(
            fit: StackFit.expand,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x80FFFFFF), Color(0x0DFFFFFF)],
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: SpecularBorderPainter(
                      borderRadius: _pillRadius,
                      borderWidth: 0.7,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xA6FFFFFF),
                          Color(0x1AFFFFFF),
                          Color(0x4DFFFFFF),
                        ],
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

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Container(
        height: 48,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0x35141E2B),
          borderRadius: BorderRadius.circular(_trackRadius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final segmentWidth = (constraints.maxWidth - _gap) / 2;
            return Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: SpecularBorderPainter(
                        borderRadius: _trackRadius,
                        borderWidth: 0.8,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Colors.white.withValues(alpha: 0.32),
                            Colors.white.withValues(alpha: 0.05),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                _activePill(segmentWidth),
                Row(
                  children: [
                    _option(
                      label: 'Radar',
                      icon: CupertinoIcons.dot_radiowaves_left_right,
                      activeProgress: ReverseAnimation(_position),
                      onTap: _returnToRadar,
                    ),
                    const SizedBox(width: _gap),
                    _option(
                      label: 'Predicció',
                      icon: CupertinoIcons.cloud_sun_fill,
                      activeProgress: _position,
                      onTap: widget.onTapPrediction,
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

