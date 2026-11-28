/// Typed configuration for the "Alerta de Pluja" rain nowcast experiment
/// (RAIN_ALERT_PLAN.md §5.2). The background engine reads only this model —
/// never raw [SharedPreferences] — so the whole pipeline stays testable.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// How eager the engine is to fire. Each level maps to a minimum fused
/// confidence threshold plus a nowcast-consensus requirement.
enum RainAlertSensitivity {
  /// ~zero false alarms: high threshold AND full adveccio consensus.
  conservative,

  /// Balanced default.
  balanced,

  /// Fires earlier, tolerates more uncertainty.
  sensitive,
}

/// Where the monitored point comes from.
enum RainAlertLocationMode {
  /// Follows the GPS position (requires background location permission).
  alwaysGps,

  /// Only monitors saved favorites; works without background permission.
  favoritesOnly,
}

/// Cap on how often radar checks can run during surveillance (battery vs.
/// lead-time tradeoff, plan §5.1).
enum RainAlertMaxCadence {
  minutes10(10),
  minutes20(20),
  minutes30(30);

  final int minutes;

  const RainAlertMaxCadence(this.minutes);
}

class RainAlertConfig {
  final bool enabled;

  /// Minutes before the predicted arrival to notify (plan default 15).
  final int leadTimeMinutes;

  final RainAlertSensitivity sensitivity;

  final RainAlertLocationMode locationMode;

  final bool quietHoursEnabled;

  /// Local hour [0..23] the quiet window starts at.
  final int quietStartHour;

  /// Local hour [0..23] the quiet window ends at.
  final int quietEndHour;

  /// How many days ahead the forecast gate looks (plan §5.1 "Rang de dies").
  final int forecastHorizonDays;

  /// Surveillance cadence cap.
  final RainAlertMaxCadence maxCadence;

  /// Day-level gate: below this max probability the engine sleeps all day.
  final double dayGateProbability;

  // Fusion weights (plan §3.3). The adveccio (MeteoCat nowcast) frames are the
  // primary signal; radar trend and the day forecast adjust the confidence.
  final double weightAdvection;
  final double weightTrend;
  final double weightForecast;

  const RainAlertConfig({
    this.enabled = false,
    this.leadTimeMinutes = 15,
    this.sensitivity = RainAlertSensitivity.conservative,
    this.locationMode = RainAlertLocationMode.alwaysGps,
    this.quietHoursEnabled = false,
    this.quietStartHour = 23,
    this.quietEndHour = 8,
    this.forecastHorizonDays = 1,
    this.maxCadence = RainAlertMaxCadence.minutes10,
    this.dayGateProbability = 0.05,
    this.weightAdvection = 0.5,
    this.weightTrend = 0.3,
    this.weightForecast = 0.2,
  });

  /// Minimum fused probability required to fire, per sensitivity.
  ///
  /// Note on the plan's "99 %": no nowcast is objectively 99 % accurate. The
  /// conservative level pairs a high fused-probability bar with a hard
  /// consensus requirement (adveccio frames independently showing rain, plan
  /// §3.4), which is what actually suppresses false alarms.
  double get certaintyThreshold {
    switch (sensitivity) {
      case RainAlertSensitivity.conservative:
        return 0.90;
      case RainAlertSensitivity.balanced:
        return 0.80;
      case RainAlertSensitivity.sensitive:
        return 0.70;
    }
  }

  /// Minimum adveccio coverage required for consensus (plan §3.4).
  double get consensusMinAdvection {
    switch (sensitivity) {
      case RainAlertSensitivity.conservative:
        return 0.75;
      case RainAlertSensitivity.balanced:
        return 0.60;
      case RainAlertSensitivity.sensitive:
        return 0.50;
    }
  }

  RainAlertConfig copyWith({
    bool? enabled,
    int? leadTimeMinutes,
    RainAlertSensitivity? sensitivity,
    RainAlertLocationMode? locationMode,
    bool? quietHoursEnabled,
    int? quietStartHour,
    int? quietEndHour,
    int? forecastHorizonDays,
    RainAlertMaxCadence? maxCadence,
    double? dayGateProbability,
    double? weightAdvection,
    double? weightTrend,
    double? weightForecast,
  }) {
    return RainAlertConfig(
      enabled: enabled ?? this.enabled,
      leadTimeMinutes: leadTimeMinutes ?? this.leadTimeMinutes,
      sensitivity: sensitivity ?? this.sensitivity,
      locationMode: locationMode ?? this.locationMode,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietStartHour: quietStartHour ?? this.quietStartHour,
      quietEndHour: quietEndHour ?? this.quietEndHour,
      forecastHorizonDays: forecastHorizonDays ?? this.forecastHorizonDays,
      maxCadence: maxCadence ?? this.maxCadence,
      dayGateProbability: dayGateProbability ?? this.dayGateProbability,
      weightAdvection: weightAdvection ?? this.weightAdvection,
      weightTrend: weightTrend ?? this.weightTrend,
      weightForecast: weightForecast ?? this.weightForecast,
    );
  }

  Map<String, Object> toJson() => {
    'enabled': enabled,
    'leadTimeMinutes': leadTimeMinutes,
    'sensitivity': sensitivity.name,
    'locationMode': locationMode.name,
    'quietHoursEnabled': quietHoursEnabled,
    'quietStartHour': quietStartHour,
    'quietEndHour': quietEndHour,
    'forecastHorizonDays': forecastHorizonDays,
    'maxCadence': maxCadence.minutes,
    'dayGateProbability': dayGateProbability,
    'weightAdvection': weightAdvection,
    'weightTrend': weightTrend,
    'weightForecast': weightForecast,
  };

  factory RainAlertConfig.fromJson(Map<String, Object?> json) {
    return RainAlertConfig(
      enabled: json['enabled'] as bool? ?? false,
      leadTimeMinutes: json['leadTimeMinutes'] as int? ?? 15,
      sensitivity: RainAlertSensitivity.values.firstWhere(
        (s) => s.name == json['sensitivity'],
        orElse: () => RainAlertSensitivity.conservative,
      ),
      locationMode: RainAlertLocationMode.values.firstWhere(
        (m) => m.name == json['locationMode'],
        orElse: () => RainAlertLocationMode.alwaysGps,
      ),
      quietHoursEnabled: json['quietHoursEnabled'] as bool? ?? false,
      quietStartHour: json['quietStartHour'] as int? ?? 23,
      quietEndHour: json['quietEndHour'] as int? ?? 8,
      forecastHorizonDays: json['forecastHorizonDays'] as int? ?? 1,
      maxCadence: RainAlertMaxCadence.values.firstWhere(
        (c) => c.minutes == json['maxCadence'],
        orElse: () => RainAlertMaxCadence.minutes10,
      ),
      dayGateProbability:
          (json['dayGateProbability'] as num?)?.toDouble() ?? 0.05,
      weightAdvection: (json['weightAdvection'] as num?)?.toDouble() ?? 0.5,
      weightTrend: (json['weightTrend'] as num?)?.toDouble() ?? 0.3,
      weightForecast: (json['weightForecast'] as num?)?.toDouble() ?? 0.2,
    );
  }
}

/// Key-value store for [RainAlertConfig] backed by [SharedPreferences].
class RainAlertConfigStore {
  static const String _key = 'rainAlert.config';

  Future<RainAlertConfig> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return const RainAlertConfig();
    try {
      return RainAlertConfig.fromJson(
        jsonDecode(raw) as Map<String, Object?>,
      );
    } catch (_) {
      return const RainAlertConfig();
    }
  }

  Future<void> save(RainAlertConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(config.toJson()));
  }
}
