/// Samples MeteoCat radar and adveccio (nowcast) tiles at a single point
/// (RAIN_ALERT_PLAN.md §2.2). Instead of rendering the full map layer, each
/// check downloads only the 1–2 tiles containing the monitored point at
/// zoom 9 and reduces them to small intensity patches for the engine.
library;

import 'dart:isolate';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/geo_math.dart';
import '../../../domain/entities/app_entities.dart';
import '../../../domain/usecases/rain_alert_types.dart';
import '../meteocat_remote_datasource.dart';

/// Runs in a background isolate: decodes the raw radar tile PNGs and samples
/// the (2r+1)×(2r+1) intensity patch centered at (centerX, centerY). PNG
/// decoding with package:image is too expensive for the UI isolate; when this
/// sampler runs on the main isolate (foreground rain-alert checks) it would
/// jank the radar map on every check. Empty list when nothing decodes.
List<double> _decodeAndSamplePatch(
  Map<String, Uint8List> rawTiles,
  double centerX,
  double centerY,
  int r,
) {
  final tiles = <String, img.Image>{};
  rawTiles.forEach((key, bytes) {
    try {
      final decoded = img.decodePng(bytes);
      if (decoded != null) tiles[key] = decoded;
    } catch (_) {
      // Undecodable tiles are simply absent from the patch.
    }
  });
  if (tiles.isEmpty) return const [];

  double sample(int gx, int gy) {
    final tx = (gx / 256).floor();
    final ty = (gy / 256).floor();
    final tile = tiles['$tx/$ty'];
    if (tile == null) return 0.0;
    final lx = (gx - tx * 256).floor().clamp(0, tile.width - 1);
    final ly = (gy - ty * 256).floor().clamp(0, tile.height - 1);
    final pixel = tile.getPixel(lx, ly);
    return GeoMath.rgbaToRainIntensity(
      pixel.r.toInt(),
      pixel.g.toInt(),
      pixel.b.toInt(),
      pixel.a.toInt(),
    );
  }

  final size = 2 * r + 1;
  final values = List<double>.filled(size * size, 0.0);
  for (var j = 0; j < size; j++) {
    for (var i = 0; i < size; i++) {
      values[j * size + i] = sample(
        (centerX - r + i).round(),
        (centerY - r + j).round(),
      );
    }
  }
  return values;
}

class RadarPointSampler {
  final Dio _dio;
  final MeteocatRemoteDataSource _timestampProbe;

  /// Web-mercator zoom used for point sampling (~230 m/px in Catalonia).
  final int zoom;

  /// Half side of the sampled patch, in pixels. 12 → a 25×25 patch (~5.7 km).
  final int patchRadius;

  RadarPointSampler({Dio? dio, this.zoom = 9, this.patchRadius = 12})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 5),
              receiveTimeout: const Duration(seconds: 5),
              responseType: ResponseType.bytes,
              headers: {'User-Agent': 'RadarCAT-Flutter/1.0'},
            ),
          ),
      _timestampProbe = MeteocatRemoteDataSource(dio: dio);

  /// Fetches the newest [frameCount] observed radar patches around [point].
  /// Frames that fail to download are skipped; an empty list means the check
  /// must not fire (plan §3.4: missing data never triggers alerts).
  Future<List<RadarPatch>> fetchObservedPatches(
    LatLng point, {
    int frameCount = 4,
    DateTime? now,
  }) async {
    final latest = await _timestampProbe.findLatestAvailableTimestamp(
      RadarMode.rain,
    );
    if (latest == null) return const [];

    final frames = List.generate(
      frameCount,
      (i) =>
          latest.subtract(Duration(minutes: AppConstants.intervalMinutes * i)),
    );

    final patches = <RadarPatch>[];
    for (final frame in frames) {
      final patch = await _fetchPatch(
        point: point,
        timestampUtc: frame,
        urlBuilder: (z, x, yTms) => GeoMath.formatMeteocatTileUrl(
          template: AppConstants.rainUrlTemplate,
          dateUtc: frame,
          z: z,
          x: x,
          yTms: yTms,
        ),
      );
      if (patch != null) patches.add(patch);
    }
    return patches;
  }

  /// Fetches the MeteoCat adveccio nowcast patches for the next hour after
  /// [baseUtc] (the newest observed frame). Returns only the frames that
  /// actually exist on the tile server.
  Future<List<RadarPatch>> fetchAdveccioPatches(
    LatLng point, {
    required DateTime baseUtc,
    int horizons = 10,
  }) async {
    final futures = <Future<RadarPatch?>>[];
    for (var i = 1; i <= horizons; i++) {
      final target = baseUtc.add(
        Duration(minutes: AppConstants.intervalMinutes * i),
      );
      futures.add(
        _fetchPatch(
          point: point,
          timestampUtc: target,
          urlBuilder: (z, x, yTms) => GeoMath.formatMeteocatAdveccioTileUrl(
            template: AppConstants.adveccioUrlTemplate,
            baseDateUtc: baseUtc,
            targetDateUtc: target,
            z: z,
            x: x,
            yTms: yTms,
          ),
        ),
      );
    }
    final results = await futures.wait;
    return results.whereType<RadarPatch>().toList();
  }

  /// Downloads the tiles covering the patch box and reduces them to a
  /// [RadarPatch] centered on [point]. Null when the frame does not exist
  /// or cannot be decoded.
  Future<RadarPatch?> _fetchPatch({
    required LatLng point,
    required DateTime timestampUtc,
    required String Function(int z, int x, int yTms) urlBuilder,
  }) async {
    try {
      final frac = GeoMath.latLngToTileFrac(
        point.latitude,
        point.longitude,
        zoom,
      );
      final centerX = frac.x * 256.0;
      final centerY = frac.y * 256.0;
      final r = patchRadius;

      // Tiles overlapped by the patch box (1–4).
      final neededTiles = <String>{};
      for (final gx in [centerX - r, centerX + r]) {
        for (final gy in [centerY - r, centerY + r]) {
          final tx = (gx / 256).floor();
          final ty = (gy / 256).floor();
          neededTiles.add('$tx/$ty');
        }
      }

      // Download raw tile bytes concurrently; decode + sample on a background
      // isolate (see [_decodeAndSamplePatch]).
      final rawTiles = <String, Uint8List>{};
      await Future.wait(
        neededTiles.map((key) async {
          final parts = key.split('/');
          final tx = int.parse(parts[0]);
          final ty = int.parse(parts[1]);
          if (ty < 0 || ty >= (1 << zoom) || tx < 0 || tx >= (1 << zoom)) {
            return;
          }
          final url = urlBuilder(zoom, tx, GeoMath.tmsY(ty, zoom));
          try {
            final response = await _dio.get<List<int>>(url);
            if (response.statusCode == 200 && response.data != null) {
              rawTiles[key] = Uint8List.fromList(response.data!);
            }
          } catch (_) {
            // Missing frames are simply absent from the result.
          }
        }),
      );
      if (rawTiles.isEmpty) return null;

      final values = await Isolate.run(
        () => _decodeAndSamplePatch(rawTiles, centerX, centerY, r),
      );
      if (values.isEmpty) return null;

      final size = 2 * r + 1;
      return RadarPatch(
        timestampUtc: timestampUtc,
        size: size,
        intensity: values,
      );
    } catch (_) {
      return null;
    }
  }
}
