import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/data/models/geojson_layer_data.dart';
import 'package:radarcat/data/models/radar_frame.dart';
import 'package:radarcat/domain/entities/app_entities.dart';

void main() {
  group('RadarFrame Model', () {
    test('formats local display and URL templates for observation', () {
      final dateUtc = DateTime.utc(2026, 8, 25, 12, 30);
      final frame = RadarFrame(dateUtc);

      expect(frame.dateUtc, equals(dateUtc));
      expect(frame.isPrediction, isFalse);
      expect(frame.predictionBaseDateUtc, isNull);
      expect(frame.predictionOffsetMinutes, isNull);
      expect(frame.formattedDisplay, isNotEmpty);
      expect(frame.formattedDisplay, isNot(contains('Predicció')));
      expect(
        frame.rainTileUrlTemplate,
        contains('tiles/radar/2026/08/25/12/30'),
      );
      expect(
        frame.snowTileUrlTemplate,
        contains('tiles/plujaneu/2026/08/25/12/30'),
      );
      expect(frame.eumetsatIsoTime, contains('2026-08-25T12:30:00Z'));
    });

    test('formats local display and URL templates for prediction', () {
      final baseDate = DateTime.utc(2026, 9, 11, 18, 36);
      final targetDate = DateTime.utc(2026, 9, 11, 19, 6); // +30 min
      final frame = RadarFrame(
        targetDate,
        isPrediction: true,
        predictionBaseDateUtc: baseDate,
      );

      expect(frame.dateUtc, equals(targetDate));
      expect(frame.isPrediction, isTrue);
      expect(frame.predictionBaseDateUtc, equals(baseDate));
      expect(frame.predictionOffsetMinutes, equals(30));
      expect(frame.formattedDisplay, isNotEmpty);
      expect(frame.formattedFull, isNotEmpty);
      expect(
        frame.rainTileUrlTemplate,
        contains(
          'tiles/adveccio/2026/09/11/2026/09/11/18/36/19/06/{z}/000/000/{x}/000/000/{y}.png',
        ),
      );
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
                ],
              ],
            },
          },
        ],
      };

      final layerData = GeoJsonLayerData.fromJson(sampleJson);
      expect(layerData.features.length, equals(1));
      final feature = layerData.features.first;
      expect(feature.name, equals('Osona'));
      expect(feature.centroid.latitude, closeTo(41.9, 0.1));
      expect(feature.centroid.longitude, closeTo(2.2, 0.1));
      expect(feature.rings.first.points.length, equals(5));
      expect(layerData.borderLines.length, equals(1));
      expect(layerData.borderLines.first.length, equals(5));
    });

    test('extracts unique non-overlapping border lines between adjacent municipalities without duplicate shared borders', () {
      final adjacentJson = {
        'features': [
          {
            'type': 'Feature',
            'properties': {'NOM_MUNI': 'MuniA'},
            'geometry': {
              'type': 'Polygon',
              'coordinates': [
                [
                  [2.0, 41.0],
                  [2.5, 41.0],
                  [2.5, 41.5],
                  [2.0, 41.5],
                  [2.0, 41.0],
                ],
              ],
            },
          },
          {
            'type': 'Feature',
            'properties': {'NOM_MUNI': 'MuniB'},
            'geometry': {
              'type': 'Polygon',
              'coordinates': [
                [
                  [2.5, 41.0],
                  [3.0, 41.0],
                  [3.0, 41.5],
                  [2.5, 41.5],
                  [2.5, 41.0],
                ],
              ],
            },
          },
        ],
      };

      final layerData = GeoJsonLayerData.fromJson(adjacentJson);
      expect(layerData.features.length, equals(2));
      // 3 chains: shared border (1 edge) + outer A (3 edges) + outer B (3 edges) = 7 unique edges
      expect(layerData.borderLines.length, equals(3));
      final totalEdges = layerData.borderLines.fold(
        0,
        (sum, c) => sum + c.length - 1,
      );
      expect(totalEdges, equals(7)); // Deduplicated from 8 raw edges (4 + 4)

      // The shared dividing segment (2.5, 41.0) <-> (2.5, 41.5) appears in exactly one chain
      final sharedChain = layerData.borderLines.where(
        (c) =>
            c.length == 2 &&
            c.any((p) => p.longitude == 2.5 && p.latitude == 41.0) &&
            c.any((p) => p.longitude == 2.5 && p.latitude == 41.5),
      );
      expect(sharedChain.length, equals(1));
    });

    test(
      'prioritizes municipality name over parent comarca in ICGC features',
      () {
        final icgcMuniJson = {
          'features': [
            {
              'type': 'Feature',
              'properties': {
                'NOMMUNI': 'Abella de la Conca',
                'NOMCOMAR': 'Pallars Jussà',
                'CODIMUNI': '250019',
              },
              'geometry': {
                'type': 'Polygon',
                'coordinates': [
                  [
                    [1.0, 42.0],
                    [1.1, 42.0],
                    [1.1, 42.1],
                    [1.0, 42.1],
                    [1.0, 42.0],
                  ],
                ],
              },
            },
            {
              'type': 'Feature',
              'properties': {'NOMCOMAR': 'Osona', 'CODICOMAR': '24'},
              'geometry': {
                'type': 'Polygon',
                'coordinates': [
                  [
                    [2.0, 41.8],
                    [2.3, 41.8],
                    [2.3, 42.0],
                    [2.0, 42.0],
                    [2.0, 41.8],
                  ],
                ],
              },
            },
          ],
        };

        final layerData = GeoJsonLayerData.fromJson(icgcMuniJson);
        expect(layerData.features[0].name, equals('Abella de la Conca'));
        expect(layerData.features[1].name, equals('Osona'));
      },
    );

    test('extracts isolated enclave or island loop without junctions as closed border chain', () {
      final islandJson = {
        'features': [
          {
            'type': 'Feature',
            'properties': {'NOMMUNI': 'Illa'},
            'geometry': {
              'type': 'Polygon',
              'coordinates': [
                [
                  [3.0, 42.0],
                  [3.1, 42.0],
                  [3.1, 42.1],
                  [3.0, 42.1],
                  [3.0, 42.0],
                ],
              ],
            },
          },
        ],
      };

      final layerData = GeoJsonLayerData.fromJson(islandJson);
      expect(layerData.borderLines.length, equals(1));
      final chain = layerData.borderLines.first;
      // Traced as a closed loop
      expect(chain.length, equals(5));
      expect(chain.first.latitude, equals(chain.last.latitude));
      expect(chain.first.longitude, equals(chain.last.longitude));
    });

    test('handles empty features and empty coordinates gracefully', () {
      final emptyData = GeoJsonLayerData.fromJson({'features': []});
      expect(emptyData.features, isEmpty);
      expect(emptyData.borderLines, isEmpty);
    });
  });

  group('LayerSettings Entity', () {
    test('copyWith updates fields while preserving defaults', () {
      const initial = LayerSettings();
      expect(initial.radarOpacity, equals(0.80));
      expect(initial.basemap, equals(BasemapType.carto));
      expect(initial.showPrediction, isTrue);

      final updated = initial.copyWith(
        radarOpacity: 0.85,
        basemap: BasemapType.google,
        satelliteEnabled: true,
        showPrediction: false,
      );

      expect(updated.radarOpacity, equals(0.85));
      expect(updated.basemap, equals(BasemapType.google));
      expect(updated.satelliteEnabled, isTrue);
      expect(updated.showPrediction, isFalse);
      expect(updated.comarquesOpacity, equals(0.60));
    });
  });
}
