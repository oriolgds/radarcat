import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/core/utils/weather_symbol_helper.dart';
import 'package:radarcat/data/datasources/database/app_database.dart';
import 'package:radarcat/domain/entities/forecast_entities.dart';
import 'package:radarcat/presentation/providers/favorites_providers.dart';
import 'package:radarcat/presentation/providers/forecast_providers.dart';
import 'package:radarcat/presentation/providers/location_providers.dart';
import 'package:radarcat/presentation/screens/municipal_forecast_screen.dart';
import 'package:radarcat/presentation/widgets/apple_weather_components.dart';
import 'package:radarcat/presentation/widgets/cupertino_glass.dart';

void main() {
  group('WeatherSymbolHelper Apple mapping and calculations', () {
    test('maps sky codes correctly to Apple Cupertino weather visuals', () {
      final sun = WeatherSymbolHelper.getAppleWeatherVisuals('1');
      expect(sun.icon, equals(CupertinoIcons.sun_max_fill));
      expect(sun.label, equals('Serè'));

      final sunNight = WeatherSymbolHelper.getAppleWeatherVisuals('1', forceNight: true);
      expect(sunNight.icon, equals(CupertinoIcons.moon_stars_fill));

      final rain = WeatherSymbolHelper.getAppleWeatherVisuals('6');
      expect(rain.icon, equals(CupertinoIcons.cloud_rain_fill));

      final storm = WeatherSymbolHelper.getAppleWeatherVisuals('9');
      expect(storm.icon, equals(CupertinoIcons.cloud_bolt_rain_fill));

      final snow = WeatherSymbolHelper.getAppleWeatherVisuals('11');
      expect(snow.icon, equals(CupertinoIcons.snow));
    });

    test('calculates apparent temperature / feels like correctly', () {
      // Warm & humid
      final feelsWarm = WeatherSymbolHelper.calculateFeelsLike(28.0, 10.0, 75.0);
      expect(feelsWarm, greaterThan(28.0));

      // Cold & windy
      final feelsCold = WeatherSymbolHelper.calculateFeelsLike(5.0, 30.0, 50.0);
      expect(feelsCold, lessThan(5.0));
    });

    test('calculates dew point correctly', () {
      final dew = WeatherSymbolHelper.calculateDewPoint(20.0, 50.0);
      expect(dew, isNotNull);
      expect(dew!.round(), inInclusiveRange(9, 10));
    });

    test('formats wind direction and Beaufort description', () {
      final dir = WeatherSymbolHelper.formatWindDirection(45);
      expect(dir.cardinal, equals('NE'));

      final desc = WeatherSymbolHelper.getWindDescription(25.0);
      expect(desc, equals('Vent moderat'));
    });
  });

  group('AppleWeatherHeroDisplay Widget', () {
    testWidgets('renders location, tabular temperature, condition, and high/low', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AppleWeatherHeroDisplay(
              locationName: 'Vic',
              comarca: 'Osona',
              currentTemp: 19.4,
              condition: 'Poc ennuvolat',
              minTemp: 12,
              maxTemp: 22,
              feelsLike: 19.0,
              skyCode: '2',
            ),
          ),
        ),
      );

      expect(find.text('Vic'), findsOneWidget);
      expect(find.text('Osona'), findsOneWidget);
      expect(find.text('19°'), findsOneWidget);
      expect(find.text('Poc ennuvolat'), findsOneWidget);
      expect(find.textContaining('Màx. 22°'), findsOneWidget);
      expect(find.textContaining('Mín. 12°'), findsOneWidget);
      expect(find.textContaining('Sensació 19°'), findsOneWidget);
    });
  });

  group('AppleHourlyForecastCard Widget', () {
    testWidgets('renders next 24h scroll cells with hours and temperatures', (tester) async {
      final sampleHourly = [
        const MunicipalHourlyForecast(
          hour: 14,
          temperature: 20.0,
          precipitationMm: 0.0,
          skyCondition: 'Serè',
          skyIconUrl: '1',
          windSpeedKmH: 12.0,
        ),
        const MunicipalHourlyForecast(
          hour: 15,
          temperature: 21.0,
          precipitationMm: 1.2,
          skyCondition: 'Ruixats',
          skyIconUrl: '6',
          windSpeedKmH: 15.0,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AppleHourlyForecastCard(hourly: sampleHourly),
            ),
          ),
        ),
      );

      expect(find.text('PROPERES 24 HORES'), findsOneWidget);
      expect(find.text('Ara'), findsOneWidget);
      expect(find.text('15h'), findsOneWidget);
      expect(find.text('20°'), findsOneWidget);
      expect(find.text('21°'), findsOneWidget);
      expect(find.text('1.2'), findsOneWidget); // rain mm
    });

    testWidgets('strictly limits hourly items to at most 24 hours even when fed 60 hours', (tester) async {
      // 60 hours spanning today, tomorrow, and day after tomorrow
      final sixtyHours = List.generate(
        60,
        (i) => MunicipalHourlyForecast(
          hour: i % 24,
          temperature: 15.0 + (i % 10),
          isTomorrow: i >= 24,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AppleHourlyForecastCard(hourly: sixtyHours),
            ),
          ),
        ),
      );

      // Verify ListView child count is strictly 24
      final listViewFinder = find.byType(ListView);
      expect(listViewFinder, findsOneWidget);
      final listView = tester.widget<ListView>(listViewFinder);
      final delegate = listView.childrenDelegate as SliverChildBuilderDelegate;
      expect(delegate.childCount, equals(24));
    });
  });

  group('Apple7DayOutlookCard Widget', () {
    testWidgets('renders 7-day outlook rows and temperature range bars', (tester) async {
      final sampleDaily = [
        const MunicipalDailyForecast(
          dayLabel: 'Dg.',
          minTemp: 12,
          maxTemp: 22,
          skyIconUrl: '1',
          precipProbability: 0,
        ),
        const MunicipalDailyForecast(
          dayLabel: 'Dl.',
          minTemp: 14,
          maxTemp: 24,
          skyIconUrl: '6',
          precipProbability: 60,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Apple7DayOutlookCard(
                daily: sampleDaily,
                currentTemp: 18.0,
              ),
            ),
          ),
        ),
      );

      expect(find.text('PREVISIÓ DE 7 DIES'), findsOneWidget);
      expect(find.text('Avui'), findsOneWidget);
      expect(find.text('Dl.'), findsOneWidget);
      expect(find.text('12°'), findsOneWidget);
      expect(find.text('22°'), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);
    });
  });

  group('AppleWeatherGrid2x2 Widget', () {
    testWidgets('renders modular tiles for Vent, Sensació, Precipitació, and Humitat', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AppleWeatherGrid2x2(
                currentTemp: 22.0,
                windSpeedKmh: 18.0,
                windDirectionDegrees: 45,
                precipitationMm: 0.5,
                precipProbability: 30,
                humidity: 65.0,
              ),
            ),
          ),
        ),
      );

      expect(find.text('VENT'), findsOneWidget);
      expect(find.text('18 km/h'), findsOneWidget);
      expect(find.text('SENSACIÓ'), findsOneWidget);
      expect(find.text('PRECIPITACIÓ'), findsOneWidget);
      expect(find.text('0.5 mm'), findsOneWidget);
      expect(find.text('HUMITAT'), findsOneWidget);
      expect(find.text('65%'), findsOneWidget);
    });
  });

  group('AppleSmpWarningBanner Widget', () {
    testWidgets('renders severe weather SMP alert badge', (tester) async {
      final sampleAlerts = [
        const SmpAlert(
          meteorName: 'Vent',
          status: 'Emès',
          comment: 'Ratxes fortes de mestral',
          maxDanger: 3.0,
          affectations: [],
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppleSmpWarningBanner(alerts: sampleAlerts),
          ),
        ),
      );

      expect(find.text('Vent'), findsOneWidget);
      expect(find.text('Ratxes fortes de mestral'), findsOneWidget);
      expect(find.text('Nivell 3/6'), findsOneWidget);
    });
  });

  group('ApplePredictionBottomModeSwitcher Widget', () {
    testWidgets('renders Radar and Predicció buttons and reacts to tap', (tester) async {
      bool radarTapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ApplePredictionBottomModeSwitcher(
              onTapRadar: () => radarTapped = true,
            ),
          ),
        ),
      );

      expect(find.text('Radar'), findsOneWidget);
      expect(find.text('Predicció'), findsOneWidget);

      await tester.tap(find.text('Radar'));
      await tester.pumpAndSettle();
      expect(radarTapped, isTrue);
    });
  });

  group('MunicipalForecastScreen Widget', () {
    testWidgets('renders Per municipi tab and switches to Catalunya tab', (tester) async {
      const mockForecast = MunicipalForecast(
        municipalityCode: '080193',
        municipalityName: 'Barcelona',
        comarca: 'Barcelonès',
        hourly: [
          MunicipalHourlyForecast(
            hour: 12,
            temperature: 21.0,
            precipitationMm: 0.0,
            skyCondition: 'Serè',
            skyIconUrl: '1',
            windSpeedKmH: 14.0,
          ),
        ],
        daily: [
          MunicipalDailyForecast(
            dayLabel: 'Avui',
            minTemp: 14,
            maxTemp: 23,
            precipProbability: 10,
            skyIconUrl: '1',
          ),
        ],
        alerts: [],
      );

      final mockGeneral = GeneralForecast(
        date: DateTime(2026, 10, 18),
        rawDateString: '2026-10-18',
        variables: const GeneralForecastVariables(
          skyState: 'Serè a tot el país',
          precipitation: 'Sense pluges previstes',
          temperature: 'Temperatures suaus',
        ),
        morning: const ForecastPeriodSymbols(sky: []),
        afternoon: const ForecastPeriodSymbols(sky: []),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            municipalForecastProvider('080193')
                .overrideWith((ref) => Future.value(mockForecast)),
            generalForecastProvider
                .overrideWith((ref) => Future.value([mockGeneral])),
            favoritesStreamProvider
                .overrideWith((ref) => Stream<List<FavoriteLocation>>.value([])),
            userPositionStreamProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: const MaterialApp(
            home: MunicipalForecastScreen(
              municipalityCode: '080193',
              municipalityName: 'Barcelona',
              comarca: 'Barcelonès',
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify municipal hero display
      expect(find.text('Barcelona'), findsWidgets);
      expect(find.text('Per municipi'), findsOneWidget);
      expect(find.text('Catalunya'), findsOneWidget);

      // Switch to Catalunya tab
      await tester.tap(find.text('Catalunya'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Mapa de Símbols de Catalunya'), findsOneWidget);
      expect(find.text('Matí'), findsOneWidget);
      expect(find.text('Tarda'), findsOneWidget);
      expect(find.byType(CupertinoSlidingPillControl<int>), findsWidgets);

      // Tap Tarda tab
      await tester.tap(find.text('Tarda'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Estat del cel'), findsOneWidget);
    });
  });

  group('Apple Liquid Glass 5 Refinement Directives Verification', () {
    testWidgets('Cards use kAppleCardBackgroundGradient and kAppleCardBorderGradient with 0.5px dividers', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  const AppleHourlyForecastCard(
                    hourly: [
                      MunicipalHourlyForecast(hour: 14, temperature: 20.0, precipitationMm: 0.0),
                      MunicipalHourlyForecast(hour: 15, temperature: 21.0, precipitationMm: 0.8),
                    ],
                  ),
                  const Apple7DayOutlookCard(
                    daily: [
                      MunicipalDailyForecast(dayLabel: 'Dg.', minTemp: 10, maxTemp: 20, precipProbability: 30),
                      MunicipalDailyForecast(dayLabel: 'Dl.', minTemp: 12, maxTemp: 22, precipProbability: 0),
                    ],
                    currentTemp: 15.0,
                  ),
                  const AppleWeatherGrid2x2(
                    currentTemp: 18.0,
                    windSpeedKmh: 15.0,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      final glassContainers = tester.widgetList<CupertinoGlassContainer>(find.byType(CupertinoGlassContainer)).toList();
      expect(glassContainers.length, greaterThanOrEqualTo(6)); // hourly, 7day, 4 grid tiles

      for (final container in glassContainers) {
        expect(container.backgroundGradient, equals(kAppleCardBackgroundGradient));
        expect(container.borderGradient, equals(kAppleCardBorderGradient));
      }

      // Verify 0.5px dividers below section headers
      final dividers = tester.widgetList<Divider>(find.byType(Divider)).toList();
      expect(dividers.isNotEmpty, isTrue);
      for (final d in dividers) {
        expect(d.thickness, equals(0.5));
      }
    });

    testWidgets('Hourly forecast has transparent standard columns, luminous Ara capsule, and conditional rain', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AppleHourlyForecastCard(
                hourly: const [
                  MunicipalHourlyForecast(hour: 12, temperature: 18.0, precipitationMm: 0.0),
                  MunicipalHourlyForecast(hour: 13, temperature: 19.0, precipitationMm: 1.5),
                  MunicipalHourlyForecast(hour: 14, temperature: 20.0, precipitationMm: 0.0),
                ],
              ),
            ),
          ),
        ),
      );

      // Rain text should be rendered for 1.5, but not for 0.0
      expect(find.text('1.5'), findsOneWidget);
      expect(find.text('0.0'), findsNothing);

      // Hour labels
      expect(find.text('Ara'), findsOneWidget);
      expect(find.text('13h'), findsOneWidget);
      expect(find.text('14h'), findsOneWidget);
    });

    testWidgets('7-Day outlook enforces rigid column widths and thermal bar slot specs', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Apple7DayOutlookCard(
                daily: const [
                  MunicipalDailyForecast(dayLabel: 'Dg.', minTemp: 12, maxTemp: 24, precipProbability: 45),
                ],
                currentTemp: 18.0,
              ),
            ),
          ),
        ),
      );

      // Find sized boxes in the row: Day (58), Icon (36), Rain (42), MinTemp (32), MaxTemp (32)
      final sizedBoxes = tester.widgetList<SizedBox>(find.byType(SizedBox)).toList();
      expect(sizedBoxes.any((s) => s.width == 58), isTrue);
      expect(sizedBoxes.any((s) => s.width == 36), isTrue);
      expect(sizedBoxes.any((s) => s.width == 42), isTrue);
      expect(sizedBoxes.any((s) => s.width == 32), isTrue);
    });

    testWidgets('Bottom mode switcher has padding 4 and concentric inner pill', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ApplePredictionBottomModeSwitcher(
              onTapRadar: () {},
            ),
          ),
        ),
      );

      final switcherContainer = tester.widget<Container>(
        find.descendant(
          of: find.byType(ApplePredictionBottomModeSwitcher),
          matching: find.byType(Container),
        ).first,
      );

      expect(switcherContainer.padding, equals(const EdgeInsets.all(4)));
      final deco = switcherContainer.decoration as BoxDecoration;
      expect(deco.borderRadius, equals(BorderRadius.circular(24)));
    });
  });

  group('Apple Weather Iconography & Layered SF Symbols Directives', () {
    testWidgets('AppleWeatherIcon renders vector CustomPaint for sunny, partlyCloudy, rainy, storm, etc.', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AppleWeatherIcon(code: '1', size: 24), // sunny
                AppleWeatherIcon(code: '2', size: 24), // partlyCloudy
                AppleWeatherIcon(code: '3', size: 24), // cloudy
                AppleWeatherIcon(code: '6', size: 24), // rainy
                AppleWeatherIcon(code: '9', size: 24), // thunderstorm
                AppleWeatherIcon(code: '11', size: 24), // snowy
                AppleWeatherIcon(code: '12', size: 24), // foggy
                AppleWeatherIcon(code: '1', isNight: true, size: 24), // nightClear
                AppleWeatherIcon(code: '2', isNight: true, size: 24), // nightPartlyCloudy
              ],
            ),
          ),
        ),
      );

      final iconWidgets = tester.widgetList<AppleWeatherIcon>(find.byType(AppleWeatherIcon)).toList();
      expect(iconWidgets.length, equals(9));

      // Each AppleWeatherIcon renders a CustomPaint
      final customPaints = tester.widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(AppleWeatherIcon),
          matching: find.byType(CustomPaint),
        ),
      ).toList();
      expect(customPaints.length, equals(9));

      for (final cp in customPaints) {
        expect(cp.painter, isA<AppleWeatherIconPainter>());
      }
    });

    testWidgets('Hourly and Daily cards use AppleWeatherIcon and CupertinoIcons', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  const AppleHourlyForecastCard(
                    hourly: [
                      MunicipalHourlyForecast(
                        hour: 14,
                        temperature: 20.0,
                        precipitationMm: 0.0,
                        skyIconUrl: '1',
                      ),
                      MunicipalHourlyForecast(
                        hour: 15,
                        temperature: 21.0,
                        precipitationMm: 1.5,
                        skyIconUrl: '2',
                      ),
                    ],
                  ),
                  const Apple7DayOutlookCard(
                    daily: [
                      MunicipalDailyForecast(
                        dayLabel: 'Dg.',
                        minTemp: 12,
                        maxTemp: 22,
                        precipProbability: 50,
                        skyIconUrl: '2',
                      ),
                    ],
                    currentTemp: 18.0,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // Section header icon: CupertinoIcons.clock_fill
      expect(find.byIcon(CupertinoIcons.clock_fill), findsOneWidget);

      // Daily section header icon: CupertinoIcons.calendar
      expect(find.byIcon(CupertinoIcons.calendar), findsOneWidget);

      // Rain drop SF symbol: CupertinoIcons.drop_fill (size: 10, color: #5AC8FA)
      final dropFinder = find.byIcon(CupertinoIcons.drop_fill);
      expect(dropFinder, findsOneWidget);
      final dropIcon = tester.widget<Icon>(dropFinder);
      expect(dropIcon.size, equals(10));
      expect(dropIcon.color, equals(const Color(0xFF5AC8FA)));

      // AppleWeatherIcon present in both hourly and daily
      expect(find.byType(AppleWeatherIcon), findsNWidgets(3)); // 2 in hourly, 1 in daily
    });

    testWidgets('Bottom mode switcher uses CupertinoIcons.dot_radiowaves_left_right and cloud_sun_fill', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ApplePredictionBottomModeSwitcher(
              onTapRadar: () {},
            ),
          ),
        ),
      );

      expect(find.byIcon(CupertinoIcons.dot_radiowaves_left_right), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.cloud_sun_fill), findsOneWidget);
    });

    testWidgets('Hourly cells have centered content across bounded width', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AppleHourlyForecastCard(
                hourly: [
                  MunicipalHourlyForecast(
                    hour: 14,
                    temperature: 20.0,
                    precipitationMm: 0.0,
                    skyIconUrl: '1',
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // Find the hourly cell column
      final hourlyCols = tester.widgetList<Column>(
        find.descendant(
          of: find.byType(AppleHourlyForecastCard),
          matching: find.byType(Column),
        ),
      ).toList();

      final centeredCols = hourlyCols.where((c) => c.crossAxisAlignment == CrossAxisAlignment.center);
      expect(centeredCols.isNotEmpty, isTrue);
    });
  });
}


