/// Shared value types for the rain-alert pipeline (plan §2–§3). Pure Dart.
library;

import 'dart:math' as math;

/// A small square of radar intensity values (mm/h) centered on the monitored
/// point. One patch per radar/adveccio frame.
class RadarPatch {
  final DateTime timestampUtc;

  /// Side length of the square patch; values are row-major.
  final int size;

  /// Rain intensity in mm/h, `size * size` entries, row-major.
  final List<double> intensity;

  static const int centerRadiusForAverage = 2;

  const RadarPatch({
    required this.timestampUtc,
    required this.size,
    required this.intensity,
  });

  int get center => size ~/ 2;

  double intensityAt(int y, int x) {
    if (y < 0 || x < 0 || y >= size || x >= size) return 0.0;
    return intensity[y * size + x];
  }

  /// Average intensity over a `(2*radius+1)²` square centered on
  /// (`cy`, `cx`). Out-of-patch cells count as dry.
  double neighborhoodAverage(int cy, int cx, int radius) {
    var sum = 0.0;
    var count = 0;
    for (var y = cy - radius; y <= cy + radius; y++) {
      for (var x = cx - radius; x <= cx + radius; x++) {
        sum += intensityAt(y, x);
        count++;
      }
    }
    return count == 0 ? 0.0 : sum / count;
  }

  /// Fraction of patch cells with measurable rain (≥0.2 mm/h). Used to gate
  /// motion estimation: a dry patch carries no displacement signal.
  double wetness() {
    if (intensity.isEmpty) return 0.0;
    var wet = 0;
    for (final v in intensity) {
      if (v >= 0.2) wet++;
    }
    return wet / intensity.length;
  }
}

/// One point-sample of a radar frame: timestamp + average intensity at the
/// monitored point.
class RadarPointSample {
  final DateTime timestampUtc;
  final double intensityMmh;

  const RadarPointSample({
    required this.timestampUtc,
    required this.intensityMmh,
  });
}

/// Result of the day-level forecast gate (plan §3.1).
class RainGateResult {
  /// Municipality the gate evaluated.
  final String municipalityCode;
  final String municipalityName;

  /// Maximum precipitation probability (%) across the evaluated horizon.
  final int dayMaxProbPercent;

  /// Contiguous local-hour windows with meaningful precipitation.
  final List<RainRiskWindow> riskWindows;

  /// Whether the gate was computed from a forecast that actually parsed.
  final bool ok;

  const RainGateResult({
    required this.municipalityCode,
    required this.municipalityName,
    required this.dayMaxProbPercent,
    required this.riskWindows,
    required this.ok,
  });

  /// True when the whole horizon is below [thresholdPercent] — the engine
  /// can sleep until the next daily gate (plan §2.1).
  bool canSleepFor(double thresholdPercent) =>
      !ok || dayMaxProbPercent < thresholdPercent;
}

class RainRiskWindow {
  /// Local hour of day, inclusive.
  final int startHour;

  /// Local hour of day, exclusive (wraps past midnight when < startHour).
  final int endHour;

  const RainRiskWindow({required this.startHour, required this.endHour});

  bool contains(num hour) {
    if (startHour <= endHour) {
      return hour >= startHour && hour < endHour;
    }
    return hour >= startHour || hour < endHour;
  }

  String get label => '$startHour:00–$endHour:00';
}

/// Surveillance cadence levels (plan §3.2).
enum RadarCheckCadence {
  none(0),
  hourly(60),
  minutes20(20),
  minutes10(10);

  final int minutes;

  const RadarCheckCadence(this.minutes);
}

/// Chooses the cadence from the distance to the nearest risk window.
RadarCheckCadence cadenceFor(DateTime now, List<RainRiskWindow> windows) {
  var best = RadarCheckCadence.none;
  for (final w in windows) {
    final distance = _hoursUntilWindow(now, w);
    final RadarCheckCadence level;
    if (distance <= 0.5) {
      level = RadarCheckCadence.minutes10;
    } else if (distance <= 1.0) {
      level = RadarCheckCadence.minutes20;
    } else if (distance <= 3.0) {
      level = RadarCheckCadence.hourly;
    } else {
      level = RadarCheckCadence.none;
    }
    if (level.index > best.index) best = level;
  }
  return best;
}

/// Hours from [now] until the window opens (0 while inside the window).
double _hoursUntilWindow(DateTime now, RainRiskWindow w) {
  final hour = now.hour + now.minute / 60.0;
  if (w.contains(hour)) return 0.0;
  // Fractional hours until the window's start hour next comes around.
  var delta = (w.startHour - hour) % 24;
  if (delta < 0) delta += 24;
  return delta;
}

/// Whether [now] is inside the configured quiet window (plan §5.1).
bool isQuietHour(
  DateTime now, {
  required bool enabled,
  required int startHour,
  required int endHour,
}) {
  if (!enabled) return false;
  final w = RainRiskWindow(startHour: startHour, endHour: endHour);
  return w.contains(now.hour);
}

/// Clamps to [0, 1].
double clamp01(double v) => math.min(1.0, math.max(0.0, v));
