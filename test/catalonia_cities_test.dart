import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/data/datasources/catalonia_cities_datasource.dart';

void main() {
  group('CataloniaCitiesDataSource', () {
    test('contains comprehensive catalog of Catalonia cities', () {
      expect(CataloniaCitiesDataSource.cities.length, greaterThan(100));
    });

    test('searches cities with exact prefix', () {
      final results = CataloniaCitiesDataSource.searchCities('Barcel');
      expect(results.isNotEmpty, isTrue);
      expect(results.first.shortName, equals('Barcelona'));
      expect(results.first.displayName, contains('Barcelonès'));
    });

    test('accent-insensitive and diacritic-tolerant search', () {
      // Searching "tarrega" finds "Tàrrega"
      final tarrega = CataloniaCitiesDataSource.searchCities('tarrega');
      expect(tarrega.any((c) => c.shortName == 'Tàrrega'), isTrue);

      // Searching "la garriga" finds "La Garriga"
      final garriga = CataloniaCitiesDataSource.searchCities('garriga');
      expect(garriga.any((c) => c.shortName == 'La Garriga'), isTrue);

      // Searching "cerdanyola" finds "Cerdanyola del Vallès"
      final cerdanyola = CataloniaCitiesDataSource.searchCities('cerdanyola');
      expect(
        cerdanyola.any((c) => c.shortName == 'Cerdanyola del Vallès'),
        isTrue,
      );
    });

    test('short names with 2 characters match (e.g. Vic)', () {
      final results = CataloniaCitiesDataSource.searchCities('Vi');
      expect(results.any((c) => c.shortName == 'Vic'), isTrue);
    });

    test('only contains cities from Catalonia provinces', () {
      final validProvinces = {'Barcelona', 'Girona', 'Lleida', 'Tarragona'};
      for (final city in CataloniaCitiesDataSource.cities) {
        expect(
          validProvinces.contains(city.province),
          isTrue,
          reason: '${city.name} has invalid province ${city.province}',
        );
        // Ensure coordinates are within Catalonia bounds
        expect(city.lat, greaterThan(40.4));
        expect(city.lat, lessThan(42.95));
        expect(city.lon, greaterThan(0.1));
        expect(city.lon, lessThan(3.4));
      }
    });

    test('does not return results for non-Catalan cities', () {
      final madrid = CataloniaCitiesDataSource.searchCities('Madrid');
      expect(madrid.isEmpty, isTrue);

      final valencia = CataloniaCitiesDataSource.searchCities('Valencia');
      expect(valencia.isEmpty, isTrue);

      final paris = CataloniaCitiesDataSource.searchCities('Paris');
      expect(paris.isEmpty, isTrue);
    });
  });
}
