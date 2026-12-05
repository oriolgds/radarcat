/// Orchestrates one rain-alert cycle (RAIN_ALERT_PLAN.md §3, §4, §7):
/// day-gate → adaptive surveillance → nowcast → local notification. Used
/// both from the WorkManager background isolate and from the experimental
/// page ("run now" / status refresh).
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../../../data/datasources/database/app_database.dart';
import '../../../data/datasources/meteocat_municipalities_static_data.dart';
import '../../../data/datasources/rain_alert/radar_point_sampler.dart';
import '../../../data/datasources/rain_alert/rain_gate_datasource.dart';
import '../../../domain/usecases/rain_alert_types.dart';
import '../../../domain/usecases/rain_nowcast_engine.dart';
import 'rain_alert_config.dart';
import 'rain_alert_notification_service.dart';
import 'rain_alert_status.dart';
import 'rain_live_update_state.dart';

/// Task names registered with WorkManager.
const String kRainAlertDailyGateTask = 'rainAlert.dailyGate';
const String kRainAlertRadarCheckTask = 'rainAlert.radarCheck';

class RainAlertService {
  RainAlertService._();

  static final RainAlertService instance = RainAlertService._();

  final RainAlertConfigStore _configStore = RainAlertConfigStore();
  final RainAlertStatusStore _statusStore = RainAlertStatusStore();
  final RainGateDataSource _gate = RainGateDataSource();
  final RadarPointSampler _sampler = RadarPointSampler();
  final RainAlertNotificationService _notifier = RainAlertNotificationService();
  // Single entry point for the Live Update: dedupes, prefers the in-app
  // overlay when the app is foregrounded, falls back to the system
  // notification otherwise (LIVE_UPDATE_PLAN.md §1).
  final RainLiveUpdateDispatcher _live = RainLiveUpdateDispatcher.instance;

  // Episode persistence (plan §3.4: one alert per rain episode).
  static const String _episodeArrivalKey = 'rainAlert.episodeArrival';
  static const String _gateSnapshotKey = 'rainAlert.gateSnapshot';

  // ---------------------------------------------------------------------------
  // Daily gate (plan §3.1, §7)
  // ---------------------------------------------------------------------------

  /// Runs the day-level gate. Cheap (1 request). Decides whether radar
  /// surveillance runs at all today.
  Future<void> runDailyGate({LatLng? overridePoint}) async {
    final config = await _configStore.load();
    if (!config.enabled) {
      await _cancelRadarChecks();
      await _live.close();
      return;
    }

    final point = await _resolvePoint(config, overridePoint: overridePoint);
    if (point == null) {
      await _saveStatus(
        RainAlertStatus(
          lastCheckAt: DateTime.now(),
          decisionKind: RainAlertDecisionKind.degraded,
          decisionDetail: 'sense ubicació disponible',
        ),
      );
      return;
    }

    final result = await _gate.evaluateGate(
      point,
      horizonDays: config.forecastHorizonDays,
    );

    await _saveGateSnapshot(result);

    if (result.canSleepFor(config.dayGateProbability * 100)) {
      await _cancelRadarChecks();
      await _live.close();
      await _saveStatus(
        RainAlertStatus(
          lastCheckAt: DateTime.now(),
          nextCheckAt: _nextDailyGateTime(),
          lastFramesChecked: 0,
          decisionKind: RainAlertDecisionKind.sleeping,
          decisionDetail:
              'dormint — màx ${result.dayMaxProbPercent} % avui a ${result.municipalityName}',
          lastLocationName: result.municipalityName,
        ),
      );
      return;
    }

    await _scheduleNextRadarCheck(config, result);
    await _live.present(
      RainLiveUpdateState(
        phase: RainLivePhase.watching,
        locationName: result.municipalityName,
      ),
    );
    await _saveStatus(
      RainAlertStatus(
        lastCheckAt: DateTime.now(),
        nextCheckAt: DateTime.now().add(
          Duration(minutes: RadarCheckCadence.hourly.minutes),
        ),
        lastFramesChecked: 0,
        decisionKind: RainAlertDecisionKind.watching,
        decisionDetail: _watchingDetail(result),
        lastLocationName: result.municipalityName,
      ),
    );
  }

  String _windowsLabel(RainGateResult result) => result.riskWindows.isEmpty
      ? '(cap)'
      : result.riskWindows.map((w) => w.label).join(', ');

  String _watchingDetail(RainGateResult result) =>
      'vigilant finestra ${_windowsLabel(result)} (${result.municipalityName})';

  // ---------------------------------------------------------------------------
  // Radar check (plan §3.2–§3.4, §7)
  // ---------------------------------------------------------------------------

  /// One surveillance cycle: sample radar + adveccio at the monitored
  /// point(s), run the engine, fire/suppress alerts, chain the next check.
  Future<void> runRadarCheck() async {
    final config = await _configStore.load();
    if (!config.enabled) {
      await _cancelRadarChecks();
      return;
    }

    // The gate result expires after 6 h: refresh it before trusting the
    // risk windows (plan §3.1 "plus on app open").
    var gate = await _loadGateSnapshot();
    final stale =
        gate == null ||
        DateTime.now().difference(gate.fetchedAt) > const Duration(hours: 6);
    if (stale) {
      await runDailyGate();
      final refreshed = await _loadGateSnapshot();
      if (refreshed == null ||
          refreshed.result.canSleepFor(config.dayGateProbability * 100)) {
        return; // runDailyGate already wrote status and cancelled checks.
      }
      gate = refreshed;
    }

    final now = DateTime.now().toUtc();
    final points = await _monitoredPoints(config);
    if (points.isEmpty) {
      await _saveStatus(
        RainAlertStatus(
          lastCheckAt: DateTime.now(),
          decisionKind: RainAlertDecisionKind.degraded,
          decisionDetail: 'sense ubicació disponible',
        ),
      );
      return;
    }

    NowcastDecision? best;
    var bestFrames = 0;
    var bestName = '';
    for (final monitored in points) {
      final municipality = MeteocatMunicipalitiesStaticData.findNearest(
        monitored.point.latitude,
        monitored.point.longitude,
      );
      final name = monitored.name ?? municipality.name;

      // Sample observations + MeteoCat's own nowcast.
      final observed = await _sampler.fetchObservedPatches(monitored.point);
      final base = observed.isEmpty ? null : observed.last.timestampUtc;
      final predicted = base == null
          ? const <RadarPatch>[]
          : await _sampler.fetchAdveccioPatches(monitored.point, baseUtc: base);

      // Daily forecast probability for the point's municipality (0..1). Only
      // trusted when the gate snapshot evaluated this same municipality.
      double forecastProb = 0.0;
      final gateResult = gate.result;
      if (gateResult.municipalityCode == municipality.code) {
        forecastProb = (gateResult.dayMaxProbPercent / 100).clamp(0.0, 1.0);
      }

      final decision =
          RainNowcastEngine(
            weightAdvection: config.weightAdvection,
            weightTrend: config.weightTrend,
            weightForecast: config.weightForecast,
          ).evaluate(
            NowcastInput(
              observed: observed,
              predicted: predicted,
              forecastProbability: forecastProb,
              window: Duration(minutes: config.leadTimeMinutes + 60),
            ),
            nowUtc: now,
            leadTime: Duration(minutes: config.leadTimeMinutes),
            certaintyThreshold: config.certaintyThreshold,
            consensusMinAdvection: config.consensusMinAdvection,
          );

      if (best == null || decision.fusedProbability > best.fusedProbability) {
        best = decision;
        bestName = name;
        bestFrames = observed.length;
      }
      await _handleDecision(config, decision, name);
    }

    // Chain the next check at the adaptive cadence (plan §3.2).
    final cadence = cadenceFor(DateTime.now(), gate.result.riskWindows);
    if (cadence == RadarCheckCadence.none && !(best?.rainOngoing ?? false)) {
      await _cancelRadarChecks();
    } else {
      await _scheduleNextRadarCheck(config, gate.result);
    }

    await _saveStatus(
      RainAlertStatus(
        lastCheckAt: DateTime.now(),
        nextCheckAt: cadence == RadarCheckCadence.none
            ? _nextDailyGateTime()
            : DateTime.now().add(
                Duration(minutes: _effectiveCadence(config, cadence)),
              ),
        lastFusedProbability: best?.fusedProbability,
        lastAdvectionProbability: best?.advectionProbability,
        lastFramesChecked: bestFrames,
        decisionKind: (best?.shouldAlert ?? false)
            ? RainAlertDecisionKind.alertScheduled
            : (best?.rainOngoing ?? false)
            ? RainAlertDecisionKind.alertFired
            : cadence == RadarCheckCadence.none
            ? RainAlertDecisionKind.sleeping
            : RainAlertDecisionKind.watching,
        decisionDetail: best?.detail,
        lastLocationName: bestName,
        nextAlertAt: (best?.shouldAlert ?? false)
            ? best?.arrivalTimeUtc?.subtract(
                Duration(minutes: config.leadTimeMinutes),
              )
            : null,
      ),
    );
  }

  Future<List<({LatLng point, String? name})>> _monitoredPoints(
    RainAlertConfig config,
  ) async {
    if (config.locationMode == RainAlertLocationMode.favoritesOnly) {
      return _favoritePoints();
    }
    final pos = await _currentPosition();
    if (pos == null) return const [];
    return [(point: pos, name: null)];
  }

  Future<void> _handleDecision(
    RainAlertConfig config,
    NowcastDecision decision,
    String locationName,
  ) async {
    final prefs = await SharedPreferences.getInstance();

    if (decision.rainOngoing) {
      // Episode active: close any pending alert, mark the episode. Also
      // cancel any still-pending scheduled "Comença a ploure ara" re-post
      // so it cannot overwrite the ongoing notification later.
      await _notifier.cancelAlert();
      await _notifier.cancelLiveUpdate();
      final existing = prefs.getString(_episodeArrivalKey);
      if (existing == null) {
        await prefs.setString(
          _episodeArrivalKey,
          DateTime.now().toUtc().toIso8601String(),
        );
      }
      await _live.present(
        RainLiveUpdateState(
          phase: RainLivePhase.ongoing,
          locationName: locationName,
          intensityLabel: _intensityLabel(decision.intensityNow),
        ),
      );
      return;
    }

    // Episode end: 2 h of confirmed dry radar closes it (plan §3.4).
    final existing = prefs.getString(_episodeArrivalKey);
    if (existing != null && !decision.shouldAlert) {
      final start = DateTime.tryParse(existing);
      if (start != null &&
          DateTime.now().toUtc().difference(start) >=
              const Duration(hours: 2)) {
        await prefs.remove(_episodeArrivalKey);
        await _live.close();
      }
    }

    if (!decision.shouldAlert || decision.arrivalTimeUtc == null) return;

    final arrival = decision.arrivalTimeUtc!;
    final sameEpisode =
        existing != null &&
        DateTime.tryParse(existing) != null &&
        DateTime.tryParse(existing)!.difference(arrival).inMinutes.abs() < 45;
    if (sameEpisode) return; // suppression (plan §3.4)

    final alertAt = arrival.subtract(Duration(minutes: config.leadTimeMinutes));
    final quiet = isQuietHour(
      alertAt.toLocal(),
      enabled: config.quietHoursEnabled,
      startHour: config.quietStartHour,
      endHour: config.quietEndHour,
    );

    final effectiveAt = quiet ? _quietEndToday(config) : alertAt;
    final intensity = _intensityLabel(
      decision.intensityNow > 0
          ? decision.intensityNow
          : decision.trendProbability * 2.0,
    );

    final scheduled = await _notifier.scheduleAlert(
      at: effectiveAt,
      locationName: locationName,
      intensityLabel: intensity,
    );

    if (scheduled) {
      await prefs.setString(_episodeArrivalKey, arrival.toIso8601String());
      await _live.present(
        RainLiveUpdateState(
          phase: RainLivePhase.imminent,
          locationName: locationName,
          arrivalAtUtc: arrival,
          intensityLabel: intensity,
        ),
      );
      // The final "Comença a ploure ara" expansion must happen at the
      // arrival time even when no radar check is running then.
      unawaited(
        _notifier.scheduleLiveUpdateStartingNow(
          at: arrival,
          locationName: locationName,
        ),
      );
    }
  }

  DateTime _quietEndToday(RainAlertConfig config) {
    final now = DateTime.now();
    final end = DateTime(now.year, now.month, now.day, config.quietEndHour);
    return end.isBefore(now) ? end.add(const Duration(days: 1)) : end;
  }

  String _intensityLabel(double mmh) {
    if (mmh >= 6) return 'forta';
    if (mmh >= 1.5) return 'moderada';
    return 'feble';
  }

  // ---------------------------------------------------------------------------
  // Scheduling plumbing
  // ---------------------------------------------------------------------------

  int _effectiveCadence(RainAlertConfig config, RadarCheckCadence cadence) {
    // Never more frequent than the user's cap (plan §5.1).
    return cadence.minutes < config.maxCadence.minutes
        ? config.maxCadence.minutes
        : cadence.minutes;
  }

  Future<void> _scheduleNextRadarCheck(
    RainAlertConfig config,
    RainGateResult gate,
  ) async {
    final cadence = cadenceFor(DateTime.now(), gate.riskWindows);
    final minutes = cadence == RadarCheckCadence.none
        ? RadarCheckCadence.hourly.minutes
        : _effectiveCadence(config, cadence);
    try {
      await Workmanager().registerOneOffTask(
        kRainAlertRadarCheckTask,
        kRainAlertRadarCheckTask,
        initialDelay: Duration(minutes: minutes),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingWorkPolicy.replace,
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(minutes: 5),
      );
    } catch (e) {
      debugPrint('RainAlert: scheduling radar check failed: $e');
    }
  }

  Future<void> _cancelRadarChecks() async {
    try {
      await Workmanager().cancelByUniqueName(kRainAlertRadarCheckTask);
    } catch (_) {}
  }

  /// Registers the periodic daily gate (06:30 local, plan §7). Called from
  /// app startup when the experiment is enabled; `keep` preserves an existing
  /// schedule.
  Future<void> ensureDailyGateScheduled() async {
    try {
      await Workmanager().registerPeriodicTask(
        kRainAlertDailyGateTask,
        kRainAlertDailyGateTask,
        frequency: const Duration(hours: 24),
        initialDelay: _nextDailyGateTime().difference(DateTime.now()),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(minutes: 15),
      );
    } catch (e) {
      debugPrint('RainAlert: scheduling daily gate failed: $e');
    }
  }

  DateTime _nextDailyGateTime() {
    final now = DateTime.now();
    var gate = DateTime(now.year, now.month, now.day, 6, 30);
    if (!gate.isAfter(now)) {
      gate = gate.add(const Duration(days: 1));
    }
    return gate;
  }

  /// Cancels everything (user turned the experiment off).
  Future<void> cancelAll() async {
    _cancelDemoTimers();
    await _cancelRadarChecks();
    try {
      await Workmanager().cancelByUniqueName(kRainAlertDailyGateTask);
    } catch (_) {}
    await _notifier.cancelAlert();
    await _live.close();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_episodeArrivalKey);
    await _statusStore.clear();
  }

  // ---------------------------------------------------------------------------
  // Point resolution (plan §6)
  // ---------------------------------------------------------------------------

  Future<LatLng?> _resolvePoint(
    RainAlertConfig config, {
    LatLng? overridePoint,
  }) async {
    if (overridePoint != null) return overridePoint;
    if (config.locationMode == RainAlertLocationMode.favoritesOnly) {
      // The gate evaluates the first favorite (primary monitored location).
      final favorites = await _favoritePoints();
      return favorites.isEmpty ? null : favorites.first.point;
    }
    return _currentPosition();
  }

  /// All favorites (plan §5.1 "Només preferits" mode). Capped at 5 to bound
  /// the per-check request envelope.
  Future<List<({LatLng point, String name})>> _favoritePoints() async {
    try {
      final favorites = await AppDatabase().getAllFavorites();
      return favorites
          .take(5)
          .map(
            (f) =>
                (point: LatLng(f.latitude, f.longitude), name: f.displayName),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<LatLng?> _currentPosition() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.unableToDetermine) {
        return null;
      }
      if (permission == LocationPermission.deniedForever) return null;

      final last = await Geolocator.getLastKnownPosition();
      if (last != null &&
          DateTime.now().difference(last.timestamp) <
              const Duration(minutes: 15)) {
        return LatLng(last.latitude, last.longitude);
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 5),
        ),
      );
      return LatLng(pos.latitude, pos.longitude);
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Gate snapshot persistence (shared between gate and radar checks)
  // ---------------------------------------------------------------------------

  Future<void> _saveGateSnapshot(RainGateResult result) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _gateSnapshotKey,
      jsonEncode({
        'fetchedAt': DateTime.now().toIso8601String(),
        'municipalityCode': result.municipalityCode,
        'municipalityName': result.municipalityName,
        'dayMaxProbPercent': result.dayMaxProbPercent,
        'ok': result.ok,
        'windows': [
          for (final w in result.riskWindows) [w.startHour, w.endHour],
        ],
      }),
    );
  }

  Future<({RainGateResult result, DateTime fetchedAt})?>
  _loadGateSnapshot() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_gateSnapshotKey);
      if (raw == null) return null;
      final json = jsonDecode(raw) as Map<String, Object?>;
      final windows = (json['windows'] as List)
          .map(
            (w) => RainRiskWindow(
              startHour: (w as List)[0] as int,
              endHour: w[1] as int,
            ),
          )
          .toList();
      return (
        result: RainGateResult(
          municipalityCode: json['municipalityCode'] as String,
          municipalityName: json['municipalityName'] as String,
          dayMaxProbPercent: json['dayMaxProbPercent'] as int,
          riskWindows: windows,
          ok: json['ok'] as bool? ?? false,
        ),
        fetchedAt: DateTime.parse(json['fetchedAt'] as String),
      );
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Testing helpers (experimental page "Proves" card, LIVE_UPDATE_PLAN.md §4)
  // ---------------------------------------------------------------------------

  // Compressed demo episode (see [showTestLiveUpdate]): a full lifecycle —
  // watching → imminent with a live countdown → "Comença a ploure ara" →
  // withdrawn — so the Proves card shows how a real live update behaves, not
  // a static frame. The rain glyph animates through the whole episode by
  // cycling its three frames (drops fall → land → reform); the re-posts keep
  // `when` fixed, so the chip countdown is unaffected.
  Timer? _demoImminent;
  Timer? _demoAnim;
  Timer? _demoStartingNow;
  Timer? _demoClose;

  void _cancelDemoTimers() {
    _demoImminent?.cancel();
    _demoAnim?.cancel();
    _demoStartingNow?.cancel();
    _demoClose?.cancel();
    _demoImminent = _demoAnim = _demoStartingNow = _demoClose = null;
  }

  /// Runs the compressed demo episode through the production dispatcher —
  /// the same path the engine uses (LIVE_UPDATE_PLAN.md §4). It plays on the
  /// Android Live Update notification: watching → imminent (animated rain
  /// glyph + countdown) → "Comença a ploure ara" → withdrawn. [countdown]
  /// scales the imminent phase; [textPhase] sets how long each of the two
  /// text phases (watching and "ara") stays readable — in production those
  /// phases last minutes (lead times ≥ 15 min), not seconds.
  Future<bool> showTestLiveUpdate({
    Duration countdown = const Duration(seconds: 15),
    Duration textPhase = const Duration(seconds: 30),
  }) async {
    _cancelDemoTimers();
    final live = RainLiveUpdateDispatcher.instance;
    var state = const RainLiveUpdateState(
      phase: RainLivePhase.watching,
      locationName: 'Prova',
    );
    await live.present(state);
    // Glyph animation runs from the very first frame — the rain glyph cycles
    // its three drawable frames for the whole episode (visible in the shade
    // and the expanded notification). On the startingNow beat the service
    // swaps to the dense heavy glyph, so the anim stops there to keep that
    // silhouette on screen.
    var frame = 0;
    _demoAnim = Timer.periodic(const Duration(milliseconds: 600), (_) {
      frame = (frame + 1) % 3;
      unawaited(
        _notifier.showLiveUpdate(
          state: state,
          iconVariant: frame,
        ),
      );
    });
    _demoImminent = Timer(textPhase, () {
      state = RainLiveUpdateState(
        phase: RainLivePhase.imminent,
        locationName: 'Prova',
        arrivalAtUtc: DateTime.now().toUtc().add(countdown),
        intensityLabel: 'moderada',
        // The progress bar spans exactly this countdown, so it starts at 0
        // and fills as the chip's timer ticks down to the arrival.
        progressWindowSeconds: countdown.inSeconds,
      );
      live.present(state);
      // The "ara" beat lands at the arrival instant (as the production
      // exact-alarm re-post does) and then holds a full reading phase.
      _demoStartingNow = Timer(countdown, () {
        _demoAnim?.cancel();
        live.present(
          const RainLiveUpdateState(
            phase: RainLivePhase.startingNow,
            locationName: 'Prova',
            intensityLabel: 'moderada',
          ),
        );
      });
      _demoClose = Timer(
        countdown + textPhase,
        () {
          live.close();
        },
      );
    });
    return true;
  }

  /// Removes the test Live Update and stops the demo episode if it is
  /// mid-flight.
  Future<void> cancelTestLiveUpdate() {
    _cancelDemoTimers();
    return RainLiveUpdateDispatcher.instance.close();
  }

  // ---------------------------------------------------------------------------
  // Status persistence
  // ---------------------------------------------------------------------------

  Future<void> _saveStatus(RainAlertStatus status) async {
    try {
      await _statusStore.save(status);
    } catch (_) {}
  }

  Future<RainAlertStatus> currentStatus() => _statusStore.load();
}
