import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:latlong2/latlong.dart';
import 'package:radarcat/data/models/radar_frame.dart';
import 'package:radarcat/domain/entities/app_entities.dart';
import 'package:radarcat/domain/entities/xema_entities.dart';
import 'package:radarcat/presentation/providers/precipitation_providers.dart';
import 'package:radarcat/presentation/providers/radar_providers.dart';
import 'package:radarcat/presentation/screens/station_detail_screen.dart';
import 'package:radarcat/presentation/widgets/cupertino_glass.dart';
import 'package:radarcat/presentation/widgets/timeline_slider.dart';

class MockTimelineNotifier extends StateNotifier<TimelineState>
    implements TimelineNotifier {
  MockTimelineNotifier(super.state);

  @override
  void setIndex(int newIndex) {
    if (state.frames.isEmpty) return;
    state = state.copyWith(
      currentIndex: newIndex.clamp(0, state.frames.length - 1),
    );
  }

  @override
  void togglePlay([bool? forcePlay]) {
    final next = forcePlay ?? !state.isPlaying;
    state = state.copyWith(isPlaying: next);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MockPointPrecipNotifier extends StateNotifier<PointPrecipitationState>
    implements PointPrecipitationNotifier {
  MockPointPrecipNotifier(super.state);

  @override
  void clear() {
    state = const PointPrecipitationState();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final baseUtc = DateTime.utc(2026, 9, 11, 20, 0);

  // 3 observation frames (0, 1, 2) and 2 prediction frames (3, 4)
  final frames = [
    RadarFrame(baseUtc.subtract(const Duration(minutes: 12))),
    RadarFrame(baseUtc.subtract(const Duration(minutes: 6))),
    RadarFrame(baseUtc), // Last observation: index 2 ("Ara")
    RadarFrame(
      baseUtc.add(const Duration(minutes: 6)),
      isPrediction: true,
      predictionBaseDateUtc: baseUtc,
    ),
    RadarFrame(
      baseUtc.add(const Duration(minutes: 12)),
      isPrediction: true,
      predictionBaseDateUtc: baseUtc,
    ),
  ];

  testWidgets(
    'TimelineSlider displays En directe badge and no jump button when at last observation frame',
    (WidgetTester tester) async {
      final mockNotifier = MockTimelineNotifier(
        TimelineState(
          frames: frames,
          currentIndex: 2, // At "Ara"
          isLoading: false,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [timelineProvider.overrideWith((ref) => mockNotifier)],
          child: const MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(width: 400, child: TimelineSlider()),
              ),
            ),
          ),
        ),
      );

      // Should show the EN DIRECTE status badge
      expect(find.text('EN DIRECTE'), findsOneWidget);
      // Should NOT show the jump-to-now button because we are already at Ara
      expect(find.byIcon(CupertinoIcons.arrow_counterclockwise), findsNothing);
      // Chrono-Scrubber is rendered
      expect(find.byType(RadarChronoScrubber), findsOneWidget);
    },
  );

  testWidgets(
    'TimelineSlider displays intuitive Tornar a Ara jump button and past offset when moved into past',
    (WidgetTester tester) async {
      final mockNotifier = MockTimelineNotifier(
        TimelineState(
          frames: frames,
          currentIndex: 0, // 12 minutes in past
          isLoading: false,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [timelineProvider.overrideWith((ref) => mockNotifier)],
          child: const MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(width: 400, child: TimelineSlider()),
              ),
            ),
          ),
        ),
      );

      // Jump button is visible with replay icon and "Tornar a Ara" label
      expect(find.byIcon(CupertinoIcons.arrow_counterclockwise), findsOneWidget);
      expect(find.text('Tornar a Ara'), findsOneWidget);
      // Shows past relative offset
      expect(find.text('Fa 12 min · Observació'), findsOneWidget);

      // Tap on the Tornar a Ara button
      await tester.tap(find.byIcon(CupertinoIcons.arrow_counterclockwise));
      await tester.pump();

      // Notifier state should now be at index 2 (last observation)
      expect(mockNotifier.state.currentIndex, 2);
    },
  );

  testWidgets(
    'TimelineSlider displays Previsio offset and Tornar a Ara button when in prediction range',
    (WidgetTester tester) async {
      final mockNotifier = MockTimelineNotifier(
        TimelineState(
          frames: frames,
          currentIndex: 4, // Prediction frame (+12m)
          isLoading: false,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [timelineProvider.overrideWith((ref) => mockNotifier)],
          child: const MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(width: 400, child: TimelineSlider()),
              ),
            ),
          ),
        ),
      );

      // Shows En +12 min · Previsió text
      expect(find.text('En +12 min · Previsió'), findsOneWidget);
      // Jump button is visible
      expect(find.byIcon(CupertinoIcons.arrow_counterclockwise), findsOneWidget);
      expect(find.text('Tornar a Ara'), findsOneWidget);
    },
  );

  testWidgets(
    'TimelineSlider displays refined loading capsule when point precipitation is loading',
    (WidgetTester tester) async {
      final mockNotifier = MockTimelineNotifier(
        TimelineState(
          frames: frames,
          currentIndex: 2,
          isLoading: false,
        ),
      );

      final precipState = PointPrecipitationState(
        isLoading: true,
        locationName: 'Subirats',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            timelineProvider.overrideWith((ref) => mockNotifier),
            pointPrecipitationProvider.overrideWith(
              (ref) => MockPointPrecipNotifier(precipState),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(width: 400, height: 800, child: TimelineSlider()),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Location name is displayed in the pinned header
      expect(find.text('Subirats'), findsOneWidget);

      // Loading capsule is displayed
      expect(find.text('Consultant dades del radar...'), findsOneWidget);

      // Timeline controls are displayed below
      expect(find.text('EN DIRECTE'), findsOneWidget);
    },
  );

  testWidgets(
    'TimelineSlider smoothly dismisses modal and clears provider on close tap',
    (WidgetTester tester) async {
      final mockTimelineNotifier = MockTimelineNotifier(
        TimelineState(
          frames: frames,
          currentIndex: 2,
          isLoading: false,
        ),
      );

      final mockPrecipNotifier = MockPointPrecipNotifier(
        PointPrecipitationState(
          isLoading: true,
          locationName: 'Subirats',
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            timelineProvider.overrideWith((ref) => mockTimelineNotifier),
            pointPrecipitationProvider.overrideWith((ref) => mockPrecipNotifier),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(width: 400, height: 800, child: TimelineSlider()),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Subirats'), findsOneWidget);

      // Tap on close button
      await tester.tap(find.byIcon(CupertinoIcons.xmark).hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Provider should be cleared
      expect(mockPrecipNotifier.state.isLoading, false);
      expect(mockPrecipNotifier.state.locationName, isNull);
    },
  );

  testWidgets(
    'TimelineSlider expands directly to full StationDetailView on small upward swipe',
    (WidgetTester tester) async {
      final mockTimelineNotifier = MockTimelineNotifier(
        TimelineState(
          frames: frames,
          currentIndex: 2,
          isLoading: false,
        ),
      );

      const station = XemaStation(
        code: 'D5',
        name: 'Castellbisbal',
        lat: 41.47,
        lon: 1.98,
        altitude: 120.0,
        comarca: 'Vallès Occidental',
        status: 'Operativa',
      );

      final details = XemaStationDetails(
        station: station,
        date: DateTime(2026, 10, 10),
        summary: const XemaDailySummary(
          avgTemp: 18.5,
          maxTemp: 22.0,
          minTemp: 14.0,
          avgHumidity: 65.0,
          totalPrecipitationMm: 0.0,
          maxWindGust: 20.0,
          solarRadiation: 15.0,
          avgPressure: 1015.0,
        ),
        periods: const [],
        precipitationSeries: const [],
        temperatureSeries: const [],
        humiditySeries: const [],
        windSpeedSeries: const [],
      );

      final mockPrecipNotifier = MockPointPrecipNotifier(
        PointPrecipitationState(
          isLoading: false,
          locationName: 'Castellbisbal',
          nearestStation: station,
          stationDistanceKm: 1.2,
          stationDetails: details,
          result: const PrecipPointResult(
            point: LatLng(41.47, 1.98),
            totalMm: 0.0,
            incomplete: false,
            series: [],
          ),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            timelineProvider.overrideWith((ref) => mockTimelineNotifier),
            pointPrecipitationProvider.overrideWith((ref) => mockPrecipNotifier),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(width: 400, height: 800, child: TimelineSlider()),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Castellbisbal'), findsOneWidget);

      // Perform a small upward swipe on the card
      await tester.drag(find.text('Castellbisbal'), const Offset(0, -60));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // After upward drag, it expanded to show full StationDetailView
      expect(find.byType(StationDetailView), findsOneWidget);
    },
  );

  testWidgets(
    'TimelinePlayerControls remains rendered and fixed when station card is active',
    (tester) async {
      final mockTimelineNotifier = MockTimelineNotifier(
        TimelineState(
          frames: frames,
          currentIndex: 2,
          isPlaying: false,
        ),
      );

      final mockPrecipNotifier = MockPointPrecipNotifier(
        PointPrecipitationState(
          tappedPoint: const LatLng(41.47, 1.98),
          locationName: 'Castellbisbal',
          nearestStation: const XemaStation(
            code: 'UG',
            name: 'Castellbisbal',
            lat: 41.47,
            lon: 1.98,
          ),
          result: const PrecipPointResult(
            point: LatLng(41.47, 1.98),
            totalMm: 0.0,
            incomplete: false,
            series: [],
          ),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            timelineProvider.overrideWith((ref) => mockTimelineNotifier),
            pointPrecipitationProvider.overrideWith((ref) => mockPrecipNotifier),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(width: 400, height: 800, child: TimelineSlider()),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Both the station header and timeline controls are rendered
      expect(find.text('Castellbisbal'), findsOneWidget);
      expect(find.byType(TimelinePlayerControls), findsOneWidget);

      // Verify that TimelinePlayerControls and station preview are united within a single CupertinoGlassContainer
      expect(find.byType(CupertinoGlassContainer), findsOneWidget);
      final glassContainer = tester.widget<CupertinoGlassContainer>(
        find.byType(CupertinoGlassContainer),
      );
      expect(
        find.descendant(
          of: find.byType(CupertinoGlassContainer),
          matching: find.byType(TimelinePlayerControls),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(CupertinoGlassContainer),
          matching: find.text('Castellbisbal'),
        ),
        findsOneWidget,
      );
      expect(glassContainer.customBorderRadius, isNotNull);
      final borderRad = glassContainer.customBorderRadius as BorderRadius;
      expect(borderRad.topLeft, equals(const Radius.circular(26.0)));
      expect(borderRad.topRight, equals(const Radius.circular(26.0)));
      expect(borderRad.bottomLeft, equals(const Radius.circular(26.0)));
      expect(borderRad.bottomRight, equals(const Radius.circular(26.0)));
      expect(glassContainer.hideTopBorder, isFalse);

      // Verify centered prompt text
      expect(find.text('Llisca cap amunt per veure més detalls'), findsOneWidget);
    },
  );

  testWidgets(
    'Sliding slowly down from expanded details view collapses to modal without dismissing',
    (tester) async {
      final mockTimelineNotifier = MockTimelineNotifier(
        TimelineState(
          frames: frames,
          currentIndex: 2,
          isLoading: false,
        ),
      );

      const station = XemaStation(
        code: 'D5',
        name: 'Castellbisbal',
        lat: 41.47,
        lon: 1.98,
        altitude: 120.0,
        comarca: 'Vallès Occidental',
        status: 'Operativa',
      );

      final details = XemaStationDetails(
        station: station,
        date: DateTime(2026, 10, 10),
        summary: const XemaDailySummary(
          avgTemp: 18.5,
          maxTemp: 22.0,
          minTemp: 14.0,
          avgHumidity: 65.0,
          totalPrecipitationMm: 0.0,
          maxWindGust: 20.0,
          solarRadiation: 15.0,
          avgPressure: 1015.0,
        ),
        periods: const [],
        precipitationSeries: const [],
        temperatureSeries: const [],
        humiditySeries: const [],
        windSpeedSeries: const [],
      );

      final mockPrecipNotifier = MockPointPrecipNotifier(
        PointPrecipitationState(
          isLoading: false,
          locationName: 'Castellbisbal',
          nearestStation: station,
          stationDistanceKm: 1.2,
          stationDetails: details,
          result: const PrecipPointResult(
            point: LatLng(41.47, 1.98),
            totalMm: 0.0,
            incomplete: false,
            series: [],
          ),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            timelineProvider.overrideWith((ref) => mockTimelineNotifier),
            pointPrecipitationProvider.overrideWith((ref) => mockPrecipNotifier),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(width: 400, height: 800, child: TimelineSlider()),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Expand to details page
      await tester.drag(find.text('Castellbisbal'), const Offset(0, -60));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(StationDetailView), findsOneWidget);

      // Now slowly drag down from the header by -40 px
      await tester.drag(find.text('Castellbisbal'), const Offset(0, 40));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // It should collapse down to modal preview, NOT dismiss
      expect(find.text('Castellbisbal'), findsOneWidget);
      expect(mockPrecipNotifier.state.locationName, equals('Castellbisbal'));
    },
  );

  testWidgets(
    'TimelineSlider dynamically adapts dock height and preserves top padding upon frames loading without modal interaction',
    (WidgetTester tester) async {
      final mockTimelineNotifier = MockTimelineNotifier(
        const TimelineState(
          frames: [],
          currentIndex: 0,
          isLoading: true,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            timelineProvider.overrideWith((ref) => mockTimelineNotifier),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(width: 400, height: 800, child: TimelineSlider()),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final initialGlassBox = tester.renderObject<RenderBox>(
        find.byType(CupertinoGlassContainer),
      );
      final initialHeight = initialGlassBox.size.height;
      expect(initialHeight, greaterThanOrEqualTo(110.0));
      final initialGlassTop =
          tester.getTopLeft(find.byType(CupertinoGlassContainer)).dy;
      final initialControlsTop =
          tester.getTopLeft(find.byType(TimelinePlayerControls)).dy;
      expect(initialControlsTop - initialGlassTop, equals(12.0));

      // Simulate radar frames loading with prediction frames
      mockTimelineNotifier.state = TimelineState(
        frames: frames,
        currentIndex: 2,
        isLoading: false,
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final updatedGlassBox = tester.renderObject<RenderBox>(
        find.byType(CupertinoGlassContainer),
      );
      expect(updatedGlassBox.size.height, greaterThanOrEqualTo(110.0));

      // Verify top padding above TimelinePlayerControls is preserved (~12.0)
      final glassTop = tester.getTopLeft(find.byType(CupertinoGlassContainer)).dy;
      final controlsTop =
          tester.getTopLeft(find.byType(TimelinePlayerControls)).dy;
      expect(controlsTop - glassTop, equals(12.0));
    },
  );
}


