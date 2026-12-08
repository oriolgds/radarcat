/// WorkManager wiring for the rain alert (RAIN_ALERT_PLAN.md §6, M4).
/// The dispatcher runs in a short-lived background isolate: it loads the
/// env file, initializes what it needs, and delegates to [RainAlertService].
/// No foreground service is ever started (plan §1).
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:workmanager/workmanager.dart';

import 'rain_alert_config.dart';
import 'rain_alert_service.dart';

@pragma('vm:entry-point')
void rainAlertCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      if (!dotenv.isInitialized) {
        await dotenv.load(fileName: '.env');
      }
      switch (task) {
        case kRainAlertDailyGateTask:
          await RainAlertService.instance.runDailyGate();
          return true;
        case kRainAlertRadarCheckTask:
          await RainAlertService.instance.runRadarCheck();
          return true;
        default:
          debugPrint('RainAlert: unknown task $task');
          return true;
      }
    } catch (e, stack) {
      // A failed background cycle must never crash the worker; WorkManager
      // backoff applies and the next chained check recovers the cadence.
      debugPrint('RainAlert task $task failed: $e\n$stack');
      return false;
    }
  });
}

/// Initializes WorkManager and the periodic daily gate on app start.
/// Safe no-op on non-Android/iOS platforms.
Future<void> bootstrapRainAlert() async {
  if (kIsWeb) return;
  try {
    await Workmanager().initialize(rainAlertCallbackDispatcher);
    final config = await RainAlertConfigStore().load();
    if (!config.enabled) return;
    await RainAlertService.instance.ensureDailyGateScheduled();
    // Gate-on-app-open (plan §2.1): refresh the gate if it is stale.
    await RainAlertService.instance.runDailyGate();
  } catch (e) {
    debugPrint('RainAlert bootstrap failed: $e');
  }
}
