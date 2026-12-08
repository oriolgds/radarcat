/// Feature flags for experimental RadarCAT surfaces.
///
/// The experimental page is always reachable (it is the opt-in surface), but
/// every experiment ships disabled and individual features read their flag
/// before doing any work.
library;

import 'package:shared_preferences/shared_preferences.dart';

/// Central registry of experimental feature flags.
class ExperimentalFeatures {
  ExperimentalFeatures._();

  static const String rainAlertFlagKey = 'exp.rainAlert';

  /// Reads whether the rain-alert experiment has ever been opted into.
  static Future<bool> isRainAlertEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(rainAlertFlagKey) ?? false;
  }

  static Future<void> setRainAlertEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(rainAlertFlagKey, value);
  }
}
