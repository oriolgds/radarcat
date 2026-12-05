/// Rain nowcast engine (RAIN_ALERT_PLAN.md §3). Pure Dart — no Flutter, no
/// I/O — so it is unit-testable with fixture frames and reusable from the
/// WorkManager background isolate.
///
/// Inputs are small intensity patches (mm/h) sampled around the monitored
/// point from MeteoCat radar tiles (observed) and adveccio nowcast tiles
/// (predicted). The engine estimates echo motion by patch cross-correlation,
/// projects the approaching rain onto the point, and fuses adveccio coverage,
/// radar trend, and the day forecast probability into one confidence score.
library;

import 'dart:math' as math;

import 'rain_alert_types.dart';

class NowcastInput {
  /// Observed radar frames, oldest → newest. Each patch is centered on the
  /// monitored point.
  final List<RadarPatch> observed;

  /// MeteoCat adveccio (nowcast) frames, oldest → newest, same patch center.
  final List<RadarPatch> predicted;

  /// Today's municipal precipitation probability, normalized 0..1.
  final double forecastProbability;

  /// Decision horizon: lead time + 60 min (plan §3.3).
  final Duration window;

  const NowcastInput({
    required this.observed,
    required this.predicted,
    required this.forecastProbability,
    this.window = const Duration(minutes: 75),
  });
}

class NowcastDecision {
  /// Fused confidence 0..1 (plan §3.3).
  final double fusedProbability;
  final double advectionProbability;
  final double trendProbability;

  /// Predicted arrival of rain at the point (UTC), null when no arrival is
  /// seen inside the window.
  final DateTime? arrivalTimeUtc;

  /// Current rain intensity at the point (mm/h), 5×5 neighborhood.
  final double intensityNow;

  /// True when the newest observed frame is ≤ 15 min old (plan §3.4).
  final bool dataFresh;

  /// True when the adveccio nowcast independently supports the alert
  /// (plan §3.4 consensus requirement).
  final bool consensus;

  /// Rain is already falling at the point — an episode is active, not starting.
  final bool rainOngoing;

  /// Final gate result: fresh + consensus + threshold + arrival in window.
  final bool shouldAlert;

  /// Machine-readable reason for the decision (status card / breadcrumbs).
  final String detail;

  const NowcastDecision({
    required this.fusedProbability,
    required this.advectionProbability,
    required this.trendProbability,
    required this.arrivalTimeUtc,
    required this.intensityNow,
    required this.dataFresh,
    required this.consensus,
    required this.rainOngoing,
    required this.shouldAlert,
    required this.detail,
  });
}

class RainNowcastEngine {
  /// Intensity (mm/h) above which a pixel/patch counts as rain.
  static const double rainThresholdMmh = 0.2;

  /// Maximum age of the newest observed frame for data to be "fresh".
  static const Duration freshnessLimit = Duration(minutes: 15);

  /// Nominal spacing of radar frames.
  static const Duration frameInterval = Duration(minutes: 6);

  final double weightAdvection;
  final double weightTrend;
  final double weightForecast;

  const RainNowcastEngine({
    this.weightAdvection = 0.5,
    this.weightTrend = 0.3,
    this.weightForecast = 0.2,
  });

  NowcastDecision evaluate(
    NowcastInput input, {
    required DateTime nowUtc,
    required Duration leadTime,
    required double certaintyThreshold,
    required double consensusMinAdvection,
  }) {
    final obs = input.observed;
    final pred = input.predicted;
    final window = input.window;

    // ---- Freshness ---------------------------------------------------------
    final dataFresh =
        obs.isNotEmpty &&
        nowUtc.difference(obs.last.timestampUtc) <= freshnessLimit;

    // ---- Current intensity at the point ------------------------------------
    final intensityNow = obs.isEmpty ? 0.0 : _centerAverage(obs.last);
    final rainOngoing = intensityNow >= rainThresholdMmh;

    // ---- Radar trend: motion + projection ----------------------------------
    final trend = _evaluateTrend(obs, window);
    final trendProbability = trend.probability;
    final trendArrival = trend.arrivalTimeUtc;

    // ---- Adveccio coverage -------------------------------------------------
    final windowEnd = nowUtc.add(window);
    var predictedWet = 0;
    var predictedTotal = 0;
    DateTime? advArrival;
    for (final frame in pred) {
      if (frame.timestampUtc.isBefore(nowUtc) ||
          frame.timestampUtc.isAfter(windowEnd)) {
        continue;
      }
      predictedTotal++;
      if (_centerAverage(frame) >= rainThresholdMmh) {
        predictedWet++;
        advArrival ??= frame.timestampUtc;
      }
    }
    final advectionProbability = predictedTotal == 0
        ? 0.0
        : predictedWet / predictedTotal;

    // ---- Fusion (plan §3.3) ------------------------------------------------
    var fused =
        weightAdvection * advectionProbability +
        weightTrend * trendProbability +
        weightForecast * input.forecastProbability.clamp(0.0, 1.0);
    fused = fused.clamp(0.0, 1.0);

    // ---- Consensus (plan §3.4) ---------------------------------------------
    final consensus =
        advectionProbability >= consensusMinAdvection &&
        (trendProbability >= 0.5 || input.forecastProbability >= 0.5);

    // ---- Arrival: adveccio first, radar projection as fallback -------------
    final arrivalTimeUtc = advArrival ?? trendArrival;

    final withinWindow =
        arrivalTimeUtc != null && !arrivalTimeUtc.isAfter(nowUtc.add(window));

    final shouldAlert =
        dataFresh &&
        !rainOngoing &&
        consensus &&
        withinWindow &&
        fused >= certaintyThreshold;

    final parts = <String>[
      'fresh=${dataFresh ? 'sí' : 'no'}',
      'adv=${advectionProbability.toStringAsFixed(2)}',
      'trend=${trendProbability.toStringAsFixed(2)}',
      'fused=${fused.toStringAsFixed(3)}',
      if (rainOngoing) 'pluja-en-curs',
      if (!consensus) 'sense-consens',
      if (arrivalTimeUtc != null)
        'arribada=${arrivalTimeUtc.toIso8601String()}'
      else
        'sense-arribada',
    ];

    return NowcastDecision(
      fusedProbability: fused,
      advectionProbability: advectionProbability,
      trendProbability: trendProbability,
      arrivalTimeUtc: arrivalTimeUtc,
      intensityNow: intensityNow,
      dataFresh: dataFresh,
      consensus: consensus,
      rainOngoing: rainOngoing,
      shouldAlert: shouldAlert,
      detail: parts.join(' · '),
    );
  }

  /// Average intensity over the central 5×5 of a patch (plan §3.3).
  static double _centerAverage(RadarPatch patch) {
    return patch.neighborhoodAverage(patch.center, patch.center, 2);
  }

  _TrendResult _evaluateTrend(List<RadarPatch> obs, Duration window) {
    if (obs.length < 2) {
      return const _TrendResult(probability: 0.0, arrivalTimeUtc: null);
    }

    final newest = obs.last;
    final previous = obs[obs.length - 2];

    // Cross-correlate the two newest patches to estimate the echo motion
    // vector (px per 6-min frame). Negative displacement means the echo
    // moved toward smaller coordinates.
    final displacement = _estimateDisplacement(previous, newest);
    if (displacement == null) {
      return const _TrendResult(probability: 0.0, arrivalTimeUtc: null);
    }

    final (dx, dy) = displacement;
    if (dx == 0 && dy == 0) {
      // No measurable motion; fall back to persistence on the point.
      final current = _centerAverage(newest);
      return _TrendResult(
        probability: current >= rainThresholdMmh ? 1.0 : 0.0,
        arrivalTimeUtc: current >= rainThresholdMmh
            ? newest.timestampUtc
            : null,
      );
    }

    // Advect: the matcher returns the displacement d such that
    // previous(p + d) == newest(p), i.e. the true echo motion is -d.
    // Content that reaches the point after k frames therefore sits at
    // offset -(motion)*k = +(dx,dy)*k in the newest frame.
    final maxSteps = (window.inMinutes / frameInterval.inMinutes).ceil();
    final steps = math.min(maxSteps, (newest.size ~/ 2 - 1) ~/ _maxAbs(dx, dy));
    var consecutiveWet = 0;
    var bestConsecutive = 0;
    var maxProjected = 0.0;
    DateTime? arrival;
    for (var k = 1; k <= math.max(1, steps); k++) {
      final t = newest.timestampUtc.add(frameInterval * k);
      if (t.isAfter(newest.timestampUtc.add(window))) break;
      final intensity = newest.neighborhoodAverage(
        newest.center + dy * k,
        newest.center + dx * k,
        2,
      );
      maxProjected = math.max(maxProjected, intensity);
      if (intensity >= rainThresholdMmh) {
        consecutiveWet++;
        if (consecutiveWet >= 2 && arrival == null) {
          arrival = t;
        }
      } else {
        consecutiveWet = 0;
      }
      bestConsecutive = math.max(bestConsecutive, consecutiveWet);
    }

    if (maxProjected < rainThresholdMmh) {
      return const _TrendResult(probability: 0.0, arrivalTimeUtc: null);
    }

    // Saturate at ~2 mm/h; demand ≥2 consecutive projected wet steps for a
    // confident trend (single-frame flickers don't count).
    final intensityFactor = (maxProjected / 2.0).clamp(0.0, 1.0);
    final confidence = bestConsecutive >= 3
        ? 1.0
        : bestConsecutive == 2
        ? 0.85
        : 0.5;
    return _TrendResult(
      probability: intensityFactor * confidence,
      arrivalTimeUtc: arrival,
    );
  }

  static int _maxAbs(int a, int b) => math.max(a.abs(), b.abs());

  /// Sum-of-squared-difference search over ±[searchRadius] px between the two
  /// frames. Returns the displacement (dx, dy) of echo motion per frame, or
  /// null when either patch has no rain signal at all.
  (int, int)? _estimateDisplacement(RadarPatch previous, RadarPatch newest) {
    if (previous.wetness() == 0 || newest.wetness() == 0) return null;

    const searchRadius = 10;
    var bestScore = double.infinity;
    var bestDx = 0;
    var bestDy = 0;

    for (var dy = -searchRadius; dy <= searchRadius; dy++) {
      for (var dx = -searchRadius; dx <= searchRadius; dx++) {
        var score = 0.0;
        var samples = 0;
        // Compare the central region of both patches under the hypothesis
        // that content moved by (dx, dy).
        for (var y = 6; y < newest.size - 6; y += 2) {
          for (var x = 6; x < newest.size - 6; x += 2) {
            final px = x + dx;
            final py = y + dy;
            if (px < 0 ||
                py < 0 ||
                px >= previous.size ||
                py >= previous.size) {
              continue;
            }
            final diff =
                previous.intensityAt(py, px) - newest.intensityAt(y, x);
            score += diff * diff;
            samples++;
          }
        }
        if (samples < 25) continue;
        // Prefer smaller displacements on ties (echoes rarely teleport).
        score += (dx.abs() + dy.abs()) * 0.0005;
        if (score < bestScore) {
          bestScore = score;
          bestDx = dx;
          bestDy = dy;
        }
      }
    }

    // A null displacement with no rain near the point carries no trend
    // information; treat as "no motion" only when the patch is actually wet.
    if (bestScore == double.infinity) return null;
    return (bestDx, bestDy);
  }
}

class _TrendResult {
  final double probability;
  final DateTime? arrivalTimeUtc;

  const _TrendResult({required this.probability, required this.arrivalTimeUtc});
}
