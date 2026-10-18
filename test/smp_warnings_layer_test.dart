import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/data/models/geojson_layer_data.dart';
import 'package:radarcat/domain/entities/forecast_entities.dart';

void main() {
  group('GeoJsonFeature comarcaId resolution', () {
    test('extracts comarcaId from CODICOMAR property', () {
      final json = {
        'type': 'FeatureCollection',
        'features': [
          {
            'type': 'Feature',
            'properties': {
              'nomcomar': 'Barcelonès',
              'CODICOMAR': '13',
            },
            'geometry': {
              'type': 'Polygon',
              'coordinates': [
                [
                  [2.0, 41.3],
                  [2.2, 41.3],
                  [2.2, 41.5],
                  [2.0, 41.3],
                ]
              ]
            }
          }
        ]
      };

      final layerData = GeoJsonLayerData.fromJson(json);
      expect(layerData.features.length, 1);
      final feature = layerData.features.first;
      expect(feature.name, 'Barcelonès');
      expect(feature.comarcaId, 13);
    });

    test('extracts comarcaId from normalized comarca name fallback', () {
      final json = {
        'type': 'FeatureCollection',
        'features': [
          {
            'type': 'Feature',
            'properties': {
              'nom_comarca': 'Osona',
            },
            'geometry': {
              'type': 'Polygon',
              'coordinates': [
                [
                  [2.1, 41.8],
                  [2.3, 41.8],
                  [2.3, 42.0],
                  [2.1, 41.8],
                ]
              ]
            }
          }
        ]
      };

      final layerData = GeoJsonLayerData.fromJson(json);
      expect(layerData.features.length, 1);
      final feature = layerData.features.first;
      expect(feature.name, 'Osona');
      expect(feature.comarcaId, 24); // Osona is ID 24 in Meteocat canonical table
    });
  });

  group('SmpAlert danger calculations', () {
    test('SmpAlertPeriodAffectation deserializes danger level and comarca', () {
      final json = {
        'idComarca': 24,
        'perill': 4.0,
        'nivell': 2,
        'llindar': 'Intensitat > 20mm/30min',
      };

      final aff = SmpAlertPeriodAffectation.fromJson(json);
      expect(aff.comarcaId, 24);
      expect(aff.dangerLevel, 4.0);
      expect(aff.threshold, 'Intensitat > 20mm/30min');
    });

    test('SmpAlert calculates danger color and label', () {
      const yellowAlert = SmpAlert(
        meteorName: 'Pluja',
        maxDanger: 2.0,
      );
      expect(yellowAlert.dangerLabel, contains('Groc'));
      expect(yellowAlert.dangerColorHex, 0xFFFFCC00);

      const orangeAlert = SmpAlert(
        meteorName: 'Vent',
        maxDanger: 4.0,
      );
      expect(orangeAlert.dangerLabel, contains('Taronja'));
      expect(orangeAlert.dangerColorHex, 0xFFFF8D1A);

      const redAlert = SmpAlert(
        meteorName: 'Neu',
        maxDanger: 6.0,
      );
      expect(redAlert.dangerLabel, contains('Vermell'));
      expect(redAlert.dangerColorHex, 0xFFE02E2E);
    });

    test('SmpAlert isCurrentlyActive handles status and expiration', () {
      final now = DateTime.now();
      final activeOngoing = SmpAlert(
        meteorName: 'Pluja',
        status: 'Obert',
        startDate: now.subtract(const Duration(hours: 1)),
        endDate: now.add(const Duration(hours: 2)),
      );
      expect(activeOngoing.isCurrentlyActive, true);

      final expiredAlert = SmpAlert(
        meteorName: 'Vent',
        status: 'Obert',
        startDate: now.subtract(const Duration(hours: 4)),
        endDate: now.subtract(const Duration(hours: 1)),
      );
      expect(expiredAlert.isCurrentlyActive, false);

      final closedAlert = SmpAlert(
        meteorName: 'Neu',
        status: 'Tancat',
        startDate: now.subtract(const Duration(hours: 1)),
        endDate: now.add(const Duration(hours: 2)),
      );
      expect(closedAlert.isCurrentlyActive, false);
    });

    test('SmpAlert and SmpAlertPeriodAffectation value equality', () {
      const aff1 = SmpAlertPeriodAffectation(
        comarcaId: 13,
        dangerLevel: 3.0,
        level: 2,
        threshold: '> 20mm',
      );
      const aff2 = SmpAlertPeriodAffectation(
        comarcaId: 13,
        dangerLevel: 3.0,
        level: 2,
        threshold: '> 20mm',
      );
      const aff3 = SmpAlertPeriodAffectation(
        comarcaId: 13,
        dangerLevel: 4.0,
        level: 2,
        threshold: '> 20mm',
      );

      expect(aff1, equals(aff2));
      expect(aff1.hashCode, equals(aff2.hashCode));
      expect(aff1 == aff3, false);

      final alert1 = SmpAlert(
        id: 'A1',
        meteorName: 'Pluja',
        affectations: const [aff1],
      );
      final alert2 = SmpAlert(
        id: 'A1',
        meteorName: 'Pluja',
        affectations: const [aff2],
      );
      final alert3 = SmpAlert(
        id: 'A2',
        meteorName: 'Pluja',
        affectations: const [aff1],
      );

      expect(alert1, equals(alert2));
      expect(alert1.hashCode, equals(alert2.hashCode));
      expect(alert1 == alert3, false);
    });
  });
}
