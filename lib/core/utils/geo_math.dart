import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../constants/app_constants.dart';

class TileFracCoord {
  final double x;
  final double y;
  final double n;

  const TileFracCoord({required this.x, required this.y, required this.n});

  int get tileX => x.floor();
  int get tileY => y.floor();

  int get pixelX => ((x - tileX) * 256).floor().clamp(0, 255);
  int get pixelY => ((y - tileY) * 256).floor().clamp(0, 255);

  int get tmsY => (n.toInt() - 1 - tileY);
}

class GeoMath {
  GeoMath._();

  static final List<List<int>> _rainRgbList = AppConstants.rainHexColors.map((
    hex,
  ) {
    final clean = hex.replaceAll('#', '');
    final bigint = int.parse(clean, radix: 16);
    return [(bigint >> 16) & 255, (bigint >> 8) & 255, bigint & 255];
  }).toList();

  /// Converts latitude/longitude to fractional Web Mercator tile coordinates at a given zoom level.
  static TileFracCoord latLngToTileFrac(double lat, double lon, int z) {
    final n = math.pow(2.0, z).toDouble();
    final x = (lon + 180.0) / 360.0 * n;
    final latRad = lat * math.pi / 180.0;
    final y =
        (1.0 - math.log(math.tan(latRad) + 1.0 / math.cos(latRad)) / math.pi) /
        2.0 *
        n;
    return TileFracCoord(x: x, y: y, n: n);
  }

  /// Inverts tile Y coordinate for TMS scheme (y_tms = 2^z - 1 - y).
  static int tmsY(int y, int z) {
    final n = 1 << z;
    return n - 1 - y;
  }

  /// Converts fractional tile coordinates back to LatLng.
  static LatLng tileFracToLatLng(double x, double y, int z) {
    final n = math.pow(2.0, z).toDouble();
    final lon = (x / n) * 360.0 - 180.0;
    final latRad = math.atan(_sinh(math.pi * (1.0 - (2.0 * y) / n)));
    final lat = latRad * 180.0 / math.pi;
    return LatLng(lat, lon);
  }

  static double _sinh(double x) {
    return (math.exp(x) - math.exp(-x)) / 2.0;
  }

  /// Formats Meteocat tile URL with appropriate zero-padding.
  static String formatMeteocatTileUrl({
    required String template,
    required DateTime dateUtc,
    required int z,
    required int x,
    required int yTms,
  }) {
    String pad(int val, int len) => val.toString().padLeft(len, '0');

    var url = template;
    url = url.replaceAll('{any}', dateUtc.year.toString());
    url = url.replaceAll('{mes}', pad(dateUtc.month, 2));
    url = url.replaceAll('{dia}', pad(dateUtc.day, 2));
    url = url.replaceAll('{hora}', pad(dateUtc.hour, 2));
    url = url.replaceAll('{minut}', pad(dateUtc.minute, 2));
    url = url.replaceAll('{z}', pad(z, 2));
    url = url.replaceAll('{x}', pad(x, 3));
    url = url.replaceAll('{y}', pad(yTms, 3));
    return url;
  }

  /// Formats date URL for Meteocat base without tile coords.
  static String formatTemplateDate(String template, DateTime dateUtc) {
    String pad(int val, int len) => val.toString().padLeft(len, '0');

    var url = template;
    url = url.replaceAll('{any}', dateUtc.year.toString());
    url = url.replaceAll('{mes}', pad(dateUtc.month, 2));
    url = url.replaceAll('{dia}', pad(dateUtc.day, 2));
    url = url.replaceAll('{hora}', pad(dateUtc.hour, 2));
    url = url.replaceAll('{minut}', pad(dateUtc.minute, 2));
    return url;
  }

  /// Formats date URL for Meteocat advection prediction without tile coords.
  static String formatTemplateAdveccioDate(
    String template, {
    required DateTime baseDateUtc,
    required DateTime targetDateUtc,
  }) {
    String pad(int val, int len) => val.toString().padLeft(len, '0');

    var url = template;
    url = url.replaceAll('{anyPrediccio}', baseDateUtc.year.toString());
    url = url.replaceAll('{mesPrediccio}', pad(baseDateUtc.month, 2));
    url = url.replaceAll('{diaPrediccio}', pad(baseDateUtc.day, 2));
    url = url.replaceAll('{horaPrediccio}', pad(baseDateUtc.hour, 2));
    url = url.replaceAll('{minutPrediccio}', pad(baseDateUtc.minute, 2));
    url = url.replaceAll('{any}', targetDateUtc.year.toString());
    url = url.replaceAll('{mes}', pad(targetDateUtc.month, 2));
    url = url.replaceAll('{dia}', pad(targetDateUtc.day, 2));
    url = url.replaceAll('{hora}', pad(targetDateUtc.hour, 2));
    url = url.replaceAll('{minut}', pad(targetDateUtc.minute, 2));
    return url;
  }

  /// Formats Meteocat advection tile URL with appropriate zero-padding.
  static String formatMeteocatAdveccioTileUrl({
    required String template,
    required DateTime baseDateUtc,
    required DateTime targetDateUtc,
    required int z,
    required int x,
    required int yTms,
  }) {
    String pad(int val, int len) => val.toString().padLeft(len, '0');

    var url = formatTemplateAdveccioDate(
      template,
      baseDateUtc: baseDateUtc,
      targetDateUtc: targetDateUtc,
    );
    url = url.replaceAll('{z}', pad(z, 2));
    url = url.replaceAll('{x}', pad(x, 3));
    url = url.replaceAll('{y}', pad(yTms, 3));
    return url;
  }

  /// Rounds down a DateTime to the nearest interval (in minutes, UTC).
  static DateTime roundDownToInterval(DateTime date, int intervalMinutes) {
    final utc = date.toUtc();
    final mins = utc.minute;
    final roundedMins = mins - (mins % intervalMinutes);
    return DateTime.utc(
      utc.year,
      utc.month,
      utc.day,
      utc.hour,
      roundedMins,
      0,
      0,
    );
  }

  /// Converts RGBA pixel values to rain intensity (mm/h).
  static double rgbaToRainIntensity(int r, int g, int b, int a) {
    if (a < 25) return 0.0; // Transparent pixel = no rain

    var minDist = double.infinity;
    var bestIdx = 0;

    for (var i = 0; i < _rainRgbList.length; i++) {
      final c = _rainRgbList[i];
      final dr = r - c[0];
      final dg = g - c[1];
      final db = b - c[2];
      final dist = (dr * dr + dg * dg + db * db).toDouble();
      if (dist < minDist) {
        minDist = dist;
        bestIdx = i;
      }
    }

    return AppConstants.rainIntensityMmh[bestIdx];
  }

  /// Numerical trapezoidal integration of rain intensities across frames.
  /// Result is cumulative list of mm at each frame index.
  static List<double> integrateTrapezoidal(
    List<double> intensities,
    int intervalMinutes,
  ) {
    if (intensities.isEmpty) return [0.0];
    final cumulative = <double>[0.0];

    for (var i = 0; i < intensities.length - 1; i++) {
      final avgIntensity = (intensities[i] + intensities[i + 1]) / 2.0;
      final addition = avgIntensity * (intervalMinutes / 60.0);
      cumulative.add(cumulative.last + addition);
    }
    return cumulative;
  }

  /// Linearly interpolates cumulative mm at a specific minute offset.
  static double interpolateCumulative(
    List<double> cumulative,
    double tMinutes,
    double intervalMinutes,
  ) {
    if (cumulative.isEmpty) return 0.0;
    if (intervalMinutes <= 0) return cumulative.last;

    final idxFloat = tMinutes / intervalMinutes;
    final idx = idxFloat.floor();
    final frac = idxFloat - idx;

    if (idx >= cumulative.length - 1) return cumulative.last;
    if (idx < 0) return cumulative.first;

    return cumulative[idx] + (cumulative[idx + 1] - cumulative[idx]) * frac;
  }
}
