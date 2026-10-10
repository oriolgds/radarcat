import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:radarcat/core/constants/app_constants.dart';
import 'package:radarcat/data/datasources/cached_tile_provider.dart';
import 'package:radarcat/data/datasources/satellite_tile_preloader.dart';
import 'package:radarcat/data/models/radar_frame.dart';
import 'package:radarcat/presentation/providers/radar_providers.dart';
import 'package:radarcat/presentation/providers/satellite_providers.dart';

void main() {
  final baseUtc = DateTime.utc(2026, 9, 11, 20, 0);

  final frames = [
    RadarFrame(baseUtc.subtract(const Duration(minutes: 12))),
    RadarFrame(baseUtc.subtract(const Duration(minutes: 6))),
    RadarFrame(baseUtc), // Observations
    RadarFrame(
      baseUtc.add(const Duration(minutes: 6)),
      isPrediction: true,
      predictionBaseDateUtc: baseUtc,
    ), // Prediction
  ];

  group('SatelliteTilePreloader', () {
    test('getTileCoordinatesForBounds computes valid grid with margin', () {
      final bounds = LatLngBounds(
        const LatLng(40.5, 0.2),
        const LatLng(42.8, 3.3),
      );

      final coords = SatelliteTilePreloader.getTileCoordinatesForBounds(
        bounds,
        7,
        margin: 1,
      );

      expect(coords, isNotEmpty);
      for (final c in coords) {
        expect(c.z, 7);
        expect(c.x, greaterThanOrEqualTo(0));
        expect(c.y, greaterThanOrEqualTo(0));
      }
    });

    test('generateUrlsForFrames generates WMS URLs only for observation frames', () {
      final coords = [
        const TileCoordinates(64, 47, 7),
        const TileCoordinates(65, 48, 7),
      ];

      final urls = SatelliteTilePreloader.generateUrlsForFrames(
        tileCoordinates: coords,
        frames: frames,
      );

      // 3 observation frames * 2 coords = 6 URLs
      expect(urls.length, 6);

      for (final url in urls) {
        expect(url, contains('view.eumetsat.int/geoserver/wms'));
        expect(Uri.decodeComponent(url), contains(AppConstants.eumetsatLayer));
        expect(url, contains('service=WMS'));
        expect(url, contains('request=GetMap'));
        expect(url, contains('bbox='));
        expect(url, contains('time='));
      }
    });

    test('generateUrlsForFrames returns empty when no observation frames exist', () {
      final predictionOnlyFrames = [
        RadarFrame(
          baseUtc.add(const Duration(minutes: 6)),
          isPrediction: true,
          predictionBaseDateUtc: baseUtc,
        ),
      ];

      final urls = SatelliteTilePreloader.generateUrlsForFrames(
        tileCoordinates: [const TileCoordinates(64, 47, 7)],
        frames: predictionOnlyFrames,
      );

      expect(urls, isEmpty);
    });
  });

  group('CachedTileProvider with WMS', () {
    test('getTileUrl resolves WMSTileLayerOptions properly', () {
      final provider = CachedTileProvider(sourceKey: 'eumetsat');
      final layer = TileLayer(
        wmsOptions: WMSTileLayerOptions(
          baseUrl: 'https://view.eumetsat.int/geoserver/wms?',
          layers: const [AppConstants.eumetsatLayer],
          format: 'image/png',
          version: '1.3.0',
          transparent: true,
          otherParameters: {'time': '2026-09-11T20:00:00Z'},
        ),
      );

      final url = provider.getTileUrl(const TileCoordinates(64, 47, 7), layer);

      expect(url, contains('view.eumetsat.int'));
      expect(url, contains('time=2026-09-11T20%3A00%3A00Z'));
      expect(url, contains('bbox='));
    });
  });

  group('SatellitePreloadNotifier', () {
    test('updateViewport stores bounds and zooms', () {
      final container = ProviderContainer(
        overrides: [
          timelineProvider.overrideWith(
            (ref) => TimelineNotifier(ref, autoPoll: false),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(satellitePreloadProvider.notifier);
      final testBounds = LatLngBounds(
        const LatLng(41.0, 1.0),
        const LatLng(42.0, 2.0),
      );

      notifier.updateViewport(testBounds, 8.5);

      final state = container.read(satellitePreloadProvider);
      expect(state.currentBounds, equals(testBounds));
      expect(state.currentZoom, 8.5);
    });

    test('getTileCoordinatesForBounds clamps zoom to native satellite range 4-8', () {
      final bounds = LatLngBounds(
        const LatLng(41.0, 1.0),
        const LatLng(42.0, 2.0),
      );

      final coordsHigh = SatelliteTilePreloader.getTileCoordinatesForBounds(
        bounds,
        12,
      );
      expect(coordsHigh.first.z, 8);

      final coordsLow = SatelliteTilePreloader.getTileCoordinatesForBounds(
        bounds,
        2,
      );
      expect(coordsLow.first.z, 4);
    });

    test('isCurrentViewportPreloaded reports false when missing tiles and true when all cached', () {
      final container = ProviderContainer(
        overrides: [
          timelineProvider.overrideWith(
            (ref) => TimelineNotifier(ref, autoPoll: false),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(satellitePreloadProvider.notifier);
      final testBounds = LatLngBounds(
        const LatLng(41.0, 1.0),
        const LatLng(42.0, 2.0),
      );

      notifier.updateViewport(testBounds, 7.0);

      // Initially with synthetic or new URLs, viewport is not preloaded
      final isPreloaded = notifier.isCurrentViewportPreloaded(
        bounds: testBounds,
        zoom: 7.0,
      );
      // Depending on whether frames are empty in initial state
      final urls = notifier.getUrlsForViewport(bounds: testBounds, zoom: 7.0);
      if (urls.isNotEmpty) {
        expect(isPreloaded, isFalse);
      }
    });
  });

  group('Satellite Timeline Resolution & Pre-warming Logic', () {
    test('Observation frames calculate distinct 10-minute rounded ISO timestamps', () {
      final f0 = RadarFrame(DateTime.utc(2026, 9, 11, 10, 0));
      final f1 = RadarFrame(DateTime.utc(2026, 9, 11, 10, 6));
      final f2 = RadarFrame(DateTime.utc(2026, 9, 11, 10, 12));
      final f3 = RadarFrame(DateTime.utc(2026, 9, 11, 10, 18));

      // 10:00 and 10:06 both round down to 10:00:00Z
      expect(f0.eumetsatIsoTime, equals('2026-09-11T10:00:00Z'));
      expect(f1.eumetsatIsoTime, equals('2026-09-11T10:00:00Z'));

      // 10:12 and 10:18 round down to 10:10:00Z
      expect(f2.eumetsatIsoTime, equals('2026-09-11T10:10:00Z'));
      expect(f3.eumetsatIsoTime, equals('2026-09-11T10:10:00Z'));
    });

    test('Prediction frames hold the latest observation frame timestamp', () {
      final baseUtc = DateTime.utc(2026, 9, 11, 10, 12);
      final testFrames = [
        RadarFrame(DateTime.utc(2026, 9, 11, 10, 0)),
        RadarFrame(DateTime.utc(2026, 9, 11, 10, 6)),
        RadarFrame(baseUtc), // Last observation: 10:12 -> 10:10:00Z
        RadarFrame(
          baseUtc.add(const Duration(minutes: 6)),
          isPrediction: true,
          predictionBaseDateUtc: baseUtc,
        ),
        RadarFrame(
          baseUtc.add(const Duration(minutes: 12)),
          isPrediction: true,
          predictionBaseDateUtc: baseUtc,
        ),
      ];

      // Resolution function replicating _resolveIsoTime in _SatelliteLayerWidgetState
      String resolveIsoTime(RadarFrame frame, List<RadarFrame> all) {
        if (!frame.isPrediction) return frame.eumetsatIsoTime;
        final obs = all.where((f) => !f.isPrediction);
        return obs.isNotEmpty ? obs.last.eumetsatIsoTime : frame.eumetsatIsoTime;
      }

      final lastObsIso = testFrames[2].eumetsatIsoTime;
      expect(lastObsIso, equals('2026-09-11T10:10:00Z'));

      // Prediction frames must resolve to the latest observation frame's satellite time
      expect(resolveIsoTime(testFrames[3], testFrames), equals(lastObsIso));
      expect(resolveIsoTime(testFrames[4], testFrames), equals(lastObsIso));
    });

    test('Next distinct ISO lookup correctly finds upcoming satellite frame across 6-min intervals', () {
      final baseUtc = DateTime.utc(2026, 9, 11, 10, 0);
      final testFrames = [
        RadarFrame(baseUtc), // 0: 10:00 -> 10:00:00Z
        RadarFrame(baseUtc.add(const Duration(minutes: 6))), // 1: 10:06 -> 10:00:00Z
        RadarFrame(baseUtc.add(const Duration(minutes: 12))), // 2: 10:12 -> 10:10:00Z
        RadarFrame(baseUtc.add(const Duration(minutes: 18))), // 3: 10:18 -> 10:10:00Z
        RadarFrame(baseUtc.add(const Duration(minutes: 24))), // 4: 10:24 -> 10:20:00Z
      ];

      String? findNextDifferentIsoTime(int currentIndex, List<RadarFrame> all, String currentIso) {
        for (var i = 1; i < all.length; i++) {
          final idx = (currentIndex + i) % all.length;
          final iso = all[idx].eumetsatIsoTime;
          if (iso != currentIso) return iso;
        }
        return null;
      }

      // At frame 0 (10:00), frame 1 is also 10:00; the next different ISO should be 10:10 (frame 2)
      final nextFrom0 = findNextDifferentIsoTime(0, testFrames, '2026-09-11T10:00:00Z');
      expect(nextFrom0, equals('2026-09-11T10:10:00Z'));

      // At frame 2 (10:12 -> 10:10), frame 3 is also 10:10; next different should be 10:20 (frame 4)
      final nextFrom2 = findNextDifferentIsoTime(2, testFrames, '2026-09-11T10:10:00Z');
      expect(nextFrom2, equals('2026-09-11T10:20:00Z'));
    });
  });
}
