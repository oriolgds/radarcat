import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:radarcat/data/datasources/meteocat_tile_provider.dart';

void main() {
  group('MeteocatTileProvider', () {
    test('formats tile URL with correct zero-padding for z (2 digits) and x,y (3 digits)', () {
      final provider = MeteocatTileProvider(
        headers: {'User-Agent': 'RadarCAT-Flutter/1.0'},
      );
      final options = TileLayer(
        urlTemplate: 'https://static-m.meteo.cat/tiles/radar/2026/08/26/13/06/{z}/000/000/{x}/000/000/{y}.png',
        tileProvider: provider,
        tms: true,
      );

      final url = provider.getTileUrl(
        const TileCoordinates(64, 47, 7),
        options,
      );
      expect(
        url,
        equals(
          'https://static-m.meteo.cat/tiles/radar/2026/08/26/13/06/07/000/000/064/000/000/080.png',
        ),
      );
    });

    test('formats single digit coordinates with appropriate leading zeros', () {
      final provider = MeteocatTileProvider();
      final options = TileLayer(
        urlTemplate: 'https://static-m.meteo.cat/tiles/plujaneu/2026/01/05/04/00/{z}/000/000/{x}/000/000/{y}.png',
        tileProvider: provider,
        tms: true,
      );

      final url = provider.getTileUrl(const TileCoordinates(1, 5, 3), options);
      expect(
        url,
        equals(
          'https://static-m.meteo.cat/tiles/plujaneu/2026/01/05/04/00/03/000/000/001/000/000/002.png',
        ),
      );
    });

    test('kTransparentTileBytes is non-empty valid fallback PNG', () {
      expect(kTransparentTileBytes.isNotEmpty, isTrue);
      expect(kTransparentTileBytes.length, equals(68));
    });
  });
}
