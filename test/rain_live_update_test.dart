/// Tests for the Live Update presentation layer (LIVE_UPDATE_PLAN.md §1–§4):
/// shared state formatting and the dispatcher's dedupe/cancel flow against a
/// fake poster (the production poster is the Android Live Update notification).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/core/services/rain_alert/rain_live_update_state.dart';

RainLiveUpdateState _sample({
  RainLivePhase phase = RainLivePhase.imminent,
  DateTime? arrival,
}) {
  return RainLiveUpdateState(
    phase: phase,
    locationName: 'Girona',
    arrivalAtUtc:
        arrival ?? DateTime.now().toUtc().add(const Duration(minutes: 30)),
    intensityLabel: 'moderada',
  );
}

/// Records every presented state so dispatcher tests can assert the flow.
class _FakePoster implements RainLivePoster {
  final shows = <RainLiveUpdateState>[];
  var cancels = 0;

  @override
  Future<void> show(RainLiveUpdateState state) async => shows.add(state);

  @override
  Future<void> cancel() async => cancels++;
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

    test('below two minutes the ETA switches to seconds', () {
      expect(
        rainLiveUpdateText(
          _sample(arrival: nowUtc.add(const Duration(seconds: 45))),
          nowUtc: nowUtc,
        ),
        'Pluja a Girona en ~45 s · intensitat moderada',
      );
      // Exactly two minutes stays in minute granularity.
      expect(
        rainLiveEtaLabel(
          _sample(arrival: nowUtc.add(const Duration(minutes: 2))),
          nowUtc: nowUtc,
        ),
        '~2 min',
      );
    });

    test('startingNow announces the immediate arrival', () {
      final text = rainLiveUpdateText(
        _sample(phase: RainLivePhase.startingNow),
      );
      expect(text, 'Comença a ploure ara');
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
    late _FakePoster poster;
    late RainLiveUpdateDispatcher dispatcher;

    setUp(() {
      poster = _FakePoster();
      dispatcher = RainLiveUpdateDispatcher(poster: poster);
    });

    test('presents to the poster and dedupes identical states', () async {
      await dispatcher.present(
        _sample(arrival: DateTime.now().toUtc().add(const Duration(minutes: 30))),
      );
      await dispatcher.present(
        _sample(arrival: DateTime.now().toUtc().add(const Duration(minutes: 30))),
      ); // same phase + body → suppressed
      expect(poster.shows, hasLength(1));
      expect(poster.shows.single.phase, RainLivePhase.imminent);
      expect(poster.cancels, 0);
    });

    test('a text change re-presents even within the same phase', () async {
      // Real-clock arrivals: the dedupe computes the body with the current
      // time, so minute-precision bodies must stay distinct.
      await dispatcher.present(
        _sample(arrival: DateTime.now().toUtc().add(const Duration(minutes: 30))),
      );
      await dispatcher.present(
        _sample(arrival: DateTime.now().toUtc().add(const Duration(minutes: 10))),
      );
      expect(poster.shows, hasLength(2));
    });

    test('closed withdraws via the poster and resets the dedupe', () async {
      await dispatcher.present(
        _sample(arrival: DateTime.now().toUtc().add(const Duration(minutes: 30))),
      );
      await dispatcher.close();
      expect(poster.cancels, 1);

      await dispatcher.present(
        _sample(arrival: DateTime.now().toUtc().add(const Duration(minutes: 30))),
      ); // not suppressed after a close
      expect(poster.shows, hasLength(2));
    });

    test('presenting a closed state delegates to close()', () async {
      await dispatcher.present(
        _sample(arrival: DateTime.now().toUtc().add(const Duration(minutes: 30))),
      );
      await dispatcher.present(
        const RainLiveUpdateState(
          phase: RainLivePhase.closed,
          locationName: '',
        ),
      );
      expect(poster.shows, hasLength(1)); // closed is never shown
      expect(poster.cancels, 1);
    });
  });
}
