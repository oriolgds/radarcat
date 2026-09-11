import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:radarcat/data/models/radar_frame.dart';
import 'package:radarcat/presentation/providers/radar_providers.dart';
import 'package:radarcat/presentation/widgets/timeline_slider.dart';

class MockTimelineNotifier extends StateNotifier<TimelineState> implements TimelineNotifier {
  MockTimelineNotifier(super.state);

  @override
  void setIndex(int newIndex) {
    if (state.frames.isEmpty) return;
    state = state.copyWith(currentIndex: newIndex.clamp(0, state.frames.length - 1));
  }

  @override
  void togglePlay([bool? forcePlay]) {
    final next = forcePlay ?? !state.isPlaying;
    state = state.copyWith(isPlaying: next);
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

  testWidgets('TimelineSlider displays ARA badge and no jump button when at last observation frame',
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
        overrides: [
          timelineProvider.overrideWith((ref) => mockNotifier),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                child: TimelineSlider(),
              ),
            ),
          ),
        ),
      ),
    );

    // Should show the ARA status badge
    expect(find.text('ARA'), findsOneWidget);
    // Should NOT show the jump-to-now button because we are already at Ara
    expect(find.byIcon(Icons.replay_rounded), findsNothing);
    // Should show range indicators with color dots
    expect(find.text('Observació'), findsOneWidget);
    expect(find.text('Predicció (+1h)'), findsOneWidget);
    // Counter shows 3/5
    expect(find.text('3/5'), findsOneWidget);
  });

  testWidgets('TimelineSlider displays intuitive Ara jump button when moved into past and jumps back on tap',
      (WidgetTester tester) async {
    final mockNotifier = MockTimelineNotifier(
      TimelineState(
        frames: frames,
        currentIndex: 0, // In past observation (frame 1 of 5)
        isLoading: false,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          timelineProvider.overrideWith((ref) => mockNotifier),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                child: TimelineSlider(),
              ),
            ),
          ),
        ),
      ),
    );

    // Jump button is visible with replay icon and "Ara" label
    expect(find.byIcon(Icons.replay_rounded), findsOneWidget);
    expect(find.text('Ara'), findsOneWidget);
    expect(find.text('1/5'), findsOneWidget);

    // Tap on the Ara button
    await tester.tap(find.byIcon(Icons.replay_rounded));
    await tester.pump();

    // Notifier state should now be at index 2 (last observation)
    expect(mockNotifier.state.currentIndex, 2);
  });

  testWidgets('TimelineSlider displays PRED badge and Ara button when in prediction range',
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
        overrides: [
          timelineProvider.overrideWith((ref) => mockNotifier),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                child: TimelineSlider(),
              ),
            ),
          ),
        ),
      ),
    );

    // Shows PRED. +12m badge
    expect(find.text('PRED. +12m'), findsOneWidget);
    // Jump button is visible
    expect(find.byIcon(Icons.replay_rounded), findsOneWidget);
    expect(find.text('Ara'), findsOneWidget);
    expect(find.text('5/5'), findsOneWidget);
  });
}
