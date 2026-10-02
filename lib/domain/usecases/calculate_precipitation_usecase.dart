import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/geo_math.dart';
import '../../data/datasources/meteocat_remote_datasource.dart';
import '../entities/app_entities.dart';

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

    // Fetch and process tiles concurrently
    var missingCount = 0;
    final intensities = await Future.wait(
      dates.map((date) async {
        final url = GeoMath.formatMeteocatTileUrl(
          template: AppConstants.rainUrlTemplate,
          dateUtc: date,
          z: z,
          x: xtile,
          yTms: ytileTms,
        );

        final bytes = await _dataSource.fetchTileBytes(url);
        if (bytes == null || bytes.isEmpty) {
          missingCount++;
          return 0.0;
        }

        try {
          final decoded = img.decodePng(bytes);
          if (decoded == null) {
            missingCount++;
            return 0.0;
          }

          final pixel = decoded.getPixelSafe(px, py);
          final r = pixel.r.toInt();
          final g = pixel.g.toInt();
          final b = pixel.b.toInt();
          final a = pixel.a.toInt();

          return GeoMath.rgbaToRainIntensity(r, g, b, a);
        } catch (_) {
          missingCount++;
          return 0.0;
        }
      }),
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
