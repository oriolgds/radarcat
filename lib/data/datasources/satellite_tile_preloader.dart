import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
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
    final latRadNorth =
        (bounds.north.clamp(-85.05112878, 85.05112878)) * math.pi / 180.0;
    final latRadSouth =
        (bounds.south.clamp(-85.05112878, 85.05112878)) * math.pi / 180.0;

    final yMin =
        ((1.0 -
                    math.log(
                          math.tan(latRadNorth) + (1.0 / math.cos(latRadNorth)),
                        ) /
                        math.pi) /
                2.0 *
                n)
            .floor()
            .clamp(0, n - 1);
    final yMax =
        ((1.0 -
                    math.log(
                          math.tan(latRadSouth) + (1.0 / math.cos(latRadSouth)),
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
  /// across the given [tileCoordinates], ordered by priority:
  /// 1. Current frame first (or latest observation frame if [currentIsoTime] is provided).
  /// 2. Remaining observation frames ordered from newest to oldest.
  /// 3. Within each frame, tiles are sorted from center outwards.
  static List<String> generateUrlsForFrames({
    required List<TileCoordinates> tileCoordinates,
    required List<RadarFrame> frames,
    String? currentIsoTime,
  }) {
    if (tileCoordinates.isEmpty || frames.isEmpty) return const [];

    final obsFrames = frames.where((f) => !f.isPrediction).toList();
    if (obsFrames.isEmpty) return const [];

    // Order unique ISO times: current/latest first, then descending by date
    final orderedIsoTimes = <String>[];
    if (currentIsoTime != null && currentIsoTime.isNotEmpty) {
      orderedIsoTimes.add(currentIsoTime);
    }
    for (final frame in obsFrames.reversed) {
      final iso = frame.eumetsatIsoTime;
      if (!orderedIsoTimes.contains(iso)) {
        orderedIsoTimes.add(iso);
      }
    }

    // Sort tileCoordinates from center outwards so the visible center loads first
    final sortedCoords = List<TileCoordinates>.from(tileCoordinates);
    if (sortedCoords.isNotEmpty) {
      final centerX =
          sortedCoords.map((c) => c.x).reduce((a, b) => a + b) /
          sortedCoords.length;
      final centerY =
          sortedCoords.map((c) => c.y).reduce((a, b) => a + b) /
          sortedCoords.length;

      sortedCoords.sort((a, b) {
        final distA =
            (a.x - centerX) * (a.x - centerX) +
            (a.y - centerY) * (a.y - centerY);
        final distB =
            (b.x - centerX) * (b.x - centerX) +
            (b.y - centerY) * (b.y - centerY);
        return distA.compareTo(distB);
      });
    }

    final urls = <String>[];
    for (final isoTime in orderedIsoTimes) {
      final wms = WMSTileLayerOptions(
        baseUrl: 'https://view.eumetsat.int/geoserver/wms?',
        layers: const [AppConstants.eumetsatLayer],
        format: 'image/png',
        version: '1.3.0',
        transparent: true,
        otherParameters: {'time': isoTime},
      );

      for (final coord in sortedCoords) {
        urls.add(wms.getUrl(coord, 256, false));
      }
    }
    return urls;
  }

  /// Concurrently downloads and caches the given [urls] in disk and memory,
  /// and pre-warms Flutter's decoded GPU texture cache.
  static Future<void> prefetchAndPrewarm(
    List<String> urls, {
    int concurrency = 16,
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

    // Pre-warm Flutter's decoded GPU image cache. Resolving every frame's
    // tiles in one loop triggered a synchronous PNG-decode burst on the UI
    // isolate right as satellite playback starts — stagger in batches
    // (plan §4.2).
    for (var i = 0; i < urls.length; i++) {
      if (isCancelled?.call() == true) return;
      CachedTileImageProvider(
        url: urls[i],
        sourceKey: 'eumetsat',
      ).resolve(ImageConfiguration.empty);
      if (i % 12 == 11) {
        await Future<void>.delayed(const Duration(milliseconds: 12));
      }
    }
  }
}
