import 'package:flutter/cupertino.dart';

/// Helper for resolving Meteocat weather symbols and icons.
class WeatherSymbolHelper {
  WeatherSymbolHelper._();

  static const String baseEstatCelUrl =
      'https://static-m.meteo.cat/assets-w3/images/meteors/estatcel/';

  /// Returns the official Meteocat PNG icon URL for an estat del cel code.
  static String getEstatCelUrl(dynamic code) {
    var c = code?.toString().trim() ?? '1';
    if (c.startsWith('//')) {
      c = 'https:$c';
    }
    // If it's already an SVG url or full url, replace .svg with .png if needed
    if (c.contains('http') || c.contains('.svg') || c.contains('.png')) {
      return c.replaceAll('.svg', '.png');
    }
    // Clean any non-alphanumeric except suffix 'n'
    c = c.replaceAll(RegExp(r'[^\w]'), '');
    if (c.isEmpty) c = '1';
    return '$baseEstatCelUrl$c.png';
  }

  /// Fallback Cupertino icon for an estat del cel code.
  static IconData getFallbackIcon(dynamic code) {
    final c = int.tryParse(code?.toString().replaceAll(RegExp(r'\D'), '') ?? '') ?? 1;
    switch (c) {
      case 1:
        return CupertinoIcons.sun_max_fill;
      case 2:
      case 20:
        return CupertinoIcons.cloud_sun_fill;
      case 3:
      case 4:
        return CupertinoIcons.cloud_fill;
      case 5:
      case 6:
      case 7:
      case 8:
        return CupertinoIcons.cloud_rain_fill;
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
        return CupertinoIcons.cloud_sun_fill;
    }
  }

  /// Catalan description for common sky state codes.
  static String getConditionDescription(dynamic code) {
    final c = int.tryParse(code?.toString().replaceAll(RegExp(r'\D'), '') ?? '') ?? 1;
    switch (c) {
      case 1:
        return 'Serè';
      case 2:
        return 'Poc ennuvolat';
      case 3:
        return 'Mig ennuvolat';
      case 4:
        return 'Molt ennuvolat';
      case 5:
        return 'Cobert';
      case 6:
      case 7:
        return 'Pluja feble';
      case 8:
        return 'Pluja moderada';
      case 9:
      case 10:
        return 'Tempesta';
      case 11:
      case 12:
        return 'Neu';
      case 13:
      case 14:
        return 'Boira';
      case 20:
        return 'Núvols alts';
      default:
        return 'Variable';
    }
  }
}
