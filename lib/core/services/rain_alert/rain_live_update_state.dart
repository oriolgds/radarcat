/// Shared presentation state for the rain-alert Live Update
/// (LIVE_UPDATE_PLAN.md §1). The Android 17 promoted ongoing notification is
/// the single surface: the same state drives the in-app test demo, the
/// WorkManager background engine and the production notifications, so they
/// always agree. Everything stays on-device: no push.
library;

import 'rain_alert_notification_service.dart';

/// Lifecycle of a watched rain episode.
enum RainLivePhase {
  /// Risk window being watched: no arrival yet.
  watching,

  /// Arrival known, countdown running on the chip.
  imminent,

  /// Final stretch: the countdown is finishing — the Live Update re-posts
  /// with "Comença a ploure ara" and the heavy-rain icon, which is also
  /// what makes the system expand the chip one last time.
  startingNow,

  /// Rain confirmed at the point.
  ongoing,

  /// Episode closed: everything withdrawn.
  closed,
}

class RainLiveUpdateState {
  final RainLivePhase phase;

  /// Municipality / monitored point label.
  final String locationName;

  /// When rain is expected at the point (UTC). Null while only watching.
  final DateTime? arrivalAtUtc;

  /// feble / moderada / forta. Null while only watching.
  final String? intensityLabel;

  /// Total track length for the progress bar, in seconds. The bar reads
  /// (window - time until arrival) / window, so it starts at 0 when the
  /// phase is presented and fills as the countdown runs. Null falls back to
  /// the production 60-minute window; the demo passes its (seconds-scale)
  /// countdown so the bar visibly progresses.
  final int? progressWindowSeconds;

  const RainLiveUpdateState({
    required this.phase,
    required this.locationName,
    this.arrivalAtUtc,
    this.intensityLabel,
    this.progressWindowSeconds,
  });
}

/// Minutes until arrival, clamped so a stale frame never reads negative.
int rainLiveMinutesToArrival(RainLiveUpdateState state, {DateTime? nowUtc}) {
  final arrival = state.arrivalAtUtc;
  if (arrival == null) return 0;
  final minutes = arrival
      .difference(nowUtc ?? DateTime.now().toUtc())
      .inMinutes;
  return minutes < 0 ? 0 : minutes;
}

/// ETA fragment ("~30 min" / "~45 s" below two minutes, where minute
/// granularity would read as a frozen "en ~1 min" for a whole minute).
String rainLiveEtaLabel(RainLiveUpdateState state, {DateTime? nowUtc}) {
  final arrival = state.arrivalAtUtc;
  if (arrival == null) return '';
  final delta = arrival.difference(nowUtc ?? DateTime.now().toUtc());
  if (delta.inMinutes >= 2) return '~${delta.inMinutes} min';
  final seconds = delta.inSeconds;
  if (seconds <= 0) return '~0 min';
  return '~$seconds s';
}

/// One-line status text shared by every producer of the Live Update (plan
/// §1.1). The app icon + text "standard push" look came from ad-hoc strings;
/// this is the single source for the wording.
String rainLiveUpdateText(RainLiveUpdateState state, {DateTime? nowUtc}) {
  switch (state.phase) {
    case RainLivePhase.watching:
      return 'Vigilant pluja a ${state.locationName}';
    case RainLivePhase.imminent:
      final intensity = state.intensityLabel;
      return 'Pluja a ${state.locationName} en '
          '${rainLiveEtaLabel(state, nowUtc: nowUtc)}'
          '${intensity == null ? '' : ' · intensitat $intensity'}';
    case RainLivePhase.startingNow:
      return 'Comença a ploure ara';
    case RainLivePhase.ongoing:
      return 'Pluja en curs a ${state.locationName}';
    case RainLivePhase.closed:
      return '';
  }
}

/// Where the dispatcher hands a presented state. Production uses the system
/// Live Update notification; tests inject a fake to observe the flow without
/// the platform channel.
abstract class RainLivePoster {
  Future<void> show(RainLiveUpdateState state);
  Future<void> cancel();
}

class _SystemLivePoster implements RainLivePoster {
  final RainAlertNotificationService _notifier = RainAlertNotificationService();

  @override
  Future<void> show(RainLiveUpdateState state) async {
    try {
      await _notifier.showLiveUpdate(state: state);
    } catch (_) {}
  }

  @override
  Future<void> cancel() async {
    try {
      await _notifier.cancelLiveUpdate();
    } catch (_) {}
  }
}

/// Single entry point every producer calls (plan §1.2). Deduplicates by
/// phase + text so cadence re-checks never churn the notification, and
/// always lands on the Android Live Update surface — the WorkManager
/// background isolate, the foreground engine and the Proves-card demo all
/// render the same promoted ongoing notification.
class RainLiveUpdateDispatcher {
  RainLiveUpdateDispatcher({RainLivePoster? poster})
    : _poster = poster ?? _SystemLivePoster();

  static final RainLiveUpdateDispatcher instance = RainLiveUpdateDispatcher();

  final RainLivePoster _poster;
  RainLivePhase? _lastPhase;
  String? _lastBody;

  Future<void> present(RainLiveUpdateState state) async {
    if (state.phase == RainLivePhase.closed) {
      await close();
      return;
    }
    final body = rainLiveUpdateText(state);
    if (state.phase == _lastPhase && body == _lastBody) return;
    _lastPhase = state.phase;
    _lastBody = body;
    await _poster.show(state);
  }

  /// Episode closed / experiment disabled: withdraw the notification and
  /// reset the dedupe so a new episode re-posts.
  Future<void> close() async {
    _lastPhase = null;
    _lastBody = null;
    await _poster.cancel();
  }
}
