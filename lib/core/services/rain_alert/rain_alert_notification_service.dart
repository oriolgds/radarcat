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

class RainAlertNotificationService {
  static const String alertChannelId = 'alerta-pluja';
  static const String alertChannelName = 'Alerta de pluja';
  static const String liveChannelId = 'alerta-pluja-live';
  static const String liveChannelName = 'Vigilància de pluja';
  // Dedicated test channel: channel importance is locked at creation, and the
  // production channel above is silent/low so its notification is only
  // noticeable once the app is backgrounded. The test needs to be visible
  // (heads-up + status-bar icon) immediately while the app is open.
  static const String testLiveChannelId = 'alerta-pluja-live-test';
  static const String testLiveChannelName = 'Live Update de prova';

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
            AndroidFlutterLocalNotificationsPlugin>();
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
            AndroidFlutterLocalNotificationsPlugin>();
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
            AndroidFlutterLocalNotificationsPlugin>();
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
  /// risk window is being watched (plan §4.1). Updated only on cadence
  /// changes to avoid notification churn. Returns whether the platform
  /// accepted the notification (false also when notifications are disabled
  /// for the app — Android drops those silently).
  Future<bool> showLiveUpdate({
    required String text,
    required bool imminent,
  }) async {
    await ensureInitialized();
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
      // Android 17: request promotion to the prominent Live Update slot.
      requestPromotedOngoing: true,
      color: imminent ? const Color(0xFF0A84FF) : const Color(0xFF32ADE6),
    );
    try {
      await _plugin.show(
        id: liveNotificationId,
        title: 'Alerta de pluja',
        body: text,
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

  /// Posts the test Live Update on the high-importance test channel so it
  /// surfaces right away while the app is open, and lets Android withdraw it
  /// automatically after [timeout] (no manual cancel needed).
  Future<bool> showTestLiveUpdate({
    required String text,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    await ensureInitialized();
    final details = AndroidNotificationDetails(
      testLiveChannelId,
      testLiveChannelName,
      channelDescription: 'Live Update de prova de RadarCAT',
      importance: Importance.high,
      priority: Priority.max,
      ongoing: true,
      onlyAlertOnce: true,
      autoCancel: false,
      // Android 17: same promotion request as the production Live Update.
      requestPromotedOngoing: true,
      color: const Color(0xFF32ADE6),
      timeoutAfter: timeout.inMilliseconds,
    );
    try {
      await _plugin.show(
        id: liveNotificationId,
        title: 'Alerta de pluja',
        body: text,
        notificationDetails: NotificationDetails(android: details),
        payload: 'rain-live',
      );
      return true;
    } catch (e, stack) {
      debugPrint('RainAlert: test live update failed: $e');
      try {
        FirebaseCrashlytics.instance.recordError(
          e,
          stack,
          reason: 'showTestLiveUpdate',
        );
      } catch (_) {}
      return false;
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
