import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:radarcat/data/models/geojson_layer_data.dart';
import 'package:radarcat/data/models/radar_frame.dart';
import 'package:radarcat/data/repositories/radar_repository_impl.dart';
import 'package:radarcat/domain/entities/app_entities.dart';
import 'package:radarcat/main.dart';
import 'package:radarcat/presentation/providers/layers_providers.dart';
import 'package:radarcat/presentation/providers/location_providers.dart';
import 'package:radarcat/presentation/providers/radar_providers.dart';
import 'package:radarcat/presentation/screens/radar_screen.dart';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:radarcat/presentation/providers/favorites_providers.dart';

class MockRadarRepository implements RadarRepository {
  @override
  Future<DateTime?> checkLatestTimestamp(RadarMode mode) async {
    return DateTime.utc(2026, 8, 25, 12, 0);
  }

  @override
  Future<List<RadarFrame>> fetchTimeline(
    RadarMode mode, {
    bool includePrediction = true,
  }) async {
    return [RadarFrame(DateTime.utc(2026, 8, 25, 12, 0))];
  }
}

void main() {
  setUp(() {
    dotenv.loadFromString(envString: 'CARTO=test');
  });

  testWidgets('RadarCatApp smoke test renders RadarScreen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          radarRepositoryProvider.overrideWithValue(MockRadarRepository()),
          timelineProvider.overrideWith(
            (ref) => TimelineNotifier(ref, autoPoll: false),
          ),
          comarquesDataProvider.overrideWith(
            (ref) async => const GeoJsonLayerData(features: []),
          ),
          municipisDataProvider.overrideWith(
            (ref) async => const GeoJsonLayerData(features: []),
          ),
          locationPermissionProvider.overrideWith((ref) async => false),
          favoritesStreamProvider.overrideWith((ref) => Stream.value([])),
        ],
        child: const RadarCatApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(find.byType(RadarScreen), findsOneWidget);
    expect(find.byType(RadarCatApp), findsOneWidget);

    final flutterMap = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(
      InteractiveFlag.hasFlag(
        flutterMap.options.interactionOptions.flags,
        InteractiveFlag.rotate,
      ),
      isFalse,
    );
    expect(
      InteractiveFlag.hasFlag(
        flutterMap.options.interactionOptions.flags,
        InteractiveFlag.drag,
      ),
      isTrue,
    );
    expect(
      InteractiveFlag.hasFlag(
        flutterMap.options.interactionOptions.flags,
        InteractiveFlag.pinchZoom,
      ),
      isTrue,
    );
    expect(flutterMap.options.initialRotation, equals(0.0));
  });

  testWidgets('RadarMapView suppresses basemap layer when satelliteEnabled is true', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          radarRepositoryProvider.overrideWithValue(MockRadarRepository()),
          layerSettingsProvider.overrideWith(
            (ref) => LayerSettingsNotifier()
              ..state = const LayerSettings(
                satelliteEnabled: true,
                cloudsOnly: false,
              ),
          ),
          timelineProvider.overrideWith(
            (ref) => TimelineNotifier(ref, autoPoll: false)
              ..state = TimelineState(
                frames: [RadarFrame(DateTime.utc(2026, 8, 25, 12, 0))],
                currentIndex: 0,
              ),
          ),
          comarquesDataProvider.overrideWith(
            (ref) async => const GeoJsonLayerData(features: []),
          ),
          municipisDataProvider.overrideWith(
            (ref) async => const GeoJsonLayerData(features: []),
          ),
          locationPermissionProvider.overrideWith((ref) async => false),
          favoritesStreamProvider.overrideWith((ref) => Stream.value([])),
        ],
        child: const RadarCatApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // When satelliteEnabled is true:
    // Basemap tile layer (Carto) must NOT be present
    final tileLayers = tester.widgetList<TileLayer>(find.byType(TileLayer)).toList();
    final hasCartoBasemap = tileLayers.any((t) => t.urlTemplate?.contains('cartocdn') ?? false);
    expect(hasCartoBasemap, isFalse);

    // Satellite tile layer must be present with WMS options for EUMETSAT
    final hasSatelliteWms = tileLayers.any(
      (t) => t.wmsOptions?.baseUrl.contains('view.eumetsat.int') ?? false,
    );
    expect(hasSatelliteWms, isTrue);
  });
}
