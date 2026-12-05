/// Runtime status of the rain-alert engine (RAIN_ALERT_PLAN.md §5.1 card 2).
/// Persisted in SharedPreferences so the status card survives restarts and
/// reflects what the background isolate last decided.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// The engine's last decision, in a user-presentable Catalan phrase.
enum RainAlertDecisionKind {
  sleeping,
  watching,
  alertScheduled,
  alertFired,
  degraded,
  unknown,
}

class RainAlertStatus {
  static const RainAlertStatus initial = RainAlertStatus();

  final DateTime? lastCheckAt;
  final DateTime? nextCheckAt;
  final double? lastFusedProbability;
  final double? lastAdvectionProbability;

  /// Number of radar frames checked in the last evaluation (0 = gate only).
  final int lastFramesChecked;
  final RainAlertDecisionKind decisionKind;

  /// Human-readable decision detail, e.g.
  /// "dormint — 0 % avui" or "vigilant finestra 14–17 h".
  final String? decisionDetail;

  /// Location the last evaluation used ("Girona", "Punts preferits (3)").
  final String? lastLocationName;

  final DateTime? nextAlertAt;

  const RainAlertStatus({
    this.lastCheckAt,
    this.nextCheckAt,
    this.lastFusedProbability,
    this.lastAdvectionProbability,
    this.lastFramesChecked = 0,
    this.decisionKind = RainAlertDecisionKind.unknown,
    this.decisionDetail,
    this.lastLocationName,
    this.nextAlertAt,
  });

  RainAlertStatus copyWith({
    DateTime? lastCheckAt,
    DateTime? nextCheckAt,
    double? lastFusedProbability,
    double? lastAdvectionProbability,
    int? lastFramesChecked,
    RainAlertDecisionKind? decisionKind,
    String? decisionDetail,
    String? lastLocationName,
    DateTime? nextAlertAt,
  }) {
    return RainAlertStatus(
      lastCheckAt: lastCheckAt ?? this.lastCheckAt,
      nextCheckAt: nextCheckAt ?? this.nextCheckAt,
      lastFusedProbability: lastFusedProbability ?? this.lastFusedProbability,
      lastAdvectionProbability:
          lastAdvectionProbability ?? this.lastAdvectionProbability,
      lastFramesChecked: lastFramesChecked ?? this.lastFramesChecked,
      decisionKind: decisionKind ?? this.decisionKind,
      decisionDetail: decisionDetail ?? this.decisionDetail,
      lastLocationName: lastLocationName ?? this.lastLocationName,
      nextAlertAt: nextAlertAt ?? this.nextAlertAt,
    );
  }

  Map<String, Object?> toJson() => {
    'lastCheckAt': lastCheckAt?.toIso8601String(),
    'nextCheckAt': nextCheckAt?.toIso8601String(),
    'lastFusedProbability': lastFusedProbability,
    'lastAdvectionProbability': lastAdvectionProbability,
    'lastFramesChecked': lastFramesChecked,
    'decisionKind': decisionKind.name,
    'decisionDetail': decisionDetail,
    'lastLocationName': lastLocationName,
    'nextAlertAt': nextAlertAt?.toIso8601String(),
  };

  factory RainAlertStatus.fromJson(Map<String, Object?> json) {
    return RainAlertStatus(
      lastCheckAt: _parseDate(json['lastCheckAt']),
      nextCheckAt: _parseDate(json['nextCheckAt']),
      lastFusedProbability: (json['lastFusedProbability'] as num?)?.toDouble(),
      lastAdvectionProbability: (json['lastAdvectionProbability'] as num?)
          ?.toDouble(),
      lastFramesChecked: json['lastFramesChecked'] as int? ?? 0,
      decisionKind: RainAlertDecisionKind.values.firstWhere(
        (k) => k.name == json['decisionKind'],
        orElse: () => RainAlertDecisionKind.unknown,
      ),
      decisionDetail: json['decisionDetail'] as String?,
      lastLocationName: json['lastLocationName'] as String?,
      nextAlertAt: _parseDate(json['nextAlertAt']),
    );
  }

  static DateTime? _parseDate(Object? raw) =>
      raw is String ? DateTime.tryParse(raw) : null;
}

/// Reads and writes [RainAlertStatus] from SharedPreferences.
class RainAlertStatusStore {
  static const String _key = 'rainAlert.status';

  Future<RainAlertStatus> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return RainAlertStatus.initial;
    try {
      final json = jsonDecode(raw) as Map<String, Object?>;
      return RainAlertStatus.fromJson(json);
    } catch (_) {
      return RainAlertStatus.initial;
    }
  }

  Future<void> save(RainAlertStatus status) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(status.toJson()));
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
