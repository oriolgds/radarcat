import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'layers_providers.dart';

final locationPermissionProvider = FutureProvider<bool>((ref) async {
  bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
  if (!serviceEnabled) {
    return false;
  }

  LocationPermission permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied) {
      return false;
    }
  }

  if (permission == LocationPermission.deniedForever) {
    return false;
  }

  return true;
});

final userPositionStreamProvider = StreamProvider<Position?>((ref) async* {
  final showLocation = ref.watch(layerSettingsProvider.select((s) => s.showLocation));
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
  final showLocation = ref.watch(layerSettingsProvider.select((s) => s.showLocation));
  if (!showLocation) {
    yield null;
    return;
  }

  yield* FlutterCompass.events?.map((event) => event.heading) ?? const Stream.empty();
});
