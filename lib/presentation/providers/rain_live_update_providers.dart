/// Wires the in-app Liquid Crystal Live Update overlay into the shared
/// dispatcher (LIVE_UPDATE_PLAN.md §1.2, §3). The handler is registered once
/// at startup from `main.dart`; the dispatcher then prefers the overlay
/// whenever the app is foregrounded and falls back to the system Live Update
/// notification otherwise. The WorkManager background isolate never runs
/// this file, so it always lands on the native surface.
library;

import 'package:flutter/widgets.dart';

import '../../core/services/rain_alert/rain_live_update_state.dart';
import '../widgets/rain_live_overlay.dart';

bool _registered = false;

/// Registers the in-app handler on the core dispatcher. Idempotent.
void registerRainLiveInAppHandler() {
  if (_registered) return;
  _registered = true;
  RainLiveUpdateDispatcher.instance.registerInAppHandler((state) async {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return false;
    }
    if (state.phase == RainLivePhase.closed) {
      RainLiveOverlayController.instance.dismiss();
      return true;
    }
    return RainLiveOverlayController.instance.show(state);
  });
}
