import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/data/models/geojson_layer_data.dart';
import 'package:radarcat/data/models/radar_frame.dart';
import 'package:radarcat/domain/entities/app_entities.dart';

void main() {
  group('RadarFrame Model', () {
    test('formats local display and URL templates', () {
      final dateUtc = DateTime.utc(2026, 8, 25, 12, 30);
      final frame = RadarFrame(dateUtc);

      expect(frame.dateUtc, equals(dateUtc));
      expect(frame.formattedDisplay, isNotEmpty);
      expect(frame.rainTileUrlTemplate, contains('2026/08/25/12/30'));
      expect(frame.snowTileUrlTemplate, contains('2026/08/25/12/30'));
      expect(frame.eumetsatIsoTime, contains('2026-08-25T12:30:00Z'));
    });
  });

  group('GeoJsonLayerData Model', () {
    test('parses Polygon features and computes centroids', () {
      final sampleJson = {
        'features': [
          {
            'type': 'Feature',
            'properties': {'nomcomar': 'Osona'},
            'geometry': {
              'type': 'Polygon',
              'coordinates': [
                [
                  [2.0, 41.8],
                  [2.4, 41.8],
                  [2.4, 42.0],
                  [2.0, 42.0],
                  [2.0, 41.8],
                ]
              ]
            }
          }
        ]
      };

      final layerData = GeoJsonLayerData.fromJson(sampleJson);
      expect(layerData.features.length, equals(1));
      final feature = layerData.features.first;
      expect(feature.name, equals('Osona'));
      expect(feature.centroid.latitude, closeTo(41.9, 0.1));
      expect(feature.centroid.longitude, closeTo(2.2, 0.1));
      expect(feature.rings.first.points.length, equals(5));
    });
  });

  group('LayerSettings Entity', () {
    test('copyWith updates fields while preserving defaults', () {
      const initial = LayerSettings();
      expect(initial.radarOpacity, equals(0.50));
      expect(initial.basemap, equals(BasemapType.carto));

      final updated = initial.copyWith(
        radarOpacity: 0.85,
        basemap: BasemapType.google,
        satelliteEnabled: true,
      );

      expect(updated.radarOpacity, equals(0.85));
      expect(updated.basemap, equals(BasemapType.google));
      expect(updated.satelliteEnabled, isTrue);
      expect(updated.comarquesOpacity, equals(0.50));
    });
  });
}
