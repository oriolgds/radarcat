import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/core/utils/geo_math.dart';

void main() {
  group('GeoMath Calculations', () {
    test('latLngToTileFrac and tileFracToLatLng roundtrip', () {
      const lat = 41.7;
      const lon = 1.8;
      const z = 7;

      final tileFrac = GeoMath.latLngToTileFrac(lat, lon, z);
      expect(tileFrac.tileX, isPositive);
      expect(tileFrac.tileY, isPositive);
      expect(tileFrac.pixelX, inInclusiveRange(0, 255));
      expect(tileFrac.pixelY, inInclusiveRange(0, 255));

      final back = GeoMath.tileFracToLatLng(tileFrac.x, tileFrac.y, z);
      expect(back.latitude, closeTo(lat, 0.0001));
      expect(back.longitude, closeTo(lon, 0.0001));
    });

    test('tmsY inversion formula', () {
      const z = 7;
      // In zoom 7, max tile index is 127
      expect(GeoMath.tmsY(0, z), equals(127));
      expect(GeoMath.tmsY(127, z), equals(0));
      expect(GeoMath.tmsY(47, z), equals(80));
    });

    test('formatMeteocatTileUrl padding', () {
      final dateUtc = DateTime.utc(2026, 8, 25, 9, 6);
      final formatted = GeoMath.formatMeteocatTileUrl(
        template: 'https://test/{any}/{mes}/{dia}/{hora}/{minut}/{z}/000/000/{x}/000/000/{y}.png',
        dateUtc: dateUtc,
        z: 7,
        x: 64,
        yTms: 80,
      );

      expect(
        formatted,
        equals('https://test/2026/08/25/09/06/07/000/000/064/000/000/080.png'),
      );
    });

    test('formatTemplateAdveccioDate and formatMeteocatAdveccioTileUrl', () {
      final baseDate = DateTime.utc(2026, 9, 11, 18, 36);
      final targetDate = DateTime.utc(2026, 9, 11, 19, 6);

      final template = GeoMath.formatTemplateAdveccioDate(
        'https://test/tiles/adveccio/{anyPrediccio}/{mesPrediccio}/{diaPrediccio}/{any}/{mes}/{dia}/{horaPrediccio}/{minutPrediccio}/{hora}/{minut}/{z}/000/000/{x}/000/000/{y}.png',
        baseDateUtc: baseDate,
        targetDateUtc: targetDate,
      );

      expect(
        template,
        equals(
          'https://test/tiles/adveccio/2026/09/11/2026/09/11/18/36/19/06/{z}/000/000/{x}/000/000/{y}.png',
        ),
      );

      final tileUrl = GeoMath.formatMeteocatAdveccioTileUrl(
        template: 'https://test/tiles/adveccio/{anyPrediccio}/{mesPrediccio}/{diaPrediccio}/{any}/{mes}/{dia}/{horaPrediccio}/{minutPrediccio}/{hora}/{minut}/{z}/000/000/{x}/000/000/{y}.png',
        baseDateUtc: baseDate,
        targetDateUtc: targetDate,
        z: 7,
        x: 64,
        yTms: 80,
      );

      expect(
        tileUrl,
        equals(
          'https://test/tiles/adveccio/2026/09/11/2026/09/11/18/36/19/06/07/000/000/064/000/000/080.png',
        ),
      );
    });

    test('roundDownToInterval with 6 minutes', () {
      final date = DateTime.utc(2026, 8, 25, 14, 23, 45);
      final rounded = GeoMath.roundDownToInterval(date, 6);
      expect(rounded, equals(DateTime.utc(2026, 8, 25, 14, 18, 0)));
    });

    test('rgbaToRainIntensity transparent returns 0.0', () {
      expect(GeoMath.rgbaToRainIntensity(255, 255, 255, 0), equals(0.0));
      expect(GeoMath.rgbaToRainIntensity(0, 0, 0, 20), equals(0.0));
    });

    test('rgbaToRainIntensity matches purple / violet (0.1 mm/h)', () {
      // #7E1BCE = (126, 27, 206)
      final intensity = GeoMath.rgbaToRainIntensity(126, 27, 206, 255);
      expect(intensity, equals(0.1));
    });

    test('rgbaToRainIntensity matches white (100.0 mm/h)', () {
      // #FFFFFF = (255, 255, 255)
      final intensity = GeoMath.rgbaToRainIntensity(255, 255, 255, 255);
      expect(intensity, equals(100.0));
    });

    test('integrateTrapezoidal calculates cumulative precipitation', () {
      // 11 frames of constant 6.0 mm/h over 10 intervals of 6 min (60 min = 1h)
      // Expected total: 6.0 mm/h * 1h = 6.0 mm
      final intensities = List.filled(11, 6.0);
      final cumulative = GeoMath.integrateTrapezoidal(intensities, 6);

      expect(cumulative.length, equals(11));
      expect(cumulative.first, equals(0.0));
      expect(cumulative.last, closeTo(6.0, 0.001));
    });

    test('interpolateCumulative linear interpolation', () {
      final cumulative = [0.0, 2.0, 4.0, 6.0]; // intervals of 6 min
      expect(GeoMath.interpolateCumulative(cumulative, 0, 6), equals(0.0));
      expect(
        GeoMath.interpolateCumulative(cumulative, 3, 6),
        closeTo(1.0, 0.001),
      );
      expect(GeoMath.interpolateCumulative(cumulative, 6, 6), equals(2.0));
      expect(GeoMath.interpolateCumulative(cumulative, 18, 6), equals(6.0));
      expect(GeoMath.interpolateCumulative(cumulative, 25, 6), equals(6.0));
    });
  });
}
