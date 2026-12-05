/// Local notification surface for the rain alert (RAIN_ALERT_PLAN.md §4).
/// Everything is on-device: `flutter_local_notifications` for heads-up alerts
/// and exact alarms, plus an Android 17 promoted ongoing notification ("Live
/// Update") while the engine is actively watching a risk window. No push.
library;

import 'dart:ui' show Color;

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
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
  /// risk window is being watched (plan §4.1, LIVE_UPDATE_PLAN.md §2). Uses
  /// the Live Update progress template: a rain-coloured countdown track
  /// ending at the arrival time, with the tracker advancing as the window
  /// closes. Re-posted only on phase/text changes by the dispatcher. Returns
  /// whether the platform accepted the notification (false also when
  /// notifications are disabled for the app — Android drops those silently).
  Future<bool> showLiveUpdate({required RainLiveUpdateState state}) async {
    await ensureInitialized();
    final nowUtc = DateTime.now().toUtc();
    final arrival = state.arrivalAtUtc;
    // Countdown track (plan §2): a 60-minute window ending at arrival.
    const windowMinutes = 60;
    final watching = arrival == null;
    final minutesToArrival = watching
        ? 0
        : arrival.difference(nowUtc).inMinutes.clamp(0, windowMinutes);
    final progress = watching
        ? 0
        : (windowMinutes - minutesToArrival).clamp(0, windowMinutes);
    // Disappear after arrival + grace (plan §2 choreography); Android
    // withdraws the notification on its own.
    final timeoutMs = watching
        ? null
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
      timeoutAfter: timeoutMs == null
          ? null
          : (timeoutMs < 60000 ? 60000 : timeoutMs),
      color: accent,
      styleInformation: ProgressStyleInformation(
        [ProgressStyleSegment(windowMinutes, color: accent)],
        progress: progress,
        progressIndeterminate: watching,
        styledByProgress: true,
      ),
    );
    final title = state.phase == RainLivePhase.watching
        ? 'Vigilància de pluja'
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
