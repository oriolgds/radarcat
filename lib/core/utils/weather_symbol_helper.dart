import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

/// Semantic condition categories for multi-layer Apple Weather rendering.
enum AppleWeatherType {
  sunny,
  partlyCloudy,
  cloudy,
  rainy,
  heavyRain,
  thunderstorm,
  snowy,
  foggy,
  nightClear,
  nightPartlyCloudy,
}

/// Visual specification for an Apple-styled weather symbol.
class AppleWeatherVisuals {
  final IconData icon;
  final Color primaryColor;
  final Color secondaryColor;
  final Color ambientGlow;
  final String label;

  const AppleWeatherVisuals({
    required this.icon,
    required this.primaryColor,
    required this.secondaryColor,
    required this.ambientGlow,
    required this.label,
  });
}

/// Helper for resolving Meteocat weather symbols and icons into authentic Apple Weather aesthetics.
class WeatherSymbolHelper {
  WeatherSymbolHelper._();

  static const String baseEstatCelUrl =
      'https://static-m.meteo.cat/assets-w3/images/meteors/estatcel/';

  static const String meteoconsBaseUrl =
      'https://cdn.meteocons.com/3.0.0-next.10/lottie/fill';

  /// Maps a Meteocat estat del cel code to a verified Meteocons v3.0.0-next.10 slug.
  static String getMeteoconSlug(dynamic code, {bool? forceNight}) {
    final (c, rawNight) = _parseCode(code);
    final isNight = forceNight ?? rawNight;

    switch (c) {
      case 1: // Serè
        return isNight ? 'clear-night' : 'clear-day';
      case 2: // Poc ennuvolat
      case 3: // Mig ennuvolat
        return isNight ? 'partly-cloudy-night' : 'partly-cloudy-day';
      case 4: // Molt ennuvolat
      case 20: // Núvols alts
        return isNight ? 'overcast-night' : 'overcast-day';
      case 5: // Cobert
        return 'cloudy';
      case 6: // Pluja feble
        return isNight
            ? 'partly-cloudy-night-drizzle'
            : 'partly-cloudy-day-drizzle';
      case 7: // Ruixat
        return isNight ? 'partly-cloudy-night-rain' : 'partly-cloudy-day-rain';
      case 8: // Pluja moderada / forta
        return isNight ? 'extreme-night-rain' : 'extreme-day-rain';
      case 9: // Tempesta
        return isNight ? 'thunderstorms-night-rain' : 'thunderstorms-day-rain';
      case 10: // Tempesta amb calamarsa
        return 'thunderstorms-extreme-rain';
      case 11: // Neu feble
        return isNight ? 'partly-cloudy-night-snow' : 'partly-cloudy-day-snow';
      case 12: // Nevada moderada
        return isNight ? 'extreme-night-snow' : 'extreme-day-snow';
      case 13: // Boira
        return isNight ? 'fog-night' : 'fog-day';
      case 14: // Boirina
        return 'mist';
      case 21: // Cobert amb pluja
        return isNight ? 'overcast-night-rain' : 'overcast-day-rain';
      case 22: // Aiguaneu
        return isNight
            ? 'partly-cloudy-night-sleet'
            : 'partly-cloudy-day-sleet';
      case 23: // Ruixat de neu
        return 'overcast-snow';
      case 24: // Calamarsa
        return isNight ? 'partly-cloudy-night-hail' : 'partly-cloudy-day-hail';
      case 25: // Ruixat intens
      case 30: // Xàfec intens
      case 32: // Aiguat
        return 'extreme-rain';
      case 26: // Tempesta seca / ruixat amb tempesta
        return isNight ? 'thunderstorms-night' : 'thunderstorms-day';
      case 27: // Nevada intensa
        return 'extreme-snow';
      case 28: // Calitja
        return isNight ? 'haze-night' : 'haze-day';
      case 29: // Xàfec
        return 'rain';
      case 31: // Plovisqueig
        return 'drizzle';
      default:
        return isNight ? 'partly-cloudy-night' : 'partly-cloudy-day';
    }
  }

  /// Returns the Meteocons v3.0.0-next.10 CDN Lottie JSON URL for a sky code.
  static String getMeteoconUrl(dynamic code, {bool? forceNight}) {
    final slug = getMeteoconSlug(code, forceNight: forceNight);
    return '$meteoconsBaseUrl/$slug.json';
  }

  /// Returns the official Meteocat PNG icon URL for an estat del cel code.
  static String getEstatCelUrl(dynamic code) {
    var c = code?.toString().trim() ?? '1';
    if (c.startsWith('//')) {
      c = 'https:$c';
    }
    if (c.contains('http') || c.contains('.svg') || c.contains('.png')) {
      return c.replaceAll('.svg', '.png');
    }
    c = c.replaceAll(RegExp(r'[^\w]'), '');
    if (c.isEmpty) c = '1';
    return '$baseEstatCelUrl$c.png';
  }

  /// Clean internal code string (extracting numbers and checking night suffix).
  static (int code, bool isNight) parseCode(dynamic rawCode) =>
      _parseCode(rawCode);

  static (int code, bool isNight) _parseCode(dynamic rawCode) {
    if (rawCode == null) return (1, false);
    final str = rawCode.toString().trim();
    final isNight =
        str.endsWith('n') || str.contains('_n') || str.contains('nit');
    final numStr = str.replaceAll(RegExp(r'\D'), '');
    final code = int.tryParse(numStr) ?? 1;
    return (code, isNight);
  }

  /// Resolves an estat del cel code to a multi-layer Apple Weather condition.
  static AppleWeatherType resolveWeatherType(dynamic code, {bool? forceNight}) {
    final (c, rawNight) = _parseCode(code);
    final isNight = forceNight ?? rawNight;

    switch (c) {
      case 1:
        return isNight ? AppleWeatherType.nightClear : AppleWeatherType.sunny;
      case 2:
      case 20:
      case 3:
        return isNight
            ? AppleWeatherType.nightPartlyCloudy
            : AppleWeatherType.partlyCloudy;
      case 4:
      case 5:
        return AppleWeatherType.cloudy;
      case 6:
      case 7:
      case 21:
      case 29:
      case 31:
        return AppleWeatherType.rainy;
      case 8:
      case 25:
      case 30:
      case 32:
        return AppleWeatherType.heavyRain;
      case 9:
      case 10:
      case 26:
        return AppleWeatherType.thunderstorm;
      case 11:
      case 12:
      case 22:
      case 23:
      case 24:
      case 27:
        return AppleWeatherType.snowy;
      case 13:
      case 14:
      case 28:
        return AppleWeatherType.foggy;
      default:
        return isNight
            ? AppleWeatherType.nightPartlyCloudy
            : AppleWeatherType.partlyCloudy;
    }
  }

  /// Fallback Cupertino icon for an estat del cel code.
  static IconData getFallbackIcon(dynamic code) {
    final (c, isNight) = _parseCode(code);
    switch (c) {
      case 1:
        return isNight
            ? CupertinoIcons.moon_stars_fill
            : CupertinoIcons.sun_max_fill;
      case 2:
      case 20:
        return isNight
            ? CupertinoIcons.cloud_moon_fill
            : CupertinoIcons.cloud_sun_fill;
      case 3:
      case 4:
        return CupertinoIcons.cloud_fill;
      case 5:
        return CupertinoIcons.smoke_fill;
      case 6:
      case 7:
        return CupertinoIcons.cloud_rain_fill;
      case 8:
        return CupertinoIcons.cloud_heavyrain_fill;
      case 9:
      case 10:
        return CupertinoIcons.cloud_bolt_rain_fill;
      case 11:
      case 12:
        return CupertinoIcons.snow;
      case 13:
      case 14:
        return CupertinoIcons.cloud_fog_fill;
      default:
        return isNight
            ? CupertinoIcons.cloud_moon_fill
            : CupertinoIcons.cloud_sun_fill;
    }
  }

  /// Visuals for authentic Apple-styled weather representation.
  static AppleWeatherVisuals getAppleWeatherVisuals(
    dynamic code, {
    bool? forceNight,
  }) {
    final (c, rawNight) = _parseCode(code);
    final isNight = forceNight ?? rawNight;

    switch (c) {
      case 1: // Serè
        return AppleWeatherVisuals(
          icon: isNight
              ? CupertinoIcons.moon_stars_fill
              : CupertinoIcons.sun_max_fill,
          primaryColor: isNight
              ? const Color(0xFFC7D2FE)
              : const Color(0xFFFFB020),
          secondaryColor: isNight
              ? const Color(0xFF818CF8)
              : const Color(0xFFFF8800),
          ambientGlow: isNight
              ? const Color(0x306366F1)
              : const Color(0x40FF9800),
          label: 'Serè',
        );
      case 2: // Poc ennuvolat
      case 20: // Núvols alts
        return AppleWeatherVisuals(
          icon: isNight
              ? CupertinoIcons.cloud_moon_fill
              : CupertinoIcons.cloud_sun_fill,
          primaryColor: isNight
              ? const Color(0xFFC7D2FE)
              : const Color(0xFFFFCC00),
          secondaryColor: const Color(0xFFCBD5E1),
          ambientGlow: isNight
              ? const Color(0x256366F1)
              : const Color(0x30FFB300),
          label: c == 20 ? 'Núvols alts' : 'Poc ennuvolat',
        );
      case 3: // Mig ennuvolat
        return AppleWeatherVisuals(
          icon: isNight
              ? CupertinoIcons.cloud_moon_fill
              : CupertinoIcons.cloud_sun_fill,
          primaryColor: isNight
              ? const Color(0xFFA5B4FC)
              : const Color(0xFFFFD54F),
          secondaryColor: const Color(0xFF94A3B8),
          ambientGlow: const Color(0x253B82F6),
          label: 'Mig ennuvolat',
        );
      case 4: // Molt ennuvolat
      case 5: // Cobert
        return AppleWeatherVisuals(
          icon: CupertinoIcons.cloud_fill,
          primaryColor: const Color(0xFFE2E8F0),
          secondaryColor: const Color(0xFF94A3B8),
          ambientGlow: const Color(0x2064748B),
          label: c == 5 ? 'Cobert' : 'Molt ennuvolat',
        );
      case 6: // Pluja feble
      case 7: // Ruixat
        return AppleWeatherVisuals(
          icon: CupertinoIcons.cloud_rain_fill,
          primaryColor: const Color(0xFF38BDF8),
          secondaryColor: const Color(0xFF60A5FA),
          ambientGlow: const Color(0x350284C7),
          label: c == 6 ? 'Pluja feble' : 'Ruixats',
        );
      case 8: // Pluja moderada / forta
        return AppleWeatherVisuals(
          icon: CupertinoIcons.cloud_heavyrain_fill,
          primaryColor: const Color(0xFF007AFF),
          secondaryColor: const Color(0xFF38BDF8),
          ambientGlow: const Color(0x40007AFF),
          label: 'Pluja intensa',
        );
      case 9: // Tempesta
      case 10: // Tempesta amb calamarsa
        return AppleWeatherVisuals(
          icon: CupertinoIcons.cloud_bolt_rain_fill,
          primaryColor: const Color(0xFFFFCC00),
          secondaryColor: const Color(0xFF38BDF8),
          ambientGlow: const Color(0x40EAB308),
          label: c == 10 ? 'Tempesta i calamarsa' : 'Tempesta',
        );
      case 11: // Neu feble
      case 12: // Nevada moderada
        return AppleWeatherVisuals(
          icon: CupertinoIcons.snow,
          primaryColor: const Color(0xFFE0F2FE),
          secondaryColor: const Color(0xFFBAE6FD),
          ambientGlow: const Color(0x3038BDF8),
          label: 'Nevada',
        );
      case 13: // Boira
      case 14: // Boirina
        return AppleWeatherVisuals(
          icon: CupertinoIcons.cloud_fog_fill,
          primaryColor: const Color(0xFFCBD5E1),
          secondaryColor: const Color(0xFF94A3B8),
          ambientGlow: const Color(0x2094A3B8),
          label: c == 14 ? 'Boirina' : 'Boira',
        );
      default:
        return AppleWeatherVisuals(
          icon: isNight
              ? CupertinoIcons.cloud_moon_fill
              : CupertinoIcons.cloud_sun_fill,
          primaryColor: isNight
              ? const Color(0xFFC7D2FE)
              : const Color(0xFFFFB020),
          secondaryColor: const Color(0xFFCBD5E1),
          ambientGlow: const Color(0x25007AFF),
          label: 'Variable',
        );
    }
  }

  /// Catalan description for common sky state codes.
  static String getConditionDescription(dynamic code) {
    return getAppleWeatherVisuals(code).label;
  }

  /// Wind direction from degrees (0..360) to Catalan cardinal and arrow.
  static ({String cardinal, String arrow}) formatWindDirection(int? degrees) {
    if (degrees == null) return (cardinal: '--', arrow: '•');
    const cardinals = ['N', 'NE', 'E', 'SE', 'S', 'SO', 'O', 'NO'];
    const arrows = ['↓', '↙', '←', '↖', '↑', '↗', '→', '↘'];
    final idx = ((degrees + 22.5) % 360 ~/ 45);
    return (cardinal: cardinals[idx], arrow: arrows[idx]);
  }

  /// Apparent temperature / feels like in Celsius.
  static double calculateFeelsLike(
    double tempC,
    double windKmh,
    double? humidity,
  ) {
    // Wind chill (JAG/TI) for cold weather
    if (tempC <= 10.0 && windKmh >= 4.8) {
      final v016 = math.pow(windKmh, 0.16);
      return 13.12 + 0.6215 * tempC - 11.37 * v016 + 0.3965 * tempC * v016;
    }
    // Humidex / Australian Apparent Temp for warm weather
    if (tempC >= 20.0 && humidity != null) {
      final h = humidity / 100.0;
      final e = 6.105 * math.exp((17.27 * tempC) / (237.7 + tempC)) * h;
      return tempC + 0.33 * e - 0.70 * (windKmh / 3.6) - 4.0;
    }
    // Moderate conditions
    return tempC - (windKmh > 12.0 ? (windKmh - 12.0) * 0.08 : 0.0);
  }

  /// Dew point in Celsius (Magnus-Tetens formula).
  static double? calculateDewPoint(double tempC, double? humidity) {
    if (humidity == null || humidity <= 0) return null;
    const a = 17.27;
    const b = 237.7;
    final alpha = ((a * tempC) / (b + tempC)) + math.log(humidity / 100.0);
    return (b * alpha) / (a - alpha);
  }

  /// Beaufort scale short qualitative description in Catalan.
  static String getWindDescription(double speedKmh) {
    if (speedKmh < 5) return 'Calma';
    if (speedKmh < 12) return 'Ventolina suau';
    if (speedKmh < 20) return 'Vent fluix';
    if (speedKmh < 29) return 'Vent moderat';
    if (speedKmh < 39) return 'Vent sostingut';
    if (speedKmh < 50) return 'Vent fresquet fort';
    if (speedKmh < 62) return 'Vent molt fort';
    return 'Temporal de vent';
  }
}
