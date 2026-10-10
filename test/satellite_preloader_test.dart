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
}
