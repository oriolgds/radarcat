import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/data/datasources/meteocat_forecast_remote_datasource.dart';
import 'package:radarcat/data/datasources/meteocat_municipalities_static_data.dart';

void main() {
  group('MeteocatMunicipalitiesStaticData', () {
    test('contains 947 municipalities', () {
      expect(MeteocatMunicipalitiesStaticData.municipalities.length, equals(947));
    });

    test('finds municipality by exact code', () {
      final bcn = MeteocatMunicipalitiesStaticData.findByCode('080193');
      expect(bcn, isNotNull);
      expect(bcn!.name, equals('Barcelona'));
      expect(bcn.comarcaName, equals('Barcelonès'));
    });

    test('search finds matches case-insensitively and diacritic-tolerant', () {
      final results = MeteocatMunicipalitiesStaticData.search('vilafranca');
      expect(results, isNotEmpty);
      expect(results.any((m) => m.name.contains('Vilafranca del Penedès')), isTrue);
    });

    test('finds nearest municipality to coordinates', () {
      // 41.3879, 2.1699 (Plaça Catalunya, Barcelona)
      final nearest = MeteocatMunicipalitiesStaticData.findNearest(41.3879, 2.1699);
      expect(nearest.name, equals('Barcelona'));
    });
  });

  group('MeteocatForecastRemoteDataSource', () {
    test('parses general forecast JSON and variables from HTML', () {
      const mockHtml = '''
        <!DOCTYPE html>
        <html>
        <head>
          <script>
            Meteocat.avisosSMP = {
              avisos: [
                {
                  "tipus": "Vent",
                  "estat": "Emès",
                  "avisos": [
                    {
                      "dataInici": "2026-10-17T06:00:00.000Z",
                      "dataFi": "2026-10-17T18:00:00.000Z",
                      "evolucions": [
                        {
                          "comentari": "Ratxes fortes de vent al litoral",
                          "representatiu": 2.0,
                          "periodes": []
                        }
                      ]
                    }
                  ]
                }
              ],
              prediccions: [
                {
                  "dia": "2026-10-17T00:00:00.000Z",
                  "general": {
                    "variables": {
                      "estatCel": "Cel serè o poc ennuvolat arreu.",
                      "precipitacio": "No s'espera precipitació en general.",
                      "temperatura": "Temperatura màxima en lleuger ascens.",
                      "visibilitat": "Visibilitat bona o excel·lent.",
                      "vent": "Vent fluix de component oest."
                    },
                    "mati": {
                      "simbols": {
                        "estatDelCel": [
                          {"codi": 1, "coordenades": {"latitud": 41.38, "longitud": 2.17}}
                        ],
                        "vent": [],
                        "estatDelMar": []
                      }
                    },
                    "tarda": {
                      "simbols": {
                        "estatDelCel": [
                          {"codi": 2, "coordenades": {"latitud": 41.38, "longitud": 2.17}}
                        ],
                        "vent": [],
                        "estatDelMar": []
                      }
                    }
                  },
                  "comarcal": {}
                }
              ]
            };
          </script>
        </head>
        <body></body>
        </html>
      ''';

      final forecastList = MeteocatForecastRemoteDataSource.parseGeneralForecastFromHtml(mockHtml);
      expect(forecastList.length, equals(1));

      final day1 = forecastList.first;
      expect(day1.variables.skyState, contains('Cel serè'));
      expect(day1.variables.temperature, contains('ascens'));
      expect(day1.morning.sky.length, equals(1));
      expect(day1.morning.sky.first.code, equals(1));
      expect(day1.morning.sky.first.lat, equals(41.38));
      expect(day1.afternoon.sky.length, equals(1));
      expect(day1.alerts.length, equals(1));
      expect(day1.alerts.first.meteorName, equals('Vent'));
      expect(day1.alerts.first.maxDanger, equals(2.0));
      expect(day1.alerts.first.comment, equals('Ratxes fortes de vent al litoral'));
    });

    test('parses municipal forecast HTML with hourly table and daily chart', () {
      const mockMunicipalHtml = '''
        <!DOCTYPE html>
        <html>
        <head><title>El temps a Barcelona | Meteocat</title></head>
        <body>
          <div class="contingut-principal">
            <table class="taula-prediccio-horaria">
              <thead>
                <tr>
                  <th>14 h</th>
                  <th>15 h</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <td><img src="https://meteo.cat/img/1.svg" alt="serè" /></td>
                  <td><img src="https://meteo.cat/img/2.svg" alt="poc ennuvolat" /></td>
                </tr>
                <tr>
                  <td>22°</td>
                  <td>21°</td>
                </tr>
                <tr>
                  <td>0.0 mm</td>
                  <td>0.2 mm</td>
                </tr>
                <tr>
                  <td><span style="transform: rotate(180deg)">SO 12 km/h</span></td>
                  <td><span style="transform: rotate(190deg)">S 15 km/h</span></td>
                </tr>
              </tbody>
            </table>
            <script>
              Meteocat.properesHoresMunicipal.init();
            </script>
          </div>

          <script>
            Meteocat.graficaMunicipal.renderitzarGrafica("grafica-municipal", {
              "dies": ["Dissabte 17", "Diumenge 18"],
              "tmax": [24, 22],
              "tmin": [14, 15],
              "pprec": [0, 20],
              "estatcel": ["https://meteo.cat/img/1.svg", "https://meteo.cat/img/3.svg"]
            }, {});
          </script>
        </body>
        </html>
      ''';

      final muni = MeteocatForecastRemoteDataSource.parseMunicipalForecastFromHtml(
        html: mockMunicipalHtml,
        municipalityCode: '080193',
        fallbackName: 'Barcelona',
      );

      expect(muni.municipalityName, equals('Barcelona'));
      expect(muni.municipalityCode, equals('080193'));
      expect(muni.hourly.length, equals(2));
      expect(muni.hourly[0].hour, equals(14));
      expect(muni.hourly[0].temperature, equals(22.0));
      expect(muni.hourly[0].precipitationMm, equals(0.0));
      expect(muni.hourly[1].hour, equals(15));
      expect(muni.hourly[1].temperature, equals(21.0));
      expect(muni.hourly[1].precipitationMm, equals(0.2));

      expect(muni.daily.length, equals(2));
      expect(muni.daily[0].dayLabel, equals('Dissabte 17'));
      expect(muni.daily[0].maxTemp, equals(24));
      expect(muni.daily[0].minTemp, equals(14));
      expect(muni.daily[0].precipProbability, equals(0));
    });

    test('parses municipal forecast HTML with tabs-dia and merges seamlessly with 7-day chart', () {
      const mockHtmlWithTabs = '''
        <!DOCTYPE html>
        <html>
        <head><title>El temps a Barcelona | Meteocat</title></head>
        <body>
          <div id="tabs-dia1" data-tab="Diumenge 8">
            <p class="h7"><strong>Avui</strong>. <time datetime="2026-11-08T09:00:00+01:00">Diumenge 8</time></p>
            <table>
              <tr>
                <th>10 h</th>
                <th>11 h</th>
              </tr>
              <tr>
                <td><img src="https://static-m.meteo.cat/assets-w3/images/meteors/estatcel/21.svg" title="Sol"></td>
                <td><img src="https://static-m.meteo.cat/assets-w3/images/meteors/estatcel/21.svg" title="Sol"></td>
              </tr>
              <tr>
                <td>18</td>
                <td>20</td>
              </tr>
              <tr>
                <td>0.0</td>
                <td>0.0</td>
              </tr>
            </table>
          </div>

          <div id="tabs-dia2" data-tab="Dilluns 9">
            <p class="h7"><strong>Demà</strong>. <time datetime="2026-11-09T09:00:00+01:00">Dilluns 9</time></p>
            <table>
              <tr>
                <th>14 h</th>
              </tr>
              <tr>
                <td><img src="https://static-m.meteo.cat/assets-w3/images/meteors/estatcel/4.svg" title="Núvols"></td>
              </tr>
              <tr>
                <td>21</td>
              </tr>
              <tr>
                <td>0.5</td>
              </tr>
            </table>
          </div>

          <div id="tabs-dia3" data-tab="Dimarts 10">
            <p class="h7"><strong>Demà passat</strong>. <time datetime="2026-11-10T09:00:00+01:00">Dimarts 10</time></p>
            <table>
              <tr>
                <th>14 h</th>
              </tr>
              <tr>
                <td><img src="https://static-m.meteo.cat/assets-w3/images/meteors/estatcel/2.svg" title="Serè"></td>
              </tr>
              <tr>
                <td>23</td>
              </tr>
              <tr>
                <td>0.0</td>
              </tr>
            </table>
          </div>

          <script>
            Meteocat.graficaMunicipal.renderitzarGrafica(
              'grafica-municipal',
              {
                'dies': ["DC. 11","DJ. 12","DV. 13","DS. 14"],
                'tmax': [22, 22, 21, 20],
                'tmin': [15, 15, 14, 13],
                'pprec': [50, 61, 37, 28],
                'estatcel': [{y:26, marker: {symbol: 'url(https://static-m.meteo.cat/assets-w3/images/meteors/estatcel/23.png)'}}, {y:26, marker: {symbol: 'url(https://static-m.meteo.cat/assets-w3/images/meteors/estatcel/23.png)'}}, {y:25, marker: {symbol: 'url(https://static-m.meteo.cat/assets-w3/images/meteors/estatcel/3.png)'}}, {y:24, marker: {symbol: 'url(https://static-m.meteo.cat/assets-w3/images/meteors/estatcel/3.png)'}}]
              },
              {}
            );
          </script>
        </body>
        </html>
      ''';

      final muni = MeteocatForecastRemoteDataSource.parseMunicipalForecastFromHtml(
        html: mockHtmlWithTabs,
        municipalityCode: '080193',
        fallbackName: 'Barcelona',
      );

      // Hourly items from tab 1, 2, 3
      expect(muni.hourly.length, equals(4));
      expect(muni.hourly[0].isTomorrow, isFalse);
      expect(muni.hourly[2].isTomorrow, isTrue);

      // Daily list: tabs-dia 8, 9, 10 + graph 11, 12, 13, 14 = 7 days consecutive!
      expect(muni.daily.length, equals(7));
      expect(muni.daily[0].dayLabel, equals('DG. 8'));
      expect(muni.daily[0].minTemp, equals(18));
      expect(muni.daily[0].maxTemp, equals(20));

      expect(muni.daily[1].dayLabel, equals('DL. 9'));
      expect(muni.daily[1].maxTemp, equals(21));
      expect(muni.daily[1].precipProbability, equals(50));

      expect(muni.daily[2].dayLabel, equals('DT. 10'));
      expect(muni.daily[2].maxTemp, equals(23));

      expect(muni.daily[3].dayLabel, equals('DC. 11'));
      expect(muni.daily[3].maxTemp, equals(22));

      expect(muni.daily[4].dayLabel, equals('DJ. 12'));
      expect(muni.daily[5].dayLabel, equals('DV. 13'));
      expect(muni.daily[6].dayLabel, equals('DS. 14'));
    });
  });
}
