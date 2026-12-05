/// Tests for the Live Update presentation layer (LIVE_UPDATE_PLAN.md §1–§4):
/// shared state formatting, dispatcher dedupe/routing, and the in-app Liquid
/// Crystal overlay choreography (appear → expand → tick → dismiss).
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/core/services/rain_alert/rain_live_update_state.dart';
import 'package:radarcat/presentation/widgets/rain_live_overlay.dart';

RainLiveUpdateState _sample({
  RainLivePhase phase = RainLivePhase.imminent,
  DateTime? arrival,
}) {
  return RainLiveUpdateState(
    phase: phase,
    locationName: 'Girona',
    arrivalAtUtc: arrival ?? DateTime.now().toUtc().add(const Duration(minutes: 30)),
    intensityLabel: 'moderada',
  );
}

void main() {
  // Fixed clock so countdown math is deterministic.
  final nowUtc = DateTime.parse('2025-06-01T10:00:00Z');
  final arrivalUtc = nowUtc.add(const Duration(minutes: 30));

  group('rainLiveUpdateText (plan §1.1 wording)', () {
    test('watching names the location, no countdown', () {
      final text = rainLiveUpdateText(_sample(phase: RainLivePhase.watching));
      expect(text, 'Vigilant pluja a Girona');
    });

    test('imminent counts down with intensity', () {
      final text = rainLiveUpdateText(
        _sample(arrival: arrivalUtc),
        nowUtc: nowUtc,
      );
      expect(text, 'Pluja a Girona en ~30 min · intensitat moderada');
    });

    test('ongoing reports rain in progress', () {
      final text = rainLiveUpdateText(_sample(phase: RainLivePhase.ongoing));
      expect(text, 'Pluja en curs a Girona');
    });

    test('stale arrival never reads negative', () {
      final text = rainLiveUpdateText(
        _sample(arrival: nowUtc.subtract(const Duration(minutes: 5))),
        nowUtc: nowUtc,
      );
      expect(text, 'Pluja a Girona en ~0 min · intensitat moderada');
    });

    test('closed renders nothing', () {
      expect(rainLiveUpdateText(_sample(phase: RainLivePhase.closed)), '');
    });
  });

  group('RainLiveUpdateDispatcher (plan §1.2)', () {
    // The dispatcher is a singleton: reset its dedupe between tests.
    setUp(() async {
      final dispatcher = RainLiveUpdateDispatcher.instance;
      dispatcher.registerInAppHandler(null);
      await dispatcher.close();
    });

    test('presents to the in-app handler and dedupes identical states',
        () async {
      final dispatcher = RainLiveUpdateDispatcher.instance;
      final received = <RainLiveUpdateState>[];
      dispatcher.registerInAppHandler((state) async {
        received.add(state);
        return true;
      });
      addTearDown(() => dispatcher.registerInAppHandler(null));

      // Real-clock arrivals: the dispatcher's dedupe computes the body with
      // the current time, so minute-precision bodies must stay distinct.
      await dispatcher.present(
        _sample(arrival: DateTime.now().toUtc().add(const Duration(minutes: 30))),
      );
      await dispatcher.present(
        _sample(arrival: DateTime.now().toUtc().add(const Duration(minutes: 30))),
      ); // suppressed
      expect(received, hasLength(1));
      expect(received.single.phase, RainLivePhase.imminent);
    });

    test('a text change re-presents even within the same phase', () async {
      final dispatcher = RainLiveUpdateDispatcher.instance;
      final received = <RainLiveUpdateState>[];
      dispatcher.registerInAppHandler((state) async {
        received.add(state);
        return true;
      });
      addTearDown(() => dispatcher.registerInAppHandler(null));

      await dispatcher.present(
        _sample(arrival: DateTime.now().toUtc().add(const Duration(minutes: 30))),
      );
      await dispatcher.present(
        _sample(arrival: DateTime.now().toUtc().add(const Duration(minutes: 10))),
      );
      expect(received, hasLength(2));
    });

    test('close resets the dedupe and withdraws with a closed state',
        () async {
      final dispatcher = RainLiveUpdateDispatcher.instance;
      final received = <RainLiveUpdateState>[];
      dispatcher.registerInAppHandler((state) async {
        received.add(state);
        return true;
      });
      addTearDown(() => dispatcher.registerInAppHandler(null));

      await dispatcher.present(
        _sample(arrival: DateTime.now().toUtc().add(const Duration(minutes: 30))),
      );
      await dispatcher.close();
      await dispatcher.present(
        _sample(arrival: DateTime.now().toUtc().add(const Duration(minutes: 30))),
      ); // not suppressed
      expect(received, hasLength(3));
      expect(received[1].phase, RainLivePhase.closed);
      expect(received[2].phase, RainLivePhase.imminent);
    });
  });

  group('RainLiveOverlayController (plan §3 choreography)', () {
    testWidgets('appears with content, dismisses on tap', (tester) async {
      await tester.pumpWidget(MaterialApp(
        navigatorKey: rainLiveNavigatorKey,
        home: const Scaffold(body: SizedBox.expand()),
      ));

      final shown = RainLiveOverlayController.instance.show(_sample());
      expect(shown, isTrue);

      // Entrance spring (420 ms) + rain gem loop → pump fixed steps, never
      // pumpAndSettle (the gem repeats forever by design).
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Pluja a Girona'), findsOneWidget);
      expect(find.textContaining('Arriba en ~'), findsOneWidget);
      expect(find.textContaining('intensitat moderada'), findsOneWidget);

      await tester.tap(find.text('Pluja a Girona'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(); // flush the rebuild after OverlayEntry.remove()
      expect(find.text('Pluja a Girona'), findsNothing);
    });

    testWidgets('auto-dismisses after ~8 s', (tester) async {
      await tester.pumpWidget(MaterialApp(
        navigatorKey: rainLiveNavigatorKey,
        home: const Scaffold(body: SizedBox.expand()),
      ));

      expect(RainLiveOverlayController.instance.show(_sample()), isTrue);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Pluja a Girona'), findsOneWidget);

      await tester.pump(const Duration(seconds: 9));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(); // flush the rebuild after OverlayEntry.remove()
      expect(find.text('Pluja a Girona'), findsNothing);
    });

    testWidgets('no root navigator → returns false so the dispatcher can '
        'fall back to the system notification', (tester) async {
      // No MaterialApp / navigator key attached.
      final shown = RainLiveOverlayController.instance.show(_sample());
      expect(shown, isFalse);
    });
  });
}
