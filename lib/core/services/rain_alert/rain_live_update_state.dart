/// Shared presentation state for the rain-alert Live Update
/// (LIVE_UPDATE_PLAN.md §1). Both surfaces — the in-app Liquid Crystal
/// overlay and the Android promoted ongoing notification — render from this
/// single state so they always agree. Everything stays on-device: no push.
library;

import 'rain_alert_notification_service.dart';

/// Lifecycle of a watched rain episode.
enum RainLivePhase { watching, imminent, ongoing, closed }

class RainLiveUpdateState {
  final RainLivePhase phase;

  /// Municipality / monitored point label.
  final String locationName;

  /// When rain is expected at the point (UTC). Null while only watching.
  final DateTime? arrivalAtUtc;

  /// feble / moderada / forta. Null while only watching.
  final String? intensityLabel;

  const RainLiveUpdateState({
    required this.phase,
    required this.locationName,
    this.arrivalAtUtc,
    this.intensityLabel,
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

/// One-line status text shared by both surfaces (plan §1.1). The app icon +
/// text "standard push" look came from ad-hoc strings; this is the single
/// source for the wording.
String rainLiveUpdateText(RainLiveUpdateState state, {DateTime? nowUtc}) {
  switch (state.phase) {
    case RainLivePhase.watching:
      return 'Vigilant pluja a ${state.locationName}';
    case RainLivePhase.imminent:
      final intensity = state.intensityLabel;
      return 'Pluja a ${state.locationName} en '
          '~${rainLiveMinutesToArrival(state, nowUtc: nowUtc)} min'
          '${intensity == null ? '' : ' · intensitat $intensity'}';
    case RainLivePhase.ongoing:
      return 'Pluja en curs a ${state.locationName}';
    case RainLivePhase.closed:
      return '';
  }
}

/// Short countdown line for the in-app overlay detail row (plan §3.3).
String rainLiveCountdownText(RainLiveUpdateState state, {DateTime? nowUtc}) {
  switch (state.phase) {
    case RainLivePhase.watching:
      return 'Radar de MeteoCat vigilant';
    case RainLivePhase.imminent:
      final intensity = state.intensityLabel;
      return 'Arriba en ~${rainLiveMinutesToArrival(state, nowUtc: nowUtc)} min'
          '${intensity == null ? '' : ' · intensitat $intensity'}';
    case RainLivePhase.ongoing:
      return 'Intensitat ${state.intensityLabel ?? 'en curs'}';
    case RainLivePhase.closed:
      return '';
  }
}

/// Signature for the in-app handler the presentation layer registers at
/// startup (plan §1.2). Returns true when it took the state (app foreground),
/// false to fall back to the system Live Update notification.
typedef RainLiveInAppHandler = Future<bool> Function(RainLiveUpdateState state);

/// Single entry point every producer calls (plan §1.2). Deduplicates by
/// phase + text so cadence re-checks never churn the notification, hands the
/// state to the registered in-app handler (Liquid Crystal overlay) when the
/// app is foregrounded, and falls back to the system Live Update otherwise.
/// The WorkManager background isolate has no UI and registers no handler, so
/// it always lands on the native surface — correct by construction.
class RainLiveUpdateDispatcher {
  RainLiveUpdateDispatcher._();

  static final RainLiveUpdateDispatcher instance = RainLiveUpdateDispatcher._();

  final RainAlertNotificationService _notifier = RainAlertNotificationService();

  RainLiveInAppHandler? _inAppHandler;
  RainLivePhase? _lastPhase;
  String? _lastBody;

  void registerInAppHandler(RainLiveInAppHandler? handler) {
    _inAppHandler = handler;
  }

  Future<void> present(RainLiveUpdateState state) async {
    if (state.phase == RainLivePhase.closed) {
      await close();
      return;
    }
    final body = rainLiveUpdateText(state);
    if (state.phase == _lastPhase && body == _lastBody) return;
    _lastPhase = state.phase;
    _lastBody = body;

    final handler = _inAppHandler;
    if (handler != null) {
      try {
        if (await handler(state)) return;
      } catch (_) {
        // Overlay failure must never lose the live update: fall through to
        // the system notification.
      }
    }
    try {
      await _notifier.showLiveUpdate(state: state);
    } catch (_) {}
  }

  /// Episode closed / experiment disabled: withdraw the overlay and the
  /// notification, and reset the dedupe so a new episode re-posts.
  Future<void> close() async {
    _lastPhase = null;
    _lastBody = null;
    final handler = _inAppHandler;
    if (handler != null) {
      try {
        await handler(
          const RainLiveUpdateState(
            phase: RainLivePhase.closed,
            locationName: '',
          ),
        );
      } catch (_) {}
    }
    try {
      await _notifier.cancelLiveUpdate();
    } catch (_) {}
  }
}
