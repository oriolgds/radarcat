import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:radarcat/data/datasources/meteocat_lightning_datasource.dart';
import 'package:radarcat/domain/entities/app_entities.dart';
import 'package:radarcat/domain/entities/xdde_lightning.dart';

void main() {
  group('XddeLightningStrike', () {
    test('deserializes properly from Meteocat JSON payload', () {
      final json = {
        'dataHora': '2026-10-18 16:55:48',
        'nano': '111869440',
        'current': '-20',
        'lat': '38.9727',
        'lon': '2.9539',
        'num_snsors': '3',
        'rise_time': '55',
      };

      final strike = XddeLightningStrike.fromJson(json);

      expect(strike.position.latitude, 38.9727);
      expect(strike.position.longitude, 2.9539);
      expect(strike.currentKa, -20.0);
      expect(strike.isPositive, false);
      expect(strike.numSensors, 3);
      expect(strike.riseTime, 55.0);
      expect(strike.dateTime.year, 2026);
      expect(strike.dateTime.month, 10);
      expect(strike.dateTime.day, 18);
      expect(strike.dateTime.hour, 16);
      expect(strike.dateTime.minute, 55);
      expect(strike.dateTime.second, 48);
    });

    test('correctly identifies positive strikes', () {
      final json = {
        'dataHora': '2026-10-18 16:54:34',
        'current': '37',
        'lat': '39.0842',
        'lon': '2.7592',
      };

      final strike = XddeLightningStrike.fromJson(json);
      expect(strike.currentKa, 37.0);
      expect(strike.isPositive, true);
    });

    test('supports standard num_sensors and riseTime spelling fallback', () {
      final json = {
        'dataHora': '2026-10-18 17:00:00',
        'current': '15',
        'lat': '41.38',
        'lon': '2.17',
        'num_sensors': '5',
        'riseTime': '42.5',
      };

      final strike = XddeLightningStrike.fromJson(json);
      expect(strike.numSensors, 5);
      expect(strike.riseTime, 42.5);
    });

    test('computes distance in kilometers to given coordinates', () {
      final strike = XddeLightningStrike(
        dateTime: DateTime.fromMillisecondsSinceEpoch(0),
        position: const LatLng(41.3879, 2.1699), // Barcelona Plaça Catalunya
        currentKa: -25.0,
      );

      final distanceSame = strike.distanceKmTo(const LatLng(41.3879, 2.1699));
      expect(distanceSame, closeTo(0.0, 0.01));

      // Sants Station is ~2.8 km away
      final distanceSants = strike.distanceKmTo(const LatLng(41.3792, 2.1402));
      expect(distanceSants, closeTo(2.6, 0.4));
    });

    test('handles fallback when fields are missing or invalid', () {
      final json = <String, dynamic>{};
      final strike = XddeLightningStrike.fromJson(json);

      expect(strike.position.latitude, 0.0);
      expect(strike.position.longitude, 0.0);
      expect(strike.currentKa, 0.0);
      expect(strike.numSensors, 0);
      expect(strike.riseTime, 0.0);
    });
  });

  group('MeteocatLightningRemoteDataSource HTML parsing', () {
    test('parses single-quoted JSON array correctly', () {
      const html = '''
<html>
<script>
  Meteocat.mapaLlamps.init({
    llamps: '[{"lat":"41.4","lon":"2.1","current":"-18","dataHora":"2026-10-18 16:50:00","num_snsors":"4","rise_time":"30"}]',
    zoom: 7
  });
</script>
</html>
''';
      final strikes = MeteocatLightningRemoteDataSource.parseStrikesFromHtml(html);
      expect(strikes.length, 1);
      expect(strikes.first.position.latitude, 41.4);
      expect(strikes.first.position.longitude, 2.1);
      expect(strikes.first.currentKa, -18.0);
    });

    test('parses double-quoted JSON array correctly', () {
      const html = r'''
<html>
<script>
  Meteocat.mapaLlamps.init({
    llamps: "[{\"lat\":\"42.0\",\"lon\":\"1.8\",\"current\":\"45\",\"dataHora\":\"2026-10-18 16:52:00\",\"num_snsors\":\"5\",\"rise_time\":\"20\"}]",
    zoom: 7
  });
</script>
</html>
''';
      final strikes = MeteocatLightningRemoteDataSource.parseStrikesFromHtml(html);
      expect(strikes.length, 1);
      expect(strikes.first.position.latitude, 42.0);
      expect(strikes.first.position.longitude, 1.8);
      expect(strikes.first.currentKa, 45.0);
      expect(strikes.first.isPositive, true);
    });

    test('parses raw unquoted JS array correctly', () {
      const html = '''
<html>
<script>
  Meteocat.mapaLlamps.init({
    llamps: [{"lat":"41.9","lon":"2.8","current":"-12","dataHora":"2026-10-18 16:54:00","num_snsors":"3","rise_time":"15"}],
    zoom: 7
  });
</script>
</html>
''';
      final strikes = MeteocatLightningRemoteDataSource.parseStrikesFromHtml(html);
      expect(strikes.length, 1);
      expect(strikes.first.position.latitude, 41.9);
      expect(strikes.first.position.longitude, 2.8);
    });

    test('gracefully handles empty list when no strikes are present', () {
      const html = '''
<html>
<script>
  Meteocat.mapaLlamps.init({
    llamps: '[]',
    zoom: 7
  });
</script>
</html>
''';
      final strikes = MeteocatLightningRemoteDataSource.parseStrikesFromHtml(html);
      expect(strikes, isEmpty);
    });

    test('gracefully handles malformed or missing script tag', () {
      const html = '<html><body><h1>Meteocat Server Error</h1></body></html>';
      final strikes = MeteocatLightningRemoteDataSource.parseStrikesFromHtml(html);
      expect(strikes, isEmpty);

      final emptyStrikes = MeteocatLightningRemoteDataSource.parseStrikesFromHtml('');
      expect(emptyStrikes, isEmpty);
    });
  });

  group('MeteocatLightningRemoteDataSource HTTP client & caching', () {
    test('fetches strikes from HTTP and respects 2-minute cache TTL', () async {
      int requestCount = 0;
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requestCount++;
            handler.resolve(
              Response(
                requestOptions: options,
                data: '''
<script>
  Meteocat.mapaLlamps.init({
    llamps: '[{"lat":"41.5","lon":"2.0","current":"-10","dataHora":"2026-10-18 17:00:00"}]',
  });
</script>
''',
                statusCode: 200,
              ),
            );
          },
        ),
      );

      final dataSource = MeteocatLightningRemoteDataSource(dio: dio);

      // First fetch: executes HTTP request
      final strikes1 = await dataSource.fetchRealtimeStrikes();
      expect(strikes1.length, 1);
      expect(requestCount, 1);

      // Second fetch within TTL: returns cached results without HTTP call
      final strikes2 = await dataSource.fetchRealtimeStrikes();
      expect(strikes2.length, 1);
      expect(requestCount, 1);

      // Force refresh: bypasses cache and triggers new request
      final strikes3 = await dataSource.fetchRealtimeStrikes(forceRefresh: true);
      expect(strikes3.length, 1);
      expect(requestCount, 2);
    });

    test('recovers from HTTP error using cache or empty list without throwing', () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.badResponse,
                response: Response(
                  requestOptions: options,
                  statusCode: 503,
                ),
              ),
            );
          },
        ),
      );

      final dataSource = MeteocatLightningRemoteDataSource(dio: dio);
      final strikes = await dataSource.fetchRealtimeStrikes();
      expect(strikes, isEmpty);
    });
  });

  group('LayerSettings lightning and SMP flags', () {
    test('default values and copyWith for showSmpWarnings and showLightningLive', () {
      const defaultSettings = LayerSettings();
      expect(defaultSettings.showSmpWarnings, true);
      expect(defaultSettings.showLightningLive, false);

      final modified = defaultSettings.copyWith(
        showSmpWarnings: false,
        showLightningLive: true,
      );

      expect(modified.showSmpWarnings, false);
      expect(modified.showLightningLive, true);
    });
  });
}
