import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../core/constants/app_constants.dart';
import '../models/radar_frame.dart';
import 'cache/tile_cache_manager.dart';
import 'cached_tile_provider.dart';

/// High-performance engine to calculate, prefetch, and pre-warm EUMETSAT satellite WMS tiles
/// for smooth 60/120 FPS timeline animation playback.
class SatelliteTilePreloader {
  SatelliteTilePreloader._();

  /// Calculates the grid of [TileCoordinates] covering a [LatLngBounds] at a given [zoom] level,
  /// with an optional [margin] in tiles around the boundary to ensure smooth panning.
  static List<TileCoordinates> getTileCoordinatesForBounds(
    LatLngBounds bounds,
    int zoom, {
    int margin = 1,
  }) {
    final z = zoom.clamp(4, 8);
    final n = 1 << z;

    final xMin = ((bounds.west + 180.0) / 360.0 * n).floor().clamp(0, n - 1);
    final xMax = ((bounds.east + 180.0) / 360.0 * n).floor().clamp(0, n - 1);

    // Latitude to Tile Y (Spherical Mercator)
    final latRadNorth = (bounds.north.clamp(-85.05112878, 85.05112878)) *
        math.pi /
        180.0;
    final latRadSouth = (bounds.south.clamp(-85.05112878, 85.05112878)) *
        math.pi /
        180.0;

    final yMin =
        ((1.0 -
                        math.log(
                              math.tan(latRadNorth) +
                                  (1.0 / math.cos(latRadNorth)),
                            ) /
                            math.pi) /
                    2.0 *
                    n)
            .floor()
            .clamp(0, n - 1);
    final yMax =
        ((1.0 -
                        math.log(
                              math.tan(latRadSouth) +
                                  (1.0 / math.cos(latRadSouth)),
                            ) /
                            math.pi) /
                    2.0 *
                    n)
            .floor()
            .clamp(0, n - 1);

    final xStart = (xMin - margin).clamp(0, n - 1);
    final xEnd = (xMax + margin).clamp(0, n - 1);
    final yStart = (yMin - margin).clamp(0, n - 1);
    final yEnd = (yMax + margin).clamp(0, n - 1);

    final coords = <TileCoordinates>[];
    for (var x = xStart; x <= xEnd; x++) {
      for (var y = yStart; y <= yEnd; y++) {
        coords.add(TileCoordinates(x, y, z));
      }
    }
    return coords;
  }

  /// Generates the full set of EUMETSAT WMS GetMap URLs for all observation frames
  /// across the given [tileCoordinates].
  static List<String> generateUrlsForFrames({
    required List<TileCoordinates> tileCoordinates,
    required List<RadarFrame> frames,
  }) {
    if (tileCoordinates.isEmpty || frames.isEmpty) return const [];

    final obsFrames = frames.where((f) => !f.isPrediction).toList();
    if (obsFrames.isEmpty) return const [];

    final uniqueIsoTimes = <String>{};
    for (final frame in obsFrames) {
      uniqueIsoTimes.add(frame.eumetsatIsoTime);
    }

    final urls = <String>[];
    for (final isoTime in uniqueIsoTimes) {
      final wms = WMSTileLayerOptions(
        baseUrl: 'https://view.eumetsat.int/geoserver/wms?',
        layers: const [AppConstants.eumetsatLayer],
        format: 'image/png',
        version: '1.3.0',
        transparent: true,
        otherParameters: {'time': isoTime},
      );

      for (final coord in tileCoordinates) {
        urls.add(wms.getUrl(coord, 256, false));
      }
    }
    return urls;
  }

  /// Concurrently downloads and caches the given [urls] in disk and memory,
  /// and pre-warms Flutter's decoded GPU texture cache.
  static Future<void> prefetchAndPrewarm(
    List<String> urls, {
    int concurrency = 12,
    bool Function()? isCancelled,
    void Function(int completed, int total)? onProgress,
  }) async {
    if (urls.isEmpty) return;

    await TileCacheManager.instance.prefetchTilesConcurrently(
      urls,
      concurrency: concurrency,
      sourceKey: 'eumetsat',
      isCancelled: isCancelled,
      onProgress: onProgress,
    );

    if (isCancelled?.call() == true) return;

    // Pre-warm Flutter's decoded GPU image cache
    for (final url in urls) {
      if (isCancelled?.call() == true) return;
      CachedTileImageProvider(
        url: url,
        sourceKey: 'eumetsat',
      ).resolve(ImageConfiguration.empty);
    }
  }
}
