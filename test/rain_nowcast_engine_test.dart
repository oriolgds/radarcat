// Unit tests for the pure rain-nowcast engine (RAIN_ALERT_PLAN.md §3).
//
// Fixture patches are hand-built: a square intensity grid with a rectangular
// echo of constant mm/h. Echo motion between frames is exact (whole pixels),
// so the cross-correlation matcher recovers it without noise.
//
// Fixture geometry notes (patch size 41, center 20, neighborhood radius 2):
//  - a 12-row-tall echo fully covers the vertical neighborhood, so the
//    5x5 average around a column inside the echo equals the echo intensity
//    times the fraction of wet columns;
//  - an echo with intensity 5 mm/h yields a wet neighborhood (>= 0.2 mm/h)
//    as soon as at least 1 of 25 cells is wet.
import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/domain/usecases/rain_alert_types.dart';
import 'package:radarcat/domain/usecases/rain_nowcast_engine.dart';

const patchSize = 41;
const center = 20;
final nowUtc = DateTime.utc(2025, 1, 15, 12, 0);

/// Builds a patch with a rectangular echo [x0,x1) x [y0,y1) of [intensity].
RadarPatch patch(
  DateTime timestamp, {
  required int x0,
  required int x1,
  required int y0,
  required int y1,
  double intensity = 5.0,
}) {
  final values = List<double>.filled(patchSize * patchSize, 0.0);
  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      values[y * patchSize + x] = intensity;
    }
  }
  return RadarPatch(
    timestampUtc: timestamp,
    size: patchSize,
    intensity: values,
  );
}

/// An echo `width` px wide, `motion` px/frame to the east, ending `gap`
/// px west of the center in the newest frame.
List<RadarPatch> approachingEcho({
  required int frames,
  int width = 8,
  int motion = 2,
  int gap = 4,
}) {
  return List.generate(frames, (i) {
    // i = 0 is the oldest frame, furthest west; each frame advances the
    // echo `motion` px east toward the center.
    final x1 = center - gap - (frames - 1 - i) * motion;
    return patch(
      nowUtc.subtract(Duration(minutes: 6 * (frames - 1 - i))),
      x0: x1 - width,
      x1: x1,
      y0: 14,
      y1: 26,
    );
  });
}

NowcastInput input({
  required List<RadarPatch> observed,
  required List<RadarPatch> predicted,
  double forecastProbability = 0.9,
}) {
  return NowcastInput(
    observed: observed,
    predicted: predicted,
    forecastProbability: forecastProbability,
  );
}

/// Adveccio frames: rain on the point at every 6-min step of the window.
List<RadarPatch> wetAdveccio({int count = 10}) {
  return List.generate(count, (i) {
    return patch(
      nowUtc.add(const Duration(minutes: 6) * (i + 1)),
      x0: center - 4,
      x1: center + 4,
      y0: center - 4,
      y1: center + 4,
      intensity: 3.0,
    );
  });
}

/// Adveccio frames: completely dry.
List<RadarPatch> dryAdveccio({int count = 10}) {
  return List.generate(count, (i) {
    return patch(
      nowUtc.add(const Duration(minutes: 6) * (i + 1)),
      x0: 0,
      x1: 1,
      y0: 0,
      y1: 1,
      intensity: 0.0,
    );
  });
}

const conservative = (threshold: 0.90, consensus: 0.75);

void main() {
  group('approaching echo', () {
    test('fires with full consensus and high fused probability', () {
      final engine = const RainNowcastEngine();
      final decision = engine.evaluate(
        input(
          observed: approachingEcho(frames: 3),
          predicted: wetAdveccio(),
          forecastProbability: 0.9,
        ),
        nowUtc: nowUtc,
        leadTime: const Duration(minutes: 15),
        certaintyThreshold: conservative.threshold,
        consensusMinAdvection: conservative.consensus,
      );

      expect(decision.dataFresh, isTrue);
      expect(decision.rainOngoing, isFalse);
      expect(decision.advectionProbability, 1.0);
      expect(decision.trendProbability, greaterThanOrEqualTo(0.9));
      expect(decision.arrivalTimeUtc, isNotNull);
      expect(
        decision.arrivalTimeUtc!.isBefore(nowUtc.add(const Duration(minutes: 75))),
        isTrue,
      );
      expect(decision.consensus, isTrue);
      expect(decision.fusedProbability, greaterThanOrEqualTo(0.90));
      expect(decision.shouldAlert, isTrue, reason: decision.detail);
    });

    test('arrival time lies inside the alert window', () {
      final engine = const RainNowcastEngine();
      final decision = engine.evaluate(
        input(
          observed: approachingEcho(frames: 3, width: 6, gap: 10),
          predicted: wetAdveccio(),
        ),
        nowUtc: nowUtc,
        leadTime: const Duration(minutes: 15),
        certaintyThreshold: conservative.threshold,
        consensusMinAdvection: conservative.consensus,
      );

      expect(decision.arrivalTimeUtc, isNotNull);
      // Echo starts 10 px west moving 2 px/frame -> ~6 frames (~40 min).
      final lead = decision.arrivalTimeUtc!.difference(nowUtc);
      expect(lead, greaterThan(Duration.zero));
      expect(lead, lessThanOrEqualTo(const Duration(minutes: 60)));
      expect(decision.shouldAlert, isTrue, reason: decision.detail);
    });
  });

  group('diverging echo', () {
    test('echo moving away never alerts', () {
      final engine = const RainNowcastEngine();
      // Echo east of the point, drifting further east each frame.
      final observed = List.generate(3, (i) {
        final shift = i * 2;
        return patch(
          nowUtc.subtract(Duration(minutes: 6 * (2 - i))),
          x0: center + 4 + shift,
          x1: center + 12 + shift,
          y0: 14,
          y1: 26,
        );
      });
      final decision = engine.evaluate(
        input(observed: observed, predicted: dryAdveccio(), forecastProbability: 0.3),
        nowUtc: nowUtc,
        leadTime: const Duration(minutes: 15),
        certaintyThreshold: conservative.threshold,
        consensusMinAdvection: conservative.consensus,
      );

      expect(decision.trendProbability, 0.0);
      expect(decision.advectionProbability, 0.0);
      expect(decision.shouldAlert, isFalse);
    });
  });

  group('stale or missing data', () {
    test('frame older than 15 min is not fresh and never alerts', () {
      final engine = const RainNowcastEngine();
      final observed = approachingEcho(frames: 3).map((p) {
        return RadarPatch(
          timestampUtc: p.timestampUtc.subtract(const Duration(minutes: 20)),
          size: p.size,
          intensity: p.intensity,
        );
      }).toList();
      final decision = engine.evaluate(
        input(observed: observed, predicted: wetAdveccio()),
        nowUtc: nowUtc,
        leadTime: const Duration(minutes: 15),
        certaintyThreshold: conservative.threshold,
        consensusMinAdvection: conservative.consensus,
      );

      expect(decision.dataFresh, isFalse);
      expect(decision.shouldAlert, isFalse);
    });

    test('no observed frames at all never alerts', () {
      final engine = const RainNowcastEngine();
      final decision = engine.evaluate(
        input(observed: const [], predicted: wetAdveccio()),
        nowUtc: nowUtc,
        leadTime: const Duration(minutes: 15),
        certaintyThreshold: conservative.threshold,
        consensusMinAdvection: conservative.consensus,
      );

      expect(decision.dataFresh, isFalse);
      expect(decision.shouldAlert, isFalse);
      expect(decision.rainOngoing, isFalse);
    });
  });

  group('decision gates', () {
    test('rain already on the point is an ongoing episode, not a start', () {
      final engine = const RainNowcastEngine();
      final observed = approachingEcho(frames: 3);
      final newest = observed.last;
      observed[2] = patch(
        newest.timestampUtc,
        x0: center - 4,
        x1: center + 4,
        y0: center - 4,
        y1: center + 4,
        intensity: 3.0,
      );
      final decision = engine.evaluate(
        input(observed: observed, predicted: wetAdveccio()),
        nowUtc: nowUtc,
        leadTime: const Duration(minutes: 15),
        certaintyThreshold: conservative.threshold,
        consensusMinAdvection: conservative.consensus,
      );

      expect(decision.rainOngoing, isTrue);
      expect(decision.shouldAlert, isFalse);
    });

    test('high fused probability without adveccio consensus stays silent', () {
      final engine = const RainNowcastEngine();
      // Trend and forecast push fused above a low threshold, but the
      // adveccio frames are dry -> consensus fails -> no alert.
      final decision = engine.evaluate(
        input(
          observed: approachingEcho(frames: 3),
          predicted: dryAdveccio(),
          forecastProbability: 1.0,
        ),
        nowUtc: nowUtc,
        leadTime: const Duration(minutes: 15),
        certaintyThreshold: 0.45,
        consensusMinAdvection: 0.50,
      );

      expect(decision.fusedProbability, greaterThanOrEqualTo(0.45));
      expect(decision.consensus, isFalse);
      expect(decision.shouldAlert, isFalse);
    });

    test('fused probability below the threshold stays silent', () {
      final engine = const RainNowcastEngine();
      final decision = engine.evaluate(
        input(
          observed: approachingEcho(frames: 3),
          predicted: wetAdveccio(),
          forecastProbability: 0.2,
        ),
        nowUtc: nowUtc,
        leadTime: const Duration(minutes: 15),
        // Push the threshold above what adv=1.0 + trend + 0.2 forecast reach.
        certaintyThreshold: 0.98,
        consensusMinAdvection: conservative.consensus,
      );

      expect(decision.fusedProbability, lessThan(0.98));
      expect(decision.shouldAlert, isFalse);
    });
  });

  group('risk windows and cadence', () {
    test('window wrapping midnight contains late and early hours', () {
      const w = RainRiskWindow(startHour: 22, endHour: 4);
      expect(w.contains(23), isTrue);
      expect(w.contains(2), isTrue);
      expect(w.contains(12), isFalse);
    });

    test('cadence tightens as the window approaches', () {
      const windows = [RainRiskWindow(startHour: 14, endHour: 17)];
      expect(cadenceFor(DateTime(2025, 1, 15, 9, 0), windows),
          RadarCheckCadence.none);
      expect(cadenceFor(DateTime(2025, 1, 15, 11, 30), windows),
          RadarCheckCadence.hourly);
      expect(cadenceFor(DateTime(2025, 1, 15, 13, 10), windows),
          RadarCheckCadence.minutes20);
      expect(cadenceFor(DateTime(2025, 1, 15, 13, 40), windows),
          RadarCheckCadence.minutes10);
      expect(cadenceFor(DateTime(2025, 1, 15, 14, 10), windows),
          RadarCheckCadence.minutes10);
    });

    test('quiet hours honor the wrap-around window', () {
      expect(
        isQuietHour(
          DateTime(2025, 1, 15, 23, 30),
          enabled: true,
          startHour: 22,
          endHour: 7,
        ),
        isTrue,
      );
      expect(
        isQuietHour(
          DateTime(2025, 1, 15, 12, 0),
          enabled: true,
          startHour: 22,
          endHour: 7,
        ),
        isFalse,
      );
      expect(
        isQuietHour(
          DateTime(2025, 1, 15, 23, 30),
          enabled: false,
          startHour: 22,
          endHour: 7,
        ),
        isFalse,
      );
    });
  });
}
