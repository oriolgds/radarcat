import 'dart:async';

import 'package:flutter_riverpod/legacy.dart';

import '../../core/services/rain_alert/rain_alert_config.dart';
import '../../core/services/rain_alert/rain_alert_service.dart';
import '../../core/services/rain_alert/rain_alert_status.dart';

/// Loads the rain-alert config from SharedPreferences once at startup.
class RainAlertConfigNotifier extends StateNotifier<RainAlertConfig> {
  RainAlertConfigNotifier() : super(const RainAlertConfig()) {
    _load();
  }

  final RainAlertConfigStore _store = RainAlertConfigStore();

  Future<void> _load() async {
    state = await _store.load();
  }

  Future<void> update(RainAlertConfig Function(RainAlertConfig) mutate) async {
    final next = mutate(state);
    state = next;
    await _store.save(next);
    await _applyScheduleSideEffects(next);
  }

  Future<void> _applyScheduleSideEffects(RainAlertConfig config) async {
    final service = RainAlertService.instance;
    if (!config.enabled) {
      await service.cancelAll();
      return;
    }
    await service.ensureDailyGateScheduled();
    // Re-run the gate so cadence/scheduling reflects the new parameters.
    await service.runDailyGate();
  }
}

final rainAlertConfigProvider =
    StateNotifierProvider<RainAlertConfigNotifier, RainAlertConfig>((ref) {
      return RainAlertConfigNotifier();
    });

/// Snapshot of the engine's last decision for the status card.
class RainAlertStatusNotifier extends StateNotifier<RainAlertStatus> {
  RainAlertStatusNotifier() : super(RainAlertStatus.initial);

  Future<void> refresh() async {
    state = await RainAlertService.instance.currentStatus();
  }
}

final rainAlertStatusProvider =
    StateNotifierProvider<RainAlertStatusNotifier, RainAlertStatus>((ref) {
      return RainAlertStatusNotifier();
    });
