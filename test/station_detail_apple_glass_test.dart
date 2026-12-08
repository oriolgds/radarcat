import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/domain/entities/xema_entities.dart';
import 'package:radarcat/presentation/screens/station_detail_screen.dart';
import 'package:radarcat/presentation/widgets/cupertino_glass.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final testStation = XemaStation(
    code: 'D5',
    name: 'Sant Sadurní d\'Anoia',
    lat: 41.425,
    lon: 1.785,
    altitude: 162.0,
    municipality: 'Sant Sadurní d\'Anoia',
    comarca: 'Alt Penedès',
    status: 'Operativa',
  );

  final testSummary = const XemaDailySummary(
    avgTemp: 16.4,
    maxTemp: 21.2,
    minTemp: 11.8,
    avgHumidity: 72.0,
    totalPrecipitationMm: 4.8,
    maxWindGust: 28.5,
    solarRadiation: 14.2,
    avgPressure: 1016.5,
  );

  final testPeriods = const [
    XemaObservationPeriod(
      period: '12:00 - 12:30',
      tempAvg: 19.5,
      humidity: 65.0,
      precipitationMm: 1.4,
      windSpeed: 12.0,
      windGust: 22.0,
      pressure: 1016.0,
      solarRadiation: 450.0,
    ),
    XemaObservationPeriod(
      period: '12:30 - 13:00',
      tempAvg: 20.1,
      humidity: 62.0,
      precipitationMm: 0.2,
      windSpeed: 14.0,
      windGust: 28.5,
      pressure: 1015.8,
      solarRadiation: 510.0,
    ),
  ];

  final testDetails = XemaStationDetails(
    station: testStation,
    date: DateTime(2026, 10, 10),
    summary: testSummary,
    periods: testPeriods,
    precipitationSeries: const [0.0, 1.4, 1.6],
    temperatureSeries: const [17.0, 19.5, 20.1],
    humiditySeries: const [75.0, 65.0, 62.0],
    windSpeedSeries: const [8.0, 12.0, 14.0],
  );

  group('StationDetailScreen Apple Liquid Glass Architecture Tests', () {
    testWidgets('renders daily summary modular tiles with tabular figures and icons', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: StationDetailScreen(
              station: testStation,
              initialDetails: testDetails,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Modular squircle metric tiles
      expect(find.text('Precipitació'), findsWidgets);
      expect(find.text('4.8 mm'), findsOneWidget);
      expect(find.text('Temperatura'), findsWidgets);
      expect(find.text('11.8° / 21.2°'), findsOneWidget);
      expect(find.text('Humitat Relativa'), findsOneWidget);
      expect(find.text('72%'), findsOneWidget);
      expect(find.text('Ratxa de Vent'), findsOneWidget);
      expect(find.text('28.5 km/h'), findsOneWidget);
      expect(find.text('Radiació Solar'), findsOneWidget);
      expect(find.text('14.2 MJ/m²'), findsOneWidget);
      expect(find.text('Pressió Atmosfèrica'), findsOneWidget);
      expect(find.text('1016.5 hPa'), findsOneWidget);

      // Verify tabular figures are applied to metric values
      final textWidget = tester.widget<Text>(find.text('4.8 mm'));
      expect(textWidget.style?.fontFeatures, contains(const FontFeature.tabularFigures()));
    });

    testWidgets('renders sliding pill segmented control and time range pills', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: StationDetailScreen(
              station: testStation,
              initialDetails: testDetails,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // The hero instrument card (readout + intensity meter) pushes the chart
      // section below the initial build extent; bring it into view first.
      await tester.scrollUntilVisible(
        find.text('Temp. / Humitat'),
        300.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      // CupertinoSlidingPillControl options
      expect(find.byType(CupertinoSlidingPillControl<int>), findsOneWidget);
      expect(find.text('Temp. / Humitat'), findsOneWidget);
      expect(find.text('Vent & Ratxa'), findsOneWidget);

      // Time range pills: 1D, 1S, 1M, 3M, etc.
      await tester.scrollUntilVisible(
        find.text('1S'),
        -300.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('1D'), findsOneWidget);
      expect(find.text('1S'), findsOneWidget);
      expect(find.text('1M'), findsOneWidget);

      // Tap 1S range pill
      await tester.tap(find.text('1S'));
      await tester.pumpAndSettle();

      // In multi-day mode, tabs change from 'Temp. / Humitat' to 'Temperatures'
      await tester.scrollUntilVisible(
        find.text('Temperatures'),
        300.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Temperatures'), findsOneWidget);
    });

    testWidgets('renders semi-hourly observations table inside CupertinoGlassContainer', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: StationDetailScreen(
              station: testStation,
              initialDetails: testDetails,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Scroll to observation table
      await tester.scrollUntilVisible(
        find.text('Dades de Període (Semihoràries)'),
        300.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      // Observation table headers and cells
      expect(find.text('Dades de Període (Semihoràries)'), findsOneWidget);
      expect(find.text('Període'), findsOneWidget);
      expect(find.text('12:30 - 13:00'), findsOneWidget);
      expect(find.text('12:00 - 12:30'), findsOneWidget);

      // Table cell numbers have tabular figures
      final cellWidget = tester.widget<Text>(find.text('12:30 - 13:00'));
      expect(cellWidget.style?.fontFeatures, contains(const FontFeature.tabularFigures()));
    });
  });
}
