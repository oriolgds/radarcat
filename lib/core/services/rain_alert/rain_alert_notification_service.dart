/// Local notification surface for the rain alert (RAIN_ALERT_PLAN.md §4).
/// Everything is on-device: `flutter_local_notifications` for heads-up alerts
/// and exact alarms, plus an Android 17 promoted ongoing notification ("Live
/// Update") while the engine is actively watching a risk window. No push.
library;

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'rain_live_update_state.dart';

class RainAlertNotificationService {
  static const String alertChannelId = 'alerta-pluja';
  static const String alertChannelName = 'Alerta de pluja';
  static const String liveChannelId = 'alerta-pluja-live';
  static const String liveChannelName = 'Vigilància de pluja';

  static const int alertNotificationId = 41001;
  static const int liveNotificationId = 41002;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  /// Native side of the app's rain-alert channel (MainActivity.kt). Carries
  /// the Android 16/17 Live Update builder with the countdown tracker
  /// Chronometer that the plugin API cannot reach.
  static const MethodChannel _rainChannel = MethodChannel('radarcat/rain_alert');

  bool _initialized = false;

  /// Must be called before any notification is shown, including from the
  /// WorkManager background isolate.
  Future<void> ensureInitialized() async {
    if (_initialized) return;
    tzdata.initializeTimeZones();
    try {
      // IANA name straight from the platform; falls back to UTC.
      final info = await FlutterTimezone.getLocalTimezone();
      final name = info.identifier;
      tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {
      // Zone left at the tzdata default; scheduled times stay valid.
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/launcher_icon'),
      ),
    );
    _initialized = true;
  }

  /// Requests POST_NOTIFICATIONS (Android 13+). Returns whether it is (or
  /// became) granted. On Android < 13 this returns true.
  Future<bool> requestNotificationPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return true;
    try {
      final granted = await android.requestNotificationsPermission();
      return granted ?? true;
    } catch (_) {
      return false;
    }
  }

  /// Whether notifications are currently enabled for the app.
  Future<bool> areNotificationsEnabled() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return true;
    try {
      return await android.areNotificationsEnabled() ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Opens the system exact-alarm consent dialog (Android 14+). Returns the
  /// grant state, or null when the platform does not expose it.
  Future<bool?> requestExactAlarmsPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return null;
    try {
      return await android.requestExactAlarmsPermission();
    } catch (_) {
      return null;
    }
  }

  /// Shows the heads-up rain alert immediately (used when the lead time
  /// already collapsed below the configured antelació).
  Future<void> showAlertNow({
    required String locationName,
    required String intensityLabel,
    required String etaText,
  }) async {
    await ensureInitialized();
    await _plugin.show(
      id: alertNotificationId,
      title: 'Pluja a $locationName',
      body: 'Arriba $etaText. Intensitat $intensityLabel.',
      notificationDetails: NotificationDetails(android: _alertDetails()),
      payload: 'rain-alert',
    );
  }

  /// Schedules the exact alarm at [at] (plan §4.2). Falls back to inexact
  /// when the exact-alarm permission is missing; the drift is surfaced in
  /// the experimental page status card.
  Future<bool> scheduleAlert({
    required DateTime at,
    required String locationName,
    required String intensityLabel,
  }) async {
    await ensureInitialized();
    final scheduled = tz.TZDateTime.from(at, tz.local);
    if (scheduled.isBefore(tz.TZDateTime.now(tz.local))) return false;
    try {
      await _plugin.zonedSchedule(
        id: alertNotificationId,
        title: 'Pluja a $locationName',
        body:
            'Comença en ~${at.difference(DateTime.now()).inMinutes} min. Intensitat $intensityLabel.',
        scheduledDate: scheduled,
        notificationDetails: NotificationDetails(android: _alertDetails()),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: 'rain-alert',
      );
      return true;
    } catch (_) {
      try {
        await _plugin.zonedSchedule(
          id: alertNotificationId,
          title: 'Pluja a $locationName',
          body:
              'Comença en ~${at.difference(DateTime.now()).inMinutes} min. Intensitat $intensityLabel.',
          scheduledDate: scheduled,
          notificationDetails: NotificationDetails(android: _alertDetails()),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: 'rain-alert',
        );
        return true;
      } catch (e) {
        debugPrint('RainAlert: schedule failed: $e');
        return false;
      }
    }
  }

  /// Pending alert count is 1 when the exact alarm is still armed.
  Future<bool> isAlertScheduled() async {
    if (!_initialized) return false;
    try {
      final pending = await _plugin.pendingNotificationRequests();
      return pending.any((p) => p.id == alertNotificationId);
    } catch (_) {
      return false;
    }
  }

  /// Cancels a pending exact alarm (episode cancelled or already shown).
  Future<void> cancelAlert() async {
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: alertNotificationId);
    } catch (_) {}
  }

  /// Posts or updates the Android 17 promoted ongoing notification while a
  /// risk window is being watched (plan §4.1, LIVE_UPDATE_PLAN.md §2). Prefers
  /// the native builder, whose count-down chronometer is what the promoted
  /// status-bar chip renders as ticking text; falls back to the plugin's
  /// ProgressStyleInformation (same chronometer fields) when the native
  /// channel is not reachable, e.g. the WorkManager background isolate.
  /// Re-posted only on phase/text changes by the dispatcher; [iconVariant]
  /// cycles the rain-glyph animation frames (0–2, 3 = heavy rain). Returns
  /// whether the platform accepted the notification (false also when
  /// notifications are disabled for the app — Android drops those silently).
  Future<bool> showLiveUpdate({
    required RainLiveUpdateState state,
    int iconVariant = 0,
    bool animateIcon = false,
  }) async {
    await ensureInitialized();
    final native = await _showLiveUpdateNative(state, iconVariant, animateIcon);
    if (native != null) return native;
    return _showLiveUpdateViaPlugin(state);
  }

  /// Native path (RainLiveUpdateNotification.kt). Returns null when the
  /// channel is unavailable or the native side rejects the call, so the
  /// caller can fall back to the plugin.
  Future<bool?> _showLiveUpdateNative(
    RainLiveUpdateState state,
    int iconVariant,
    bool animateIcon,
  ) async {
    final nowUtc = DateTime.now().toUtc();
    final arrival = state.arrivalAtUtc;
    final watching = arrival == null;
    final imminent = state.phase == RainLivePhase.imminent;
    int? timeoutMs;
    if (arrival != null && !imminent) {
      // Ongoing/startingNow: disappear after arrival + grace (plan §2
      // choreography); Android withdraws the notification on its own.
      timeoutMs =
          arrival.add(const Duration(minutes: 15)).difference(nowUtc).inMilliseconds;
      if (timeoutMs < 60000) timeoutMs = 60000;
    } else if (imminent && arrival != null) {
      // If nothing re-posts the phase, the countdown must never sit at a
      // stuck "0s": Android withdraws the chip shortly after arrival.
      timeoutMs = arrival.difference(nowUtc).inMilliseconds + 30000;
      if (timeoutMs < 1000) timeoutMs = 1000;
    }
    final iconVariantForPhase = state.phase == RainLivePhase.startingNow
        ? 3
        : iconVariant.clamp(0, 2);
    // Force the pill icon rebind on every determinate post (imminent /
    // startingNow): those transitions are rare, so the one-frame teardown
    // is invisible, and it guarantees the heavy glyph lands in the pill.
    // Indeterminate phases (watching/ongoing) never tear down — a cancel +
    // re-post restarts their indeterminate progress sweep, which reads as
    // glitching in the expanded view (the native side enforces this too).
    final forceIconRebind =
        animateIcon ||
        state.phase == RainLivePhase.imminent ||
        state.phase == RainLivePhase.startingNow;
    final accent = state.phase == RainLivePhase.watching
        ? 0xFF32ADE6
        : 0xFF0A84FF;
    try {
      final sent = await _rainChannel.invokeMethod<bool>('showLiveUpdate', {
        'id': liveNotificationId,
        'channelId': liveChannelId,
        'channelName': liveChannelName,
        'channelDescription': 'Estat de vigilant de pluja de RadarCAT',
        'title': state.phase == RainLivePhase.watching
            ? 'Vigilància de pluja'
            : state.phase == RainLivePhase.startingNow
            ? 'Comença a ploure ara'
            : 'Pluja a ${state.locationName}',
        'body': rainLiveUpdateText(state, nowUtc: nowUtc),
        'accent': accent,
        'watching': watching,
        'phase': state.phase.name,
        'indeterminate': state.phase == RainLivePhase.watching ||
            state.phase == RainLivePhase.ongoing,
        'icon': iconVariantForPhase,
        // True on determinate re-posts: the promoted pill caches its small
        // icon and only rebinds it on expand/collapse, so the native side
        // cancels + re-posts to force a rebind of the glyph frame. The
        // native side suppresses the teardown on indeterminate bars.
        'animateIcon': forceIconRebind,
        'windowMinutes': 60,
        'arrivalMs': arrival?.millisecondsSinceEpoch,
        'timeoutMs': timeoutMs,
        'priorityHigh': imminent,
      });
      return sent ?? false;
    } on MissingPluginException {
      return null;
    } catch (e) {
      debugPrint('RainAlert: native live update failed, falling back: $e');
      return null;
    }
  }

  /// Plugin path: same template as the native builder, driven through the
  /// plugin API so it also works from the WorkManager background isolate.
  Future<bool> _showLiveUpdateViaPlugin(RainLiveUpdateState state) async {
    final nowUtc = DateTime.now().toUtc();
    final arrival = state.arrivalAtUtc;
    // Countdown track (plan §2): a 60-minute window ending at arrival.
    const windowMinutes = 60;
    final watching = arrival == null;
    final imminent = state.phase == RainLivePhase.imminent;
    final startingNow = state.phase == RainLivePhase.startingNow;
    final minutesToArrival = watching
        ? 0
        : arrival.difference(nowUtc).inMinutes.clamp(0, windowMinutes);
    final progress = startingNow
        ? windowMinutes
        : watching
        ? 0
        : (windowMinutes - minutesToArrival).clamp(0, windowMinutes);
    // Disappear after arrival + grace (plan §2 choreography); Android
    // withdraws the notification on its own. Imminent: withdraw shortly
    // after arrival so the countdown never sits at a stuck "0s".
    final timeoutMs = watching
        ? null
        : imminent
        ? arrival.difference(nowUtc).inMilliseconds + 30000
        : arrival
              .add(const Duration(minutes: 15))
              .difference(nowUtc)
              .inMilliseconds;
    // Cyan while watching, blue when imminent/ongoing (plan §4.1 semantics).
    final accent = state.phase == RainLivePhase.watching
        ? const Color(0xFF32ADE6)
        : const Color(0xFF0A84FF);
    final details = AndroidNotificationDetails(
      liveChannelId,
      liveChannelName,
      channelDescription: 'Estat de vigilant de pluja de RadarCAT',
      importance: Importance.low,
      // Per-notification priority: on the imminent transition this asks for a
      // single heads-up expansion on API < 26. On newer APIs the
      // low-importance channel keeps the countdown silent — the only heads-up
      // the user gets remains the real alert on `alerta-pluja`.
      priority: state.phase == RainLivePhase.imminent
          ? Priority.high
          : Priority.low,
      ongoing: true,
      onlyAlertOnce: true,
      silent: true,
      autoCancel: false,
      // Android 17: request promotion to the prominent Live Update slot.
      requestPromotedOngoing: true,
      // The promoted pill renders only the small icon plus the system timer
      // text. That timer defaults to elapsed-since-post — the meaningless
      // "0s" — whenever no chronometer is set, so every phase without a
      // countdown hides it outright. Only the imminent phase shows text: a
      // count-down to the arrival.
      showWhen: imminent,
      when: imminent && arrival != null
          ? arrival.millisecondsSinceEpoch
          : null,
      usesChronometer: imminent,
      chronometerCountDown: true,
      timeoutAfter: timeoutMs == null
          ? null
          : (timeoutMs < 60000 ? 60000 : timeoutMs),
      color: accent,
      styleInformation: ProgressStyleInformation(
        [ProgressStyleSegment(windowMinutes, color: accent)],
        progress: progress,
        progressIndeterminate: watching ||
            state.phase == RainLivePhase.ongoing,
        styledByProgress: true,
      ),
    );
    final title = state.phase == RainLivePhase.watching
        ? 'Vigilància de pluja'
        : state.phase == RainLivePhase.startingNow
        ? 'Comença a ploure ara'
        : 'Pluja a ${state.locationName}';
    try {
      await _plugin.show(
        id: liveNotificationId,
        title: title,
        body: rainLiveUpdateText(state, nowUtc: nowUtc),
        notificationDetails: NotificationDetails(android: details),
        payload: 'rain-live',
      );
      return true;
    } catch (e, stack) {
      debugPrint('RainAlert: live update failed: $e');
      try {
        FirebaseCrashlytics.instance.recordError(
          e,
          stack,
          reason: 'showLiveUpdate',
        );
      } catch (_) {}
      return false;
    }
  }

  Future<void> cancelLiveUpdate() async {
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: liveNotificationId);
    } catch (_) {}
  }

  /// Schedules the "Comença a ploure ara" Live Update re-post at [at] —
  /// the arrival time — so the final chip expansion happens even when no
  /// radar check runs at that moment (exact alarm when allowed, inexact as
  /// fallback). Same notification id: it replaces the imminent countdown.
  Future<void> scheduleLiveUpdateStartingNow({
    required DateTime at,
    required String locationName,
  }) async {
    await ensureInitialized();
    final scheduled = tz.TZDateTime.from(at, tz.local);
    if (scheduled.isBefore(tz.TZDateTime.now(tz.local))) return;
    const windowMinutes = 60;
    const accent = Color(0xFF0A84FF);
    final details = AndroidNotificationDetails(
      liveChannelId,
      liveChannelName,
      channelDescription: 'Estat de vigilant de pluja de RadarCAT',
      importance: Importance.low,
      priority: Priority.low,
      ongoing: true,
      onlyAlertOnce: true,
      silent: true,
      autoCancel: false,
      requestPromotedOngoing: true,
      // The pill must never show the default elapsed "0s" timer (no
      // chronometer is set on this scheduled re-post).
      showWhen: false,
      // Short grace after the moment; the next radar check re-posts the
      // ongoing state or the episode closes.
      timeoutAfter: 60000,
      color: accent,
      styleInformation: ProgressStyleInformation(
        [ProgressStyleSegment(windowMinutes, color: accent)],
        progress: windowMinutes,
        styledByProgress: true,
      ),
    );
    for (final mode in [
      AndroidScheduleMode.exactAllowWhileIdle,
      AndroidScheduleMode.inexactAllowWhileIdle,
    ]) {
      try {
        await _plugin.zonedSchedule(
          id: liveNotificationId,
          title: 'Comença a ploure ara',
          body: 'Pluja a $locationName',
          scheduledDate: scheduled,
          notificationDetails: NotificationDetails(android: details),
          androidScheduleMode: mode,
          payload: 'rain-live',
        );
        return;
      } catch (_) {
        // Try the next (looser) mode.
      }
    }
  }

  AndroidNotificationDetails _alertDetails() {
    return AndroidNotificationDetails(
      alertChannelId,
      alertChannelName,
      channelDescription: 'Avisos de pluja imminent a la teva ubicació',
      importance: Importance.max,
      priority: Priority.max,
      color: const Color(0xFF0A84FF),
      category: AndroidNotificationCategory.alarm,
    );
  }
}
