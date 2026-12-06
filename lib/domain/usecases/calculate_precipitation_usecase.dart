import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/geo_math.dart';
import '../../data/datasources/meteocat_remote_datasource.dart';
import '../entities/app_entities.dart';

/// Decodes every radar tile PNG and samples the rain intensity at ([px], [py])
/// in one background-isolate pass. Decoding 11 PNGs with package:image costs
/// tens of milliseconds per frame on the UI isolate — enough to drop frames
/// on every map tap — so this must never run on the main isolate.
/// Returns (intensities, missingCount): a frame is missing when its bytes are
/// absent or undecodable (a decoded pixel can legitimately be 0.0).
(List<double>, int) _decodeAndSampleTiles(
  List<Uint8List?> tileBytes,
  int px,
  int py,
) {
  final intensities = List<double>.filled(tileBytes.length, 0.0);
  var missing = 0;
  for (var i = 0; i < tileBytes.length; i++) {
    final bytes = tileBytes[i];
    if (bytes == null || bytes.isEmpty) {
      missing++;
      continue;
    }
    try {
      final decoded = img.decodePng(bytes);
      if (decoded == null) {
        missing++;
        continue;
      }
      final pixel = decoded.getPixelSafe(px, py);
      intensities[i] = GeoMath.rgbaToRainIntensity(
        pixel.r.toInt(),
        pixel.g.toInt(),
        pixel.b.toInt(),
        pixel.a.toInt(),
      );
    } catch (_) {
      // Corrupt frames count as missing and stay at 0.0.
      missing++;
    }
  }
  return (intensities, missing);
}

class CalculatePrecipitationUseCase {
  final MeteocatRemoteDataSource _dataSource;

  CalculatePrecipitationUseCase({MeteocatRemoteDataSource? dataSource})
    : _dataSource = dataSource ?? MeteocatRemoteDataSource();

  Future<PrecipPointResult> execute(LatLng point) async {
    final latestRain = await _dataSource.findLatestAvailableTimestamp(
      RadarMode.rain,
    );
    if (latestRain == null) {
      throw Exception("No s'han trobat dades recents del radar de pluja.");
    }

    const z = AppConstants.radarNativeZoom; // Zoom 7
    final tileFrac = GeoMath.latLngToTileFrac(
      point.latitude,
      point.longitude,
      z,
    );
    final xtile = tileFrac.tileX;
    final ytile = tileFrac.tileY;
    final px = tileFrac.pixelX;
    final py = tileFrac.pixelY;
    final ytileTms = GeoMath.tmsY(ytile, z);

    final frameCount = AppConstants.accumFrameCount; // 11 frames = 1 hour
    final dates = <DateTime>[];
    for (var i = frameCount - 1; i >= 0; i--) {
      dates.add(
        latestRain.subtract(
          Duration(minutes: i * AppConstants.intervalMinutes),
        ),
      );
    }

    // Fetch tiles concurrently (network on the main isolate is fine — the
    // expensive part, PNG decoding, runs in the isolate below).
    final tileBytes = await Future.wait(
      dates.map((date) async {
        final url = GeoMath.formatMeteocatTileUrl(
          template: AppConstants.rainUrlTemplate,
          dateUtc: date,
          z: z,
          x: xtile,
          yTms: ytileTms,
        );
        try {
          return await _dataSource.fetchTileBytes(url);
        } catch (_) {
          return null;
        }
      }),
    );

    final (intensities, missingCount) = await Isolate.run(
      () => _decodeAndSampleTiles(tileBytes, px, py),
    );

    // Trapezoidal numerical integration
    final cumulative = GeoMath.integrateTrapezoidal(
      intensities,
      AppConstants.intervalMinutes,
    );
    final totalMm = cumulative.isNotEmpty ? cumulative.last : 0.0;

    // Build 10-minute interpolated series for fl_chart
    final totalMinutes =
        (frameCount - 1) * AppConstants.intervalMinutes; // 60 minutes
    final series = <PrecipPointSeries>[];

    for (var t = 0; t <= totalMinutes; t += 10) {
      final value = GeoMath.interpolateCumulative(
        cumulative,
        t.toDouble(),
        AppConstants.intervalMinutes.toDouble(),
      );
      final labelDate = dates.first.add(Duration(minutes: t));
      series.add(
        PrecipPointSeries(
          time: labelDate.toLocal(),
          cumulativeMm: (value * 10).roundToDouble() / 10.0,
        ),
      );
    }

    return PrecipPointResult(
      point: point,
      totalMm: (totalMm * 10).roundToDouble() / 10.0,
      incomplete: missingCount > 0,
      series: series,
    );
  }
}
