import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/domain/entities/xema_entities.dart';
import 'package:radarcat/presentation/screens/station_detail_screen.dart';
import 'package:radarcat/presentation/widgets/cupertino_glass.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final testStation = XemaStation(
    code: 'W4',
    name: 'Vilafranca del Penedès',
    lat: 41.346,
    lon: 1.697,
    altitude: 219.0,
    municipality: 'Vilafranca del Penedès',
    comarca: 'Alt Penedès',
    status: 'Operativa',
  );

  final testDetails = XemaStationDetails(
    station: testStation,
    date: DateTime(2026, 10, 10),
    summary: const XemaDailySummary(
      avgTemp: 18.5,
      maxTemp: 22.0,
      minTemp: 14.0,
      avgHumidity: 65.0,
      totalPrecipitationMm: 1.2,
      maxWindGust: 32.0,
      solarRadiation: 16.5,
      avgPressure: 1014.0,
    ),
    periods: const [
      XemaObservationPeriod(
        period: '12:00 - 12:30',
        tempAvg: 19.0,
        humidity: 62.0,
        precipitationMm: 0.6,
        windSpeed: 10.0,
      ),
    ],
    precipitationSeries: const [0.0, 0.6, 1.2],
    temperatureSeries: const [17.0, 19.0, 21.0],
    humiditySeries: const [70.0, 62.0, 58.0],
    windSpeedSeries: const [8.0, 10.0, 12.0],
  );

  group('LiquidMorphPageRoute Tests', () {
    testWidgets('LiquidMorphPageRoute transitions with sourceRect', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      LiquidMorphPageRoute(
                        sourceRect: const Rect.fromLTWH(16, 500, 360, 220),
                        builder: (_) => const Scaffold(body: Text('Morph Target')),
                      ),
                    );
                  },
                  child: const Text('Open Morph'),
                ),
              );
            },
          ),
        ),
      );

      expect(find.text('Open Morph'), findsOneWidget);
      await tester.tap(find.text('Open Morph'));
      await tester.pump(); // Start animation
      await tester.pump(const Duration(milliseconds: 190)); // Mid animation

      expect(find.text('Morph Target'), findsOneWidget);

      await tester.pumpAndSettle(); // End animation
      expect(find.text('Morph Target'), findsOneWidget);
    });

    testWidgets('LiquidMorphPageRoute supports interactive scroll driving', (tester) async {
      late LiquidMorphPageRoute route;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: ElevatedButton(
                  onPressed: () {
                    route = LiquidMorphPageRoute(
                      isInteractive: true,
                      sourceRect: const Rect.fromLTWH(16, 500, 360, 220),
                      builder: (_) => const Scaffold(body: Text('Interactive Target')),
                    );
                    Navigator.of(context).push(route);
                  },
                  child: const Text('Start Interactive'),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('Start Interactive'));
      await tester.pump();

      // Controller starts at 0.0 without auto-forwarding
      expect(route.controller?.value, 0.0);

      // Scroll drag drives controller directly
      route.controller?.value = 0.5;
      await tester.pump();
      expect(route.controller?.value, 0.5);

      // Finish scroll expansion
      route.controller?.value = 1.0;
      await tester.pumpAndSettle();
      expect(find.text('Interactive Target'), findsOneWidget);
    });
  });

 group('StationDetailScreen Unified Header Tests', () {
    testWidgets('renders unified header mirroring bottom modal', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: StationDetailScreen(
              station: testStation,
              distanceKm: 2.5,
              initialDetails: testDetails,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Station title & subtitle
      expect(find.text('Vilafranca del Penedès'), findsOneWidget);
      expect(find.textContaining('Estació: Vilafranca del Penedès'), findsOneWidget);

      // Actions: refresh & close
      expect(find.byIcon(CupertinoIcons.arrow_clockwise), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.xmark), findsOneWidget);

      // Reading row: 1.2 mm and municipal forecast badge
      expect(find.text('1.2'), findsOneWidget);
      expect(find.text('mm'), findsOneWidget);
      expect(find.text('Predicció municipal'), findsOneWidget);
      expect(find.text('Pluja feble'), findsOneWidget);

      // Metadata badges
      expect(find.text('219 m'), findsOneWidget);
      expect(find.text('Operativa'), findsOneWidget);
      expect(find.text('Alt Penedès'), findsOneWidget);
    });

    testWidgets('tapping close xmark button pops the screen', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      CupertinoPageRoute(
                        builder: (_) => StationDetailScreen(
                          station: testStation,
                          initialDetails: testDetails,
                        ),
                      ),
                    );
                  },
                  child: const Text('Open Station'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Station'));
      await tester.pumpAndSettle();

      expect(find.text('Vilafranca del Penedès'), findsOneWidget);

      // Tap close button
      await tester.tap(find.byIcon(CupertinoIcons.xmark));
      await tester.pumpAndSettle();

      expect(find.text('Open Station'), findsOneWidget);
    });
  });
}
