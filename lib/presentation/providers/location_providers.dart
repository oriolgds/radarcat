import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import 'layers_providers.dart';

class LocationHelper {
  /// Checks whether GPS service is enabled and permission is granted.
  /// Prompts the system dialog if permission is denied.
  static Future<bool> requestPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return false;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }

  static Future<bool> hasPermission() async {
    final permission = await Geolocator.checkPermission();
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }
}

final locationPermissionProvider = FutureProvider<bool>((ref) async {
  final serviceEnabled = await Geolocator.isLocationServiceEnabled();
  if (!serviceEnabled) return false;
  return LocationHelper.hasPermission();
});

final userPositionStreamProvider = StreamProvider<Position?>((ref) async* {
  final showLocation = ref.watch(
    layerSettingsProvider.select((s) => s.showLocation),
  );
  if (!showLocation) {
    yield null;
    return;
  }

  final hasPermission = await ref.watch(locationPermissionProvider.future);
  if (!hasPermission) {
    yield null;
    return;
  }

  // Get initial location quickly
  try {
    final lastKnown = await Geolocator.getLastKnownPosition();
    if (lastKnown != null) yield lastKnown;
  } catch (_) {}

  // Stream continuous updates
  yield* Geolocator.getPositionStream(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 5,
    ),
  );
});

final compassHeadingStreamProvider = StreamProvider<double?>((ref) async* {
  final showLocation = ref.watch(
    layerSettingsProvider.select((s) => s.showLocation),
  );
  if (!showLocation) {
    yield null;
    return;
  }

  // The compass sensor fires at device rate (often 60-100 Hz); the heading
  // needle only needs ~10 Hz. Throttle to the latest sample every 100 ms so
  // the user-location layer rebuilds at display-appropriate cadence instead
  // of at raw sensor rate (plan §4.2).
  final source = FlutterCompass.events?.map((event) => event.heading);
  if (source == null) return;

  var lastEmit = DateTime.fromMillisecondsSinceEpoch(0);
  await for (final heading in source) {
    final now = DateTime.now();
    if (now.difference(lastEmit) >= const Duration(milliseconds: 100)) {
      lastEmit = now;
      yield heading;
    }
  }
});
