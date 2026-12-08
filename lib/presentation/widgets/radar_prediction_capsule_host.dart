/// Shared Radar | Predicció capsule host (Liquid Crystal navigation chrome).
///
/// The capsule is a single widget instance living ABOVE the Navigator, so it
/// never participates in the radar ↔ forecast page transition: both pages
/// keep the standard Liquid slide underneath while the capsule — and its
/// container — stay perfectly still. Only the internal indicator pill
/// animates when the active surface changes.
///
/// The coordinator observes the Navigator and exposes what is on top; the
/// host hides the capsule (fade + pointer sink) whenever neither the radar
/// nor a forecast route is topmost (favorites, station detail, sheets…).
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/location_providers.dart';
import '../providers/precipitation_providers.dart';
import '../screens/municipal_forecast_screen.dart';
import 'cupertino_glass.dart';
import 'timeline_slider.dart';

/// Route name every municipal-forecast push must carry so the coordinator
/// can tell a forecast screen from any other route. The general (Catalunya)
/// forecast uses its own name below — the capsule never showed over it.
const String kForecastRouteName = '/forecast';

/// Route name for the general synoptic forecast push.
const String kGeneralForecastRouteName = '/forecast/general';

/// The app navigator, held here so the capsule — which lives above the
/// Navigator — can still drive the route stack.
final GlobalKey<NavigatorState> radarPredictionNavigatorKey =
    GlobalKey<NavigatorState>();

/// Tracks the Navigator's route stack and exposes the capsule's visibility
/// and active surface. Registered once via `MaterialApp.navigatorObservers`.
class RadarPredictionCapsuleCoordinator extends NavigatorObserver
    with ChangeNotifier {
  /// Mirrors the Navigator's history: last entry is the topmost route.
  final List<Route<dynamic>> _stack = <Route<dynamic>>[];

  bool get isForecastOnTop =>
      _stack.isNotEmpty && _stack.last.settings.name == kForecastRouteName;

  bool get capsuleVisible {
    if (_stack.isEmpty) return false;
    final name = _stack.last.settings.name;
    return name == kForecastRouteName || name == '/';
  }

  void _sync() => notifyListeners();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.add(route);
    _sync();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _sync();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _sync();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) {
      final index = _stack.indexOf(oldRoute);
      if (index >= 0) {
        if (newRoute != null) {
          _stack[index] = newRoute;
        } else {
          _stack.removeAt(index);
        }
      } else if (newRoute != null) {
        _stack.add(newRoute);
      }
    } else if (newRoute != null) {
      _stack.add(newRoute);
    }
    _sync();
  }
}

/// Single coordinator instance — register it on the MaterialApp and listen
/// to it from [RadarPredictionCapsuleHost].
final RadarPredictionCapsuleCoordinator radarPredictionCapsuleCoordinator =
    RadarPredictionCapsuleCoordinator();

/// Hosts the persistent Radar | Predicció capsule above the Navigator.
class RadarPredictionCapsuleHost extends ConsumerWidget {
  const RadarPredictionCapsuleHost({super.key});

  void _openForecast(WidgetRef ref) {
    final precip = ref.read(pointPrecipitationProvider);
    final userPos = ref.read(userPositionStreamProvider).value;
    final targetLat = precip.tappedPoint?.latitude ?? userPos?.latitude;
    final targetLon = precip.tappedPoint?.longitude ?? userPos?.longitude;
    final targetName = precip.tappedPoint != null ? precip.locationName : null;

    radarPredictionNavigatorKey.currentState?.push(
      LiquidPageRoute(
        settings: const RouteSettings(name: kForecastRouteName),
        builder: (_) => MunicipalForecastScreen(
          lat: targetLat,
          lon: targetLon,
          municipalityName: targetName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListenableBuilder(
      listenable: radarPredictionCapsuleCoordinator,
      builder: (context, _) {
        final coordinator = radarPredictionCapsuleCoordinator;
        final visible = coordinator.capsuleVisible;
        final forecastOnTop = coordinator.isForecastOnTop;

        return Positioned(
          left: 0,
          right: 0,
          bottom: 14 + MediaQuery.paddingOf(context).bottom,
          child: IgnorePointer(
            ignoring: !visible,
            child: AnimatedOpacity(
              opacity: visible ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 220),
              child: Center(
                child: RadarPredictionSwitcher(
                  isPredictionActive: forecastOnTop,
                  onTapRadar: forecastOnTop
                      ? () =>
                            radarPredictionNavigatorKey.currentState?.maybePop()
                      : null,
                  onTapPrediction: forecastOnTop
                      ? null
                      : () => _openForecast(ref),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
