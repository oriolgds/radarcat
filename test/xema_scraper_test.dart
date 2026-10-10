import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:radarcat/core/utils/geo_math.dart';
import 'package:radarcat/data/datasources/meteocat_xema_remote_datasource.dart';
import 'package:radarcat/data/datasources/xema_stations_static_data.dart';
import 'package:radarcat/domain/entities/xema_entities.dart';

void main() {
  group('XEMA Stations Static Data and Geography', () {
    test('static station dataset contains 189 stations', () {
      expect(XemaStationsStaticData.stations.length, equals(189));
      final vilafranca = XemaStationsStaticData.stations.firstWhere(
        (s) => s.code == 'W4',
      );
      expect(vilafranca.name, contains('Vilafranca'));
      expect(vilafranca.comarca, equals('Alt Penedès'));
    });

    test('findNearestStation correctly resolves Vilafranca for Avinyonet', () {
      final avinyonet = LatLng(41.350, 1.800);
      final nearest = GeoMath.findNearestStation(avinyonet);
      expect(nearest, isNotNull);
      expect(nearest!.station.code, equals('W4'));
      expect(nearest.distanceKm, closeTo(6.23, 0.5));
    });

    test('isInsideCatalunya accurately identifies Catalonia points and rejects outside points', () {
      // Catalonia points
      expect(GeoMath.isInsideCatalunya(LatLng(41.3851, 2.1734)), isTrue); // Barcelona
      expect(GeoMath.isInsideCatalunya(LatLng(41.9794, 2.8214)), isTrue); // Girona
      expect(GeoMath.isInsideCatalunya(LatLng(41.6176, 0.6200)), isTrue); // Lleida
      expect(GeoMath.isInsideCatalunya(LatLng(41.1189, 1.2445)), isTrue); // Tarragona
      expect(GeoMath.isInsideCatalunya(LatLng(42.7028, 0.7956)), isTrue); // Vielha
      expect(GeoMath.isInsideCatalunya(LatLng(41.350, 1.800)), isTrue); // Avinyonet del Penedès

      // Outside Catalonia points
      expect(GeoMath.isInsideCatalunya(LatLng(40.4168, -3.7038)), isFalse); // Madrid
      expect(GeoMath.isInsideCatalunya(LatLng(41.6488, -0.8891)), isFalse); // Zaragoza
      expect(GeoMath.isInsideCatalunya(LatLng(41.10, 2.50)), isFalse); // Mediterranean Sea 40km off BCN
      expect(GeoMath.isInsideCatalunya(LatLng(42.6986, 2.8956)), isFalse); // Perpignan
    });
  });

  group('MeteocatXemaRemoteDataSource Parsing', () {
    test('parses Daily Summary and graph series from sample HTML', () {
      const sampleHtml = '''
        <!DOCTYPE html>
        <html>
        <head><title>Dades de l'estaci&oacute; autom&agrave;tica Vilafranca del Penedès - la Granada | Meteocat</title></head>
        <body>
          <table>
            <caption>Dades di&agrave;ries de l'estaci&oacute; meteorol&ograve;gica</caption>
            <tbody>
              <tr><th scope="row">Temperatura mitjana</th><td colspan="2">14.6 °C</td></tr>
              <tr><th scope="row">Temperatura màxima</th><td>24.4 °C</td><td>12:55 TU</td></tr>
              <tr><th scope="row">Temperatura mínima</th><td>9.2 °C</td><td>2:00 TU</td></tr>
              <tr><th scope="row">Humitat relativa mitjana</th><td colspan="2">65%</td></tr>
              <tr><th scope="row">Precipitació acumulada</th><td colspan="2">3.4 mm</td></tr>
              <tr><th scope="row">Ratxa màxima del vent</th><td>24.5 km/h - 237º</td><td>13:28 TU</td></tr>
              <tr><th scope="row">Pressió atmosfèrica mitjana</th><td colspan="2">1018.6 hPa</td></tr>
            </tbody>
          </table>

          <table>
            <caption>Dades de per&iacute;ode</caption>
            <tbody>
              <tr><th scope="row">00:00 - 00:30</th><td>10.8</td><td>11.1</td><td>10.6</td><td>82</td><td>0.0</td><td>5.8</td><td>18</td><td>10.1</td><td>0</td></tr>
              <tr><th scope="row">00:30 - 01:00</th><td>10.7</td><td>10.8</td><td>10.4</td><td>82</td><td>1.2</td><td>9.0</td><td>13</td><td>18.0</td><td>0</td></tr>
            </tbody>
          </table>

          <script>
            Meteocat.grafiquesEstacions.renderitzarGraficaPrecipitacio({
              'codiEstacio': 'W4',
              'precipitacio': [0.0, 1.2, 2.2],
              'data': '2026-10-10Z'
            });
            Meteocat.grafiquesEstacions.renderitzarGraficaTemperaturaHumitat({
              'codiEstacio': 'W4',
              'temperatura': [10.8, 10.7, 10.1],
              'humitat': [82.0, 82.0, 82.0],
              'data': '2026-10-10Z'
            });
            Meteocat.grafiquesEstacions.renderitzarGraficaVelocitatDireccioVent({
              'codiEstacio': 'W4',
              'velocitatVent': [5.8, 9.0],
              'direccioVent': [18.0, 13.0]
            });
          </script>
        </body>
        </html>
      ''';

      final station = XemaStation(
        code: 'W4',
        name: 'Vilafranca del Penedès - la Granada',
        lat: 41.366,
        lon: 1.728,
      );

      final details = MeteocatXemaRemoteDataSource.parseStationDetailsFromHtml(
        html: sampleHtml,
        station: station,
        targetDate: DateTime.utc(2026, 10, 10),
      );

      expect(details.summary.avgTemp, equals(14.6));
      expect(details.summary.maxTemp, equals(24.4));
      expect(details.summary.maxTempTime, equals('12:55 TU'));
      expect(details.summary.minTemp, equals(9.2));
      expect(details.summary.totalPrecipitationMm, equals(3.4));
      expect(details.summary.maxWindGust, equals(24.5));
      expect(details.summary.maxWindGustDirection, equals(237.0));
      expect(details.summary.avgPressure, equals(1018.6));

      expect(details.periods.length, equals(2));
      expect(details.periods[0].period, equals('00:00 - 00:30'));
      expect(details.periods[0].precipitationMm, equals(0.0));
      expect(details.periods[1].precipitationMm, equals(1.2));

      expect(details.precipitationSeries, equals([0.0, 1.2, 2.2]));
      expect(details.temperatureSeries, equals([10.8, 10.7, 10.1]));
      expect(details.humiditySeries, equals([82.0, 82.0, 82.0]));
      expect(details.windSpeedSeries, equals([5.8, 9.0]));
      expect(details.windDirectionSeries, equals([18.0, 13.0]));
    });
  });
}
