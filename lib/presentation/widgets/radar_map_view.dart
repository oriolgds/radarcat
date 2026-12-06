import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_glass_theme.dart';
import '../../core/utils/geo_math.dart';
import '../../data/datasources/cached_tile_provider.dart';
import '../../data/datasources/database/app_database.dart';
import '../../data/datasources/meteocat_tile_provider.dart';
import '../../data/models/geojson_layer_data.dart';
import '../../data/models/radar_frame.dart';
import '../../domain/entities/app_entities.dart';
import '../../domain/entities/xema_entities.dart';
import '../providers/favorites_providers.dart';
import '../providers/layers_providers.dart';
import '../providers/location_providers.dart';
import '../providers/precipitation_providers.dart';
import '../providers/radar_providers.dart';
import '../providers/satellite_providers.dart';
import '../providers/search_providers.dart';
import '../providers/xema_providers.dart';
import '../screens/station_detail_screen.dart';
import 'cupertino_glass.dart';
import 'glass_feedback.dart';

class RadarMapView extends ConsumerStatefulWidget {
  final MapController mapController;

  const RadarMapView({super.key, required this.mapController});

  @override
  ConsumerState<RadarMapView> createState() => _RadarMapViewState();
}

class _RadarMapViewState extends ConsumerState<RadarMapView> {
  double _currentZoom = AppConstants.defaultZoom;
  final List<_MapTapPingData> _activePings = [];
  int _nextPingId = 0;

  /// Spawns the one-shot tap-acknowledgment ping over the pressed point.
  /// Skipped entirely under reduced motion (instant states, plan §6.6).
  void _spawnTapPing(TapPosition tapPosition) {
    final reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduced) return;
    final position = tapPosition.relative ?? tapPosition.global;
    final id = _nextPingId++;
    setState(() => _activePings.add(_MapTapPingData(id, position)));
  }

  void _removeTapPing(int id) {
    if (!mounted) return;
    setState(() => _activePings.removeWhere((ping) => ping.id == id));
  }

  @override
  Widget build(BuildContext context) {
    final precipNotifier = ref.read(pointPrecipitationProvider.notifier);

    return Stack(
      fit: StackFit.expand,
      children: [
        // Base FlutterMap with basemap, satellite, polygons, markers (NO radar)
        FlutterMap(
          mapController: widget.mapController,
          options: MapOptions(
            initialCenter: AppConstants.catalunyaCenter,
            initialZoom: AppConstants.defaultZoom,
            minZoom: AppConstants.minZoom,
            maxZoom: AppConstants.maxZoom,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onPositionChanged: (camera, hasGesture) {
              final threshold = AppConstants.comarquesLabelMinZoom;
              final wasAbove = _currentZoom >= threshold;
              final isAbove = camera.zoom >= threshold;
              if (wasAbove != isAbove) {
                setState(() {
                  _currentZoom = camera.zoom;
                });
              }
              ref
                  .read(satellitePreloadProvider.notifier)
                  .updateViewport(camera.visibleBounds, camera.zoom);
            },
            onTap: (tapPosition, point) {
              if (!GeoMath.isInsideCatalunya(point)) {
                // Out-of-bounds tap: selectionClick kept per the haptic
                // master table (plan §5); charcoal SnackBar replaced by the
                // crystal GlassToast (V1).
                AppGlassTheme.hapticSelect();
                final isLandscape =
                    MediaQuery.of(context).orientation == Orientation.landscape;
                final isWide = MediaQuery.of(context).size.width >= 720;
                GlassToast.show(
                  context,
                  message:
                      'Només hi ha dades disponibles per a punts de '
                      'Catalunya.',
                  variant: GlassToastVariant.info,
                  duration: const Duration(seconds: 2),
                  bottomOffset: (isLandscape || isWide) ? 94.0 : 185.0,
                );
                return;
              }
              // Primary gesture acknowledgment: selection detent + expanding
              // crystal ring over the tapped point (plan §4.2).
              AppGlassTheme.hapticSelect();
              _spawnTapPing(tapPosition);
              precipNotifier.calculateForPoint(point);
            },
            onLongPress: (tapPosition, point) {
              // iOS-Maps-style long-press: drop a search pin reusing the
              // existing search-marker machinery (plan §4.2).
              if (!GeoMath.isInsideCatalunya(point)) return;
              AppGlassTheme.hapticImpact();
              ref
                  .read(searchProvider.notifier)
                  .selectSuggestion(
                    SearchLocation(
                      displayName: 'Punt marcat',
                      shortName: 'Punt marcat',
                      lat: point.latitude,
                      lon: point.longitude,
                    ),
                  );
              precipNotifier.calculateForPoint(point);
            },
          ),
          children: [
            // 1. Basemap Layer (memoized, only rebuilds on basemap type switch)
            const _BasemapLayerWidget(),

            // 2. EUMETSAT Satellite Layer (WMS)
            const _SatelliteLayerWidget(),

            // 3. High-Performance Radar Layer — WRAPPED in RepaintBoundary
            // (plan §4.2): isolates radar frame cross-fades from basemap/satellite/polygons
            RepaintBoundary(
              key: const ValueKey('radar_animation_layer'),
              child: const _RadarAnimationLayer(),
            ),

            // 4. ICGC Municipis Polygons (isolated, memoized, with hardware simplification)
            _MunicipisLayerWidget(currentZoom: _currentZoom),

            // 5. ICGC Comarques Polygons (isolated, memoized)
            _ComarquesLayerWidget(currentZoom: _currentZoom),

            // 6. Comarques Centroid Text Labels (only shown when zoomed in)
            _ComarquesLabelsWidget(currentZoom: _currentZoom),

            // 7. Meteocat XEMA Weather Stations Layer
            const _XemaStationsLayerWidget(),

            // 8. Favorite & Search Markers
            const _SearchAndFavoritesMarkersWidget(),

            // 9. User GPS Location & Compass Cone (isolated to prevent 60fps full-map rebuilds)
            const _UserLocationLayerWidget(),
          ],
        ),

        // Tap-acknowledgment pings, one RepaintBoundary each (plan §4.2).
        for (final ping in _activePings)
          Positioned(
            left: ping.position.dx - 40,
            top: ping.position.dy - 40,
            width: 80,
            height: 80,
            child: _MapTapPing(
              key: ValueKey('map_ping_${ping.id}'),
              onComplete: () => _removeTapPing(ping.id),
            ),
          ),
      ],
    );
  }
}

/// Active tap ping: id + screen position relative to the map canvas.
class _MapTapPingData {
  final int id;
  final Offset position;

  const _MapTapPingData(this.id, this.position);
}

/// One-shot tap acknowledgment ping: expanding crystal ring (scale 0.4→1.8,
/// 0x80007AFF→transparent, 600 ms easeOutCubic) with a 6 px white core dot.
/// Isolated in its own [RepaintBoundary] so the repaint never touches the map.
class _MapTapPing extends StatefulWidget {
  final VoidCallback onComplete;

  const _MapTapPing({super.key, required this.onComplete});

  @override
  State<_MapTapPing> createState() => _MapTapPingState();
}

class _MapTapPingState extends State<_MapTapPing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 600),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed) widget.onComplete();
        });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_controller.value);
        final ringColor = Color.lerp(
          const Color(0x80007AFF),
          const Color(0x00007AFF),
          t,
        )!;
        return Center(
          child: SizedBox(
            width: 80,
            height: 80,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Transform.scale(
                  scale: 0.4 + (1.8 - 0.4) * t,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: ringColor, width: 2.5),
                    ),
                  ),
                ),
                // White core dot marking the exact pressed point.
                Opacity(
                  opacity: 1.0 - t,
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Basemap with a 2-slot cross-fade on type switch (plan §4.2): the outgoing
/// tile layer stays mounted and dissolves out over 250 ms while the incoming
/// one dissolves in — no tile detonation on switch.
class _BasemapLayerWidget extends ConsumerStatefulWidget {
  const _BasemapLayerWidget();

  @override
  ConsumerState<_BasemapLayerWidget> createState() =>
      _BasemapLayerWidgetState();
}

class _BasemapLayerWidgetState extends ConsumerState<_BasemapLayerWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeController;
  BasemapType? _activeBasemap;
  BasemapType? _previousBasemap;

  @override
  void initState() {
    super.initState();
    _fadeController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 250),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _previousBasemap = null);
          }
        });
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  TileLayer _buildTileLayer(BasemapType basemap) {
    switch (basemap) {
      case BasemapType.carto:
        return TileLayer(
          urlTemplate: AppConstants.cartoLightUrl,
          subdomains: AppConstants.cartoSubdomains,
          tileProvider: CachedTileProvider(sourceKey: 'carto'),
          retinaMode: true,
          maxZoom: 20,
          userAgentPackageName: 'cat.radarcat.app',
        );
      case BasemapType.osm:
        return TileLayer(
          urlTemplate: AppConstants.osmUrl,
          subdomains: AppConstants.osmSubdomains,
          tileProvider: CachedTileProvider(sourceKey: 'osm'),
          maxZoom: 19,
          userAgentPackageName: 'cat.radarcat.app',
        );
      case BasemapType.google:
        return TileLayer(
          urlTemplate: AppConstants.googleMapsUrl,
          tileProvider: CachedTileProvider(sourceKey: 'google'),
          maxZoom: 20,
          userAgentPackageName: 'cat.radarcat.app',
        );
      case BasemapType.pnoa:
        return TileLayer(
          wmsOptions: WMSTileLayerOptions(
            baseUrl: 'https://www.ign.es/wms-inspire/pnoa-ma?',
            layers: const ['OI.OrthoimageCoverage'],
            format: 'image/jpeg',
            version: '1.3.0',
            transparent: false,
          ),
          maxZoom: 20,
          userAgentPackageName: 'cat.radarcat.app',
        );
      case BasemapType.hillshade:
        return TileLayer(
          urlTemplate: AppConstants.hillshadeUrl,
          tileProvider: CachedTileProvider(sourceKey: 'hillshade'),
          maxZoom: 16,
          userAgentPackageName: 'cat.radarcat.app',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final satelliteEnabled = ref.watch(
      layerSettingsProvider.select((s) => s.satelliteEnabled),
    );
    if (satelliteEnabled) return const SizedBox.shrink();

    final basemap = ref.watch(layerSettingsProvider.select((s) => s.basemap));

    if (_activeBasemap == null) {
      _activeBasemap = basemap;
    } else if (basemap != _activeBasemap) {
      _previousBasemap = _activeBasemap;
      _activeBasemap = basemap;
      final reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
      if (reduced) {
        _previousBasemap = null;
        _fadeController.value = 1.0;
      } else {
        _fadeController.forward(from: 0.0);
      }
    }

    final active = _buildTileLayer(_activeBasemap!);
    final previous = _previousBasemap;
    if (previous == null) {
      return RepaintBoundary(child: active);
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _fadeController,
        builder: (context, _) {
          final t = Curves.linear.transform(
            _fadeController.value.clamp(0.0, 1.0),
          );
          return Stack(
            children: [
              Opacity(opacity: 1.0 - t, child: _buildTileLayer(previous)),
              Opacity(opacity: t, child: active),
            ],
          );
        },
      ),
    );
  }
}

class _MunicipisLayerWidget extends ConsumerWidget {
  final double currentZoom;

  const _MunicipisLayerWidget({required this.currentZoom});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showMunicipis = ref.watch(
      layerSettingsProvider.select((s) => s.showMunicipis),
    );
    final opacity = ref.watch(
      layerSettingsProvider.select((s) => s.municipisOpacity),
    );

    if (!showMunicipis || opacity <= 0.01) return const SizedBox.shrink();

    return _BorderLinesLayer(
      data: ref.watch(municipisDataProvider),
      opacity: opacity,
      currentZoom: currentZoom,
      color: const Color(0xFF646464),
      strokeWidth: 0.8,
    );
  }
}

/// Simplification tiers: (min zoom threshold, Douglas-Peucker tolerance in
/// degrees). Coarser when zoomed out so distant municipalities don't
/// tessellate thousands of invisible vertices.
const List<(double, double)> _kSimplifyTiers = [
  (12, 0.0),
  (10, 0.0005),
  (8, 0.0015),
  (6, 0.003),
  (0, 0.006),
];

double _toleranceForZoom(double zoom) {
  for (final (minZoom, tolerance) in _kSimplifyTiers) {
    if (zoom >= minZoom) return tolerance;
  }
  return 0.006;
}

/// Runs Douglas-Peucker for every tolerance tier in a background isolate so
/// initial GeoJSON arrival and zoom-tier switches never spike the UI thread.
Future<Map<double, List<List<LatLng>>>> _simplifyAllTiersInIsolate(
  List<List<LatLng>> lines,
) {
  return Isolate.run(() {
    return <double, List<List<LatLng>>>{
      for (final (minZoom, tolerance) in _kSimplifyTiers)
        minZoom: tolerance <= 0
            ? lines
            : lines
                  .map((pts) => _simplifyRing(pts, tolerance))
                  .toList(growable: false),
    };
  });
}

/// Shared boundary-lines renderer for the municipis and comarques GeoJSON
/// layers (plan §4.2 polygon layers):
/// - Simplification is precomputed per zoom tier ONCE per dataset in a
///   background isolate; tier switches are pure map lookups (no main-thread
///   Douglas-Peucker spike on zoom crossings).
/// - Polylines carry fixed opaque colors; the user opacity slider is applied
///   once at the layer level via `Opacity`, so dragging it never rebuilds
///   polyline objects or geometry.
class _BorderLinesLayer extends StatefulWidget {
  final AsyncValue<GeoJsonLayerData> data;
  final double opacity;
  final double currentZoom;
  final Color color;
  final double strokeWidth;

  const _BorderLinesLayer({
    required this.data,
    required this.opacity,
    required this.currentZoom,
    required this.color,
    required this.strokeWidth,
  });

  @override
  State<_BorderLinesLayer> createState() => _BorderLinesLayerState();
}

class _BorderLinesLayerState extends State<_BorderLinesLayer> {
  GeoJsonLayerData? _lastData;
  List<List<LatLng>>? _lines;

  /// Simplified geometry per zoom tier, computed in a background isolate.
  Map<double, List<List<LatLng>>>? _simplifiedTiers;
  int _simplificationGeneration = 0;

  double? _lastTier;
  List<Polyline>? _cachedPolylines;

  void _scheduleSimplification() {
    final lines = _lines!;
    final generation = ++_simplificationGeneration;
    _simplifyAllTiersInIsolate(lines)
        .then(
          (tiers) {
            if (!mounted || generation != _simplificationGeneration) return;
            setState(() => _simplifiedTiers = tiers);
          },
        )
        .catchError((Object _) {
          // Isolate failure: fall back to unsimplified geometry rather than
          // dropping the layer entirely.
          if (!mounted || generation != _simplificationGeneration) return;
          setState(() {
            _simplifiedTiers = {
              for (final (minZoom, _) in _kSimplifyTiers) minZoom: lines,
            };
          });
        });
  }

  @override
  Widget build(BuildContext context) {
    return widget.data.when(
      data: (data) {
        if (_lastData != data) {
          _lastData = data;
          _simplifiedTiers = null;
          _lastTier = null;
          _cachedPolylines = null;
          _lines = data.borderLines.isNotEmpty
              ? data.borderLines
              : data.features
                    .expand((f) => f.rings.map((r) => r.points))
                    .toList(growable: false);
          _scheduleSimplification();
        }

        final tiers = _simplifiedTiers;
        if (tiers == null || _lines == null) {
          // Simplification running in the background isolate; the layer
          // fades in once geometry is ready.
          return const SizedBox.shrink();
        }

        final tolerance = _toleranceForZoom(widget.currentZoom);
        if (_cachedPolylines == null || _lastTier != tolerance) {
          _lastTier = tolerance;
          final points = tiers[tolerance] ?? _lines!;
          _cachedPolylines = List<Polyline>.generate(
            points.length,
            (i) => Polyline(
              points: points[i],
              color: widget.color,
              strokeWidth: widget.strokeWidth,
            ),
            growable: false,
          );
        }

        final reduced =
            MediaQuery.maybeOf(context)?.disableAnimations ?? false;
        final layerOpacity = widget.opacity.clamp(0.0, 1.0);
        // GeoJSON arrival fades in over 350 ms instead of popping at full
        // opacity (plan §4.2 polygon layers). The PolylineLayer is passed as
        // `child`, so neither the fade nor opacity slider drags rebuild it.
        return TweenAnimationBuilder<double>(
          tween: Tween(end: 1.0),
          duration: reduced
              ? Duration.zero
              : const Duration(milliseconds: 350),
          curve: Curves.easeOut,
          builder: (context, t, child) => Opacity(
            opacity: (t * layerOpacity).clamp(0.0, 1.0),
            child: child,
          ),
          child: PolylineLayer(
            polylines: _cachedPolylines!,
            simplificationTolerance: tolerance,
            cullingMargin: 10,
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (e, stack) => const SizedBox.shrink(),
    );
  }
}

/// Simplifies a ring of coordinates using Douglas-Peucker to reduce vertex
/// count and GPU tessellation cost. Tolerance is in degrees; higher = more
/// aggressive simplification. Runs inside a background isolate via
/// [_simplifyAllTiersInIsolate].
List<LatLng> _simplifyRing(List<LatLng> ring, double tolerance) {
  if (ring.length < 3) return ring;

  double distSq(LatLng p, LatLng a, LatLng b) {
    final dx = b.latitude - a.latitude;
    final dy = b.longitude - a.longitude;
    if (dx == 0 && dy == 0) {
      return math.sqrt(
        (p.latitude - a.latitude) * (p.latitude - a.latitude) +
            (p.longitude - a.longitude) * (p.longitude - a.longitude),
      );
    }
    final t =
        ((p.latitude - a.latitude) * dx + (p.longitude - a.longitude) * dy) /
        (dx * dx + dy * dy);
    final clamped = t.clamp(0.0, 1.0);
    final closest = LatLng(
      a.latitude + clamped * dx,
      a.longitude + clamped * dy,
    );
    return math.sqrt(
      (p.latitude - closest.latitude) * (p.latitude - closest.latitude) +
          (p.longitude - closest.longitude) * (p.longitude - closest.longitude),
    );
  }

  void douglasPeucker(
    List<LatLng> points,
    int start,
    int end,
    double tol,
    Set<int> keep,
  ) {
    if (end - start <= 1) return;
    double maxDist = 0;
    int index = start;
    for (int i = start + 1; i < end; i++) {
      final d = distSq(points[i], points[start], points[end - 1]);
      if (d > maxDist) {
        maxDist = d;
        index = i;
      }
    }
    if (maxDist > tol) {
      keep.add(index);
      douglasPeucker(points, start, index, tol, keep);
      douglasPeucker(points, index, end - 1, tol, keep);
    }
  }

  final keep = <int>{0, ring.length - 1};
  douglasPeucker(ring, 0, ring.length - 1, tolerance, keep);
  final sorted = keep.toList()..sort();
  return sorted.map((i) => ring[i]).toList(growable: false);
}

class _ComarquesLayerWidget extends ConsumerWidget {
  final double currentZoom;

  const _ComarquesLayerWidget({required this.currentZoom});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final opacity = ref.watch(
      layerSettingsProvider.select((s) => s.comarquesOpacity),
    );

    if (opacity <= 0.01) return const SizedBox.shrink();

    return _BorderLinesLayer(
      data: ref.watch(comarquesDataProvider),
      opacity: opacity,
      currentZoom: currentZoom,
      color: const Color(0xFF222222),
      strokeWidth: 1.5,
    );
  }
}

class _ComarquesLabelsWidget extends ConsumerWidget {
  final double currentZoom;
  const _ComarquesLabelsWidget({required this.currentZoom});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textOpacity = ref.watch(
      layerSettingsProvider.select((s) => s.textOpacity),
    );
    final textSize = ref.watch(layerSettingsProvider.select((s) => s.textSize));

    if (textOpacity <= 0.01 ||
        currentZoom < AppConstants.comarquesLabelMinZoom) {
      return const SizedBox.shrink();
    }

    final comarquesAsync = ref.watch(comarquesDataProvider);
    final reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return comarquesAsync.when(
      data: (data) =>
          // Labels settle in with a 220 ms fade + 0.94 scale when the zoom
          // threshold mounts them, instead of strobing in (plan §4.2).
          TweenAnimationBuilder<double>(
            tween: Tween(end: 1.0),
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: AppGlassTheme.spring,
            builder: (context, t, child) => Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: 0.94 + 0.06 * t,
                alignment: Alignment.center,
                child: child,
              ),
            ),
            child: MarkerLayer(
              markers: data.features.map((f) {
                return Marker(
                  point: f.centroid,
                  width: 140,
                  height: 30,
                  alignment: Alignment.center,
                  child: IgnorePointer(
                    child: Center(
                      child: Text(
                        f.name,
                        style: TextStyle(
                          fontSize: textSize,
                          fontWeight: FontWeight.w700,
                          color: Color.fromRGBO(20, 20, 20, textOpacity),
                          shadows: [
                            Shadow(
                              color: Color.fromRGBO(
                                255,
                                255,
                                255,
                                textOpacity * 0.9,
                              ),
                              blurRadius: 3,
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
      loading: () => const SizedBox.shrink(),
      error: (e, stack) => const SizedBox.shrink(),
    );
  }
}

class _XemaStationsLayerWidget extends ConsumerWidget {
  const _XemaStationsLayerWidget();

  Color _getTemperatureColor(double temp) {
    if (temp <= 0) return const Color(0xFF6C5CE7); // Below 0°C: Violet/Purple
    if (temp < 10) return const Color(0xFF0984E3); // Cold: Crisp Blue
    if (temp < 18) {
      return const Color(0xFF00B894); // Mild/Pleasant: Emerald Green
    }
    if (temp < 25) return const Color(0xFFFFA502); // Warm: Amber/Gold
    return const Color(0xFFFF4757); // Hot: Coral Red
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showStations = ref.watch(
      layerSettingsProvider.select((s) => s.showXemaStations),
    );
    if (!showStations) return const SizedBox.shrink();

    final stationsAsync = ref.watch(xemaStationsProvider);
    final precipNotifier = ref.read(pointPrecipitationProvider.notifier);

    return stationsAsync.when(
      data: (stations) {
        return MarkerLayer(
          markers: [
            for (final (index, st) in stations.indexed)
              _buildXemaStationMarker(context, index, st, precipNotifier),
          ],
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (e, stack) => const SizedBox.shrink(),
    );
  }

  /// Crystal temperature badge: bouncy press (0.88 / 90 ms), selectionClick
  /// haptic on tap, mediumImpact + morph route to the station detail on
  /// long-press, and a staggered entrance (12 ms steps, capped at 300 ms).
  Marker _buildXemaStationMarker(
    BuildContext context,
    int index,
    XemaStation st,
    PointPrecipitationNotifier precipNotifier,
  ) {
    final temp = st.currentTemperature;
    final hasTemp = temp != null;
    final tempStr = hasTemp ? '${temp.toStringAsFixed(1)}°' : '--';
    final badgeColor = hasTemp
        ? _getTemperatureColor(temp)
        : const Color(0xFF007AFF);

    return Marker(
      point: st.coordinates,
      width: 44,
      height: 24,
      child: _StaggeredEntrance(
        index: index,
        child: Builder(
          builder: (badgeContext) => BouncyPressable(
            scaleDown: 0.88,
            duration: const Duration(milliseconds: 90),
            // selectionClick per the haptic master table (plan §5), fired
            // below — not BouncyPressable's default lightImpact.
            enableHaptic: false,
            behavior: HitTestBehavior.opaque,
            onTap: () {
              AppGlassTheme.hapticSelect();
              precipNotifier.loadForStation(st);
            },
            onLongPress: () {
              AppGlassTheme.hapticImpact();
              _openStationDetail(badgeContext, st);
            },
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: badgeColor.withValues(alpha: 0.40),
                    blurRadius: 6,
                    offset: const Offset(0, 1.5),
                  ),
                  const BoxShadow(
                    color: Colors.black38,
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              badgeColor.withValues(alpha: 0.95),
                              badgeColor.withValues(alpha: 0.78),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: Text(
                        tempStr,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    // Directional specular rim (AGENTS.md §2.2) replacing the
                    // old solid white border.
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: SpecularBorderPainter(
                            borderRadius: 12,
                            borderWidth: 1.0,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Colors.white.withValues(alpha: 0.85),
                                Colors.white.withValues(alpha: 0.25),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Pushes the station detail with a liquid morph originating from the
  /// pressed badge's on-screen rect (plan §4.2 XEMA badges).
  void _openStationDetail(BuildContext badgeContext, XemaStation st) {
    Rect? sourceRect;
    final box = badgeContext.findRenderObject();
    if (box is RenderBox && box.attached && box.hasSize) {
      sourceRect = box.localToGlobal(Offset.zero) & box.size;
    }
    Navigator.of(badgeContext).push(
      LiquidMorphPageRoute<void>(
        sourceRect: sourceRect,
        builder: (_) => StationDetailScreen(station: st),
      ),
    );
  }
}

/// Staggered one-shot entrance for map badges: fade + scale 0.6→1.0 on the
/// house spring, delayed 12 ms per item (capped at 300 ms). Instant under
/// reduced motion.
class _StaggeredEntrance extends StatefulWidget {
  final Widget child;
  final int index;

  const _StaggeredEntrance({required this.child, this.index = 0});

  @override
  State<_StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<_StaggeredEntrance> {
  bool _entered = false;

  @override
  void initState() {
    super.initState();
    final reduced = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (reduced) {
      _entered = true;
      return;
    }
    Future.delayed(
      Duration(milliseconds: math.min(widget.index * 12, 300)),
      () {
        if (mounted) setState(() => _entered = true);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduced = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: _entered ? 1.0 : 0.0),
      duration: (!_entered || reduced)
          ? Duration.zero
          : const Duration(milliseconds: 280),
      curve: AppGlassTheme.spring,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.scale(
          scale: 0.6 + 0.4 * t,
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}

class _SearchAndFavoritesMarkersWidget extends ConsumerWidget {
  const _SearchAndFavoritesMarkersWidget();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favoritesAsync = ref.watch(favoritesStreamProvider);
    final searchState = ref.watch(searchProvider);
    final searchNotifier = ref.read(searchProvider.notifier);
    final favoritesController = ref.read(favoritesControllerProvider);
    final precipNotifier = ref.read(pointPrecipitationProvider.notifier);

    return Stack(
      children: [
        favoritesAsync.when(
          data: (favorites) => MarkerLayer(
            markers: favorites
                .map((fav) => _buildFavoriteMarker(fav, precipNotifier))
                .toList(),
          ),
          loading: () => const SizedBox.shrink(),
          error: (e, stack) => const SizedBox.shrink(),
        ),
        MarkerLayer(
          markers: [
            ...searchState.pinnedMarkers.map(
              (marker) => _buildSearchMarker(
                context: context,
                location: marker,
                notifier: searchNotifier,
                favorites: favoritesAsync.value ?? const [],
                favoritesController: favoritesController,
                precipNotifier: precipNotifier,
              ),
            ),
            if (searchState.tempMarker != null &&
                !searchState.pinnedMarkers.any(
                  (m) =>
                      m.lat == searchState.tempMarker!.lat &&
                      m.lon == searchState.tempMarker!.lon,
                ))
              _buildSearchMarker(
                context: context,
                location: searchState.tempMarker!,
                notifier: searchNotifier,
                favorites: favoritesAsync.value ?? const [],
                favoritesController: favoritesController,
                precipNotifier: precipNotifier,
              ),
          ],
        ),
      ],
    );
  }
}

class _UserLocationLayerWidget extends ConsumerWidget {
  const _UserLocationLayerWidget();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showLocation = ref.watch(
      layerSettingsProvider.select((s) => s.showLocation),
    );
    if (!showLocation) return const SizedBox.shrink();

    final userPosAsync = ref.watch(userPositionStreamProvider);
    final compassHeadingAsync = ref.watch(compassHeadingStreamProvider);

    return userPosAsync.when(
      data: (pos) {
        if (pos == null) return const SizedBox.shrink();
        final userPoint = LatLng(pos.latitude, pos.longitude);
        final heading = compassHeadingAsync.value ?? pos.heading;
        final reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;

        return Stack(
          children: [
            _UserAccuracyCircle(
              point: userPoint,
              accuracy: pos.accuracy,
              animate: !reduced,
            ),
            MarkerLayer(
              markers: [
                Marker(
                  point: userPoint,
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.4, end: 1.0),
                    duration: reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 300),
                    curve: AppGlassTheme.spring,
                    builder: (context, t, child) =>
                        Transform.scale(scale: t, child: child),
                    child: _UserLocationMarkerWidget(heading: heading),
                  ),
                ),
              ],
            ),
          ],
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (e, stack) => const SizedBox.shrink(),
    );
  }
}

/// GPS accuracy circle whose radius tweens between fixes — but only when the
/// accuracy changes meaningfully (>15%), so GPS jitter never re-animates it
/// (plan §4.2 user dot + accuracy).
class _UserAccuracyCircle extends StatefulWidget {
  final LatLng point;
  final double accuracy;
  final bool animate;

  const _UserAccuracyCircle({
    required this.point,
    required this.accuracy,
    required this.animate,
  });

  @override
  State<_UserAccuracyCircle> createState() => _UserAccuracyCircleState();
}

class _UserAccuracyCircleState extends State<_UserAccuracyCircle> {
  late double _displayedAccuracy;

  @override
  void initState() {
    super.initState();
    _displayedAccuracy = widget.accuracy;
  }

  @override
  void didUpdateWidget(covariant _UserAccuracyCircle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.accuracy > 0 &&
        ((widget.accuracy - _displayedAccuracy).abs() / _displayedAccuracy) >
            0.15) {
      setState(() => _displayedAccuracy = widget.accuracy);
    }
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: _displayedAccuracy),
      duration: widget.animate
          ? const Duration(milliseconds: 300)
          : Duration.zero,
      curve: AppGlassTheme.spring,
      builder: (context, radius, _) => CircleLayer(
        circles: [
          CircleMarker(
            point: widget.point,
            radius: radius,
            useRadiusInMeter: true,
            color: const Color(0x1A0084FF),
            borderColor: const Color(0x660084FF),
            borderStrokeWidth: 1,
          ),
        ],
      ),
    );
  }
}

/// Display all favorites on the map with little warm yellow dots.
/// Tapping a dot opens the precipitation details modal for that favorite.
Marker _buildFavoriteMarker(
  FavoriteLocation fav,
  PointPrecipitationNotifier precipNotifier,
) {
  return Marker(
    point: LatLng(fav.latitude, fav.longitude),
    width: 32,
    height: 32,
    alignment: Alignment.center,
    child: Tooltip(
      message: fav.name,
      decoration: kCrystalTooltipDecoration,
      textStyle: kCrystalTooltipTextStyle,
      child: BouncyPressable(
        scaleDown: 0.85,
        // selectionClick per the haptic master table (plan §5), fired below.
        enableHaptic: false,
        behavior: HitTestBehavior.opaque,
        onTap: () {
          AppGlassTheme.hapticSelect();
          precipNotifier.calculateForPoint(
            LatLng(fav.latitude, fav.longitude),
            locationName: fav.name,
          );
        },
        onLongPress: () {
          // Long-press engage = mediumImpact (haptic master table §5), also
          // opens the precip details for the easier 32 px target.
          AppGlassTheme.hapticImpact();
          precipNotifier.calculateForPoint(
            LatLng(fav.latitude, fav.longitude),
            locationName: fav.name,
          );
        },
        child: Center(
          child: Container(
            // Halo ring enlarging the 8 px visual to a comfortable target.
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.30),
                width: 1.0,
              ),
            ),
            alignment: Alignment.center,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFF5A623), // Distinct warm yellow
                border: Border.all(color: Colors.white, width: 1.5),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black45,
                    blurRadius: 3,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Modern, phone-sized search marker popup over the searched city.
/// Features a favorites toggle (replaces old fix button) and an option to open the details modal.
/// Apple Liquid Crystal glowing pin marker for searched and pinned cities.
/// Stays accurately pinned to coordinates without jumping or blocking the map during zoom.
Marker _buildSearchMarker({
  required BuildContext context,
  required SearchLocation location,
  required SearchNotifier notifier,
  required List<FavoriteLocation> favorites,
  required FavoritesController favoritesController,
  required PointPrecipitationNotifier precipNotifier,
}) {
  final isFav = favorites.any(
    (f) =>
        (f.latitude - location.lat).abs() < 0.005 &&
        (f.longitude - location.lon).abs() < 0.005,
  );

  return Marker(
    point: LatLng(location.lat, location.lon),
    width: 44,
    height: 52,
    alignment: Alignment.bottomCenter,
    child: Tooltip(
      message: location.shortName,
      decoration: kCrystalTooltipDecoration,
      textStyle: kCrystalTooltipTextStyle,
      child: BouncyPressable(
        scaleDown: 0.90,
        behavior: HitTestBehavior.opaque,
        onTap: () {
          precipNotifier.calculateForPoint(
            LatLng(location.lat, location.lon),
            locationName: location.shortName,
          );
        },
        child: _LiquidCrystalMapPin(
          name: location.shortName,
          isFavorite: isFav,
        ),
      ),
    ),
  );
}

/// Animated liquid crystal pin marker with a subtle pulsating radar target halo,
/// directional specular rim border, and vibrant drop pin aesthetic.
class _LiquidCrystalMapPin extends StatefulWidget {
  final String name;
  final bool isFavorite;

  const _LiquidCrystalMapPin({required this.name, this.isFavorite = false});

  @override
  State<_LiquidCrystalMapPin> createState() => _LiquidCrystalMapPinState();
}

class _LiquidCrystalMapPinState extends State<_LiquidCrystalMapPin>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final AnimationController _dropController;
  late final Animation<double> _pulseScale;
  late final Animation<double> _pulseOpacity;
  Timer? _retireTimer;
  bool _pulseRetired = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _pulseScale = Tween<double>(begin: 1.0, end: 1.7).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOutCubic),
    );
    _pulseOpacity = Tween<double>(begin: 0.65, end: 0.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOutCubic),
    );

    _dropController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );

    final reduced = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (reduced) {
      // Reduced motion: pin lands instantly, halo static at its retirement
      // alpha (plan §6.6).
      _pulseRetired = true;
      _pulseController.value = 0.0;
      _dropController.value = 1.0;
    } else {
      _pulseController.repeat();
      // Pulse discipline: retire after 3 cycles into a static 0.25 halo
      // (plan §4.2 pin drop + discipline).
      _retireTimer = Timer(const Duration(milliseconds: 1800 * 3), () {
        if (!mounted) return;
        setState(() => _pulseRetired = true);
        _pulseController.stop();
      });
      _dropController.forward();
    }
  }

  @override
  void dispose() {
    _retireTimer?.cancel();
    _pulseController.dispose();
    _dropController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = widget.isFavorite
        ? const Color(0xFFF5A623)
        : const Color(0xFF007AFF);
    final secondaryColor = widget.isFavorite
        ? const Color(0xFFE65100)
        : const Color(0xFF0051B3);

    return RepaintBoundary(
      child: SizedBox(
        width: 44,
        height: 52,
        child: Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: [
            // 1. Pulsing radar target ground halo — retires to a static 0.25
            // halo after 3 cycles (plan §4.2).
            Positioned(
              bottom: 0,
              child: _pulseRetired
                  ? Container(
                      width: 22,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: primaryColor.withValues(alpha: 0.25),
                      ),
                    )
                  : AnimatedBuilder(
                      animation: _pulseController,
                      builder: (context, child) {
                        return Transform.scale(
                          scale: _pulseScale.value,
                          child: Opacity(
                            opacity: _pulseOpacity.value,
                            child: child,
                          ),
                        );
                      },
                      child: Container(
                        width: 22,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: primaryColor.withValues(alpha: 0.5),
                          boxShadow: [
                            BoxShadow(
                              color: primaryColor,
                              blurRadius: 8,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                      ),
                    ),
            ),

            // 2. Ground contact shadow
            Positioned(
              bottom: 2,
              child: Container(
                width: 14,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withValues(alpha: 0.45),
                  boxShadow: const [
                    BoxShadow(color: Colors.black38, blurRadius: 4),
                  ],
                ),
              ),
            ),

            // 3. Liquid Crystal Drop Pin Body — drops in translateY −18→0
            // with a 1.12→0.98→1.0 jelly settle over 420 ms (plan §4.2).
            Positioned(
              bottom: 5,
              child: AnimatedBuilder(
                animation: _dropController,
                builder: (context, child) {
                  final t = _dropController.value;
                  final double scale;
                  final double dy;
                  if (t < 0.6) {
                    final p = Curves.easeOutCubic.transform(t / 0.6);
                    scale = 1.12 + (0.98 - 1.12) * p;
                    dy = -18.0 + 18.0 * p;
                  } else {
                    final p = Curves.easeOutCubic.transform((t - 0.6) / 0.4);
                    scale = 0.98 + (1.0 - 0.98) * p;
                    dy = 0;
                  }
                  return Transform.translate(
                    offset: Offset(0, dy),
                    child: Transform.scale(
                      scale: scale,
                      alignment: Alignment.bottomCenter,
                      child: child,
                    ),
                  );
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Head: Crystal Gem Squircle
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [primaryColor, secondaryColor],
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.55),
                          width: 0.9,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: primaryColor.withValues(alpha: 0.45),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Icon(
                          widget.isFavorite
                              ? CupertinoIcons.star_fill
                              : CupertinoIcons.location_fill,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),

                    // Pointer needle tip pointing directly at coordinates
                    CustomPaint(
                      size: const Size(10, 6),
                      painter: _TriangleNeedlePainter(color: secondaryColor),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TriangleNeedlePainter extends CustomPainter {
  final Color color;

  const _TriangleNeedlePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _TriangleNeedlePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Dedicated, isolated widget for the animated radar layer.
/// Dedicated, isolated widget for the animated radar layer.
/// Employs a double-buffered ping-pong tile layer with continuous temporal
/// cross-fade interpolation to eliminate visual blinking and produce fluid
/// Dedicated, isolated widget for the animated radar layer.
/// Employs a double-buffered ping-pong tile layer with continuous temporal
/// cross-fade interpolation, lookahead pre-warming, and instantaneous tile
/// display to eliminate all visual blinking and produce fluid cloud motion.
class _RadarAnimationLayer extends ConsumerStatefulWidget {
  const _RadarAnimationLayer();

  @override
  ConsumerState<_RadarAnimationLayer> createState() =>
      _RadarAnimationLayerState();
}

class _RadarAnimationLayerState extends ConsumerState<_RadarAnimationLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnimation;

  String? _slotATemplate;
  String? _slotBTemplate;
  bool _activeSlotIsB = false;
  int _lastFrameIndex = -1;
  RadarMode? _lastRadarMode;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.linear,
    );
    _fadeController.value = 1.0;

    _fadeController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _prewarmLookaheadFrame();
      }
    });
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  void _prewarmLookaheadFrame() {
    final timelineState = ref.read(timelineProvider);
    if (!timelineState.isPlaying || timelineState.frames.isEmpty) return;

    final radarMode = ref.read(layerSettingsProvider).radarMode;
    final isSnow = radarMode == RadarMode.snow;
    final nextIndex =
        (timelineState.currentIndex + 1) % timelineState.frames.length;
    final nextFrame = timelineState.frames[nextIndex];
    final nextTemplate = isSnow
        ? nextFrame.snowTileUrlTemplate
        : nextFrame.rainTileUrlTemplate;

    if (mounted) {
      setState(() {
        if (_activeSlotIsB) {
          _slotATemplate = nextTemplate;
        } else {
          _slotBTemplate = nextTemplate;
        }
      });
    }
  }

  String _getFrameTemplate(RadarFrame frame, RadarMode mode) {
    return switch (mode) {
      RadarMode.snow => frame.snowTileUrlTemplate,
      RadarMode.radarLightning => frame.radarLightningTileUrlTemplate,
      _ => frame.rainTileUrlTemplate,
    };
  }

  @override
  Widget build(BuildContext context) {
    final radarMode = ref.watch(
      layerSettingsProvider.select((s) => s.radarMode),
    );
    final radarOpacity = ref.watch(
      layerSettingsProvider.select((s) => s.radarOpacity),
    );
    final currentFrame = ref.watch(
      timelineProvider.select((s) => s.currentFrame),
    );
    final currentIndex = ref.watch(
      timelineProvider.select((s) => s.currentIndex),
    );
    final isPlaying = ref.watch(timelineProvider.select((s) => s.isPlaying));
    final frames = ref.watch(timelineProvider.select((s) => s.frames));

    if (currentFrame == null) return const SizedBox.shrink();

    final targetTemplate = _getFrameTemplate(currentFrame, radarMode);

    if (_slotATemplate == null || _lastRadarMode != radarMode) {
      _slotATemplate = targetTemplate;
      _activeSlotIsB = false;
      _lastFrameIndex = currentIndex;
      _lastRadarMode = radarMode;
      _fadeController.value = 1.0;

      if (frames.isNotEmpty) {
        final nextIdx = (currentIndex + 1) % frames.length;
        _slotBTemplate = _getFrameTemplate(frames[nextIdx], radarMode);
      }
    } else {
      final currentActiveTemplate = _activeSlotIsB
          ? _slotBTemplate
          : _slotATemplate;

      if (targetTemplate != currentActiveTemplate) {
        final stepDelta = (_lastFrameIndex - currentIndex).abs();
        _lastFrameIndex = currentIndex;

        if (isPlaying) {
          _fadeController.duration = const Duration(milliseconds: 280);
        } else if (stepDelta <= 1) {
          _fadeController.duration = const Duration(milliseconds: 80);
        } else {
          _fadeController.duration = Duration.zero;
        }

        final inactiveHasTarget = _activeSlotIsB
            ? (_slotATemplate == targetTemplate)
            : (_slotBTemplate == targetTemplate);

        if (_activeSlotIsB) {
          if (!inactiveHasTarget) _slotATemplate = targetTemplate;
          _activeSlotIsB = false;
        } else {
          if (!inactiveHasTarget) _slotBTemplate = targetTemplate;
          _activeSlotIsB = true;
        }

        if (_fadeController.duration == Duration.zero) {
          _fadeController.value = 1.0;
          if (frames.isNotEmpty) {
            final nextIdx = (currentIndex + 1) % frames.length;
            if (_activeSlotIsB) {
              _slotATemplate = _getFrameTemplate(frames[nextIdx], radarMode);
            } else {
              _slotBTemplate = _getFrameTemplate(frames[nextIdx], radarMode);
            }
          }
        } else {
          _fadeController.forward(from: 0.0);
        }
      }
    }

    // Build the TileLayers once per provider tick (frame swap / mode change)
    // and reference the SAME instances inside the fade builder. Fade ticks
    // (every animation frame) then only update the Opacity alphas — the
    // TileLayer elements, their flutter_map tile state and their rasterized
    // RepaintBoundary layers are reused without any rebuild (plan §4.2
    // playback decoupling).
    final Widget? slotALayer = _slotATemplate != null
        ? RepaintBoundary(
            child: TileLayer(
              // Stable slot key: flutter_map reloads tile images when the
              // urlTemplate changes on the same element (TileLayerState
              // didUpdateWidget), so the element and its caches survive the
              // per-frame template swap.
              key: const ValueKey('radar_slotA'),
              urlTemplate: _slotATemplate!,
              tileDisplay: const TileDisplay.instantaneous(),
              keepBuffer: 2,
              panBuffer: 1,
              tileProvider: MeteocatTileProvider(
                headers: const {'User-Agent': 'RadarCAT-Flutter/1.0'},
              ),
              minNativeZoom: AppConstants.radarNativeZoom,
              maxNativeZoom: AppConstants.radarNativeZoom,
              maxZoom: 18,
              errorImage: MemoryImage(kTransparentTileBytes),
              errorTileCallback: (tile, error, stackTrace) {},
              userAgentPackageName: 'cat.radarcat.app',
            ),
          )
        : null;
    final Widget? slotBLayer = _slotBTemplate != null
        ? RepaintBoundary(
            child: TileLayer(
              key: const ValueKey('radar_slotB'),
              urlTemplate: _slotBTemplate!,
              tileDisplay: const TileDisplay.instantaneous(),
              keepBuffer: 2,
              panBuffer: 1,
              tileProvider: MeteocatTileProvider(
                headers: const {'User-Agent': 'RadarCAT-Flutter/1.0'},
              ),
              minNativeZoom: AppConstants.radarNativeZoom,
              maxNativeZoom: AppConstants.radarNativeZoom,
              maxZoom: 18,
              errorImage: MemoryImage(kTransparentTileBytes),
              errorTileCallback: (tile, error, stackTrace) {},
              userAgentPackageName: 'cat.radarcat.app',
            ),
          )
        : null;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _fadeAnimation,
        builder: (context, _) {
          final progress = _fadeAnimation.value;
          final double opacityA;
          final double opacityB;

          if (_activeSlotIsB) {
            opacityA = (1.0 - progress) * radarOpacity;
            opacityB = progress * radarOpacity;
          } else {
            opacityB = (1.0 - progress) * radarOpacity;
            opacityA = progress * radarOpacity;
          }

          return Stack(
            children: [
              // Slot A: Permanent mounted TileLayer with instantaneous tile rendering
              if (slotALayer != null)
                Opacity(opacity: opacityA.clamp(0.0, 1.0), child: slotALayer),

              // Slot B: Permanent mounted TileLayer with instantaneous tile rendering
              if (slotBLayer != null)
                Opacity(opacity: opacityB.clamp(0.0, 1.0), child: slotBLayer),
            ],
          );
        },
      ),
    );
  }
}

class _SatelliteLayerWidget extends ConsumerStatefulWidget {
  const _SatelliteLayerWidget();

  @override
  ConsumerState<_SatelliteLayerWidget> createState() =>
      _SatelliteLayerWidgetState();
}

class _SatelliteLayerWidgetState extends ConsumerState<_SatelliteLayerWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnimation;

  String? _slotAIsoTime;
  String? _slotBIsoTime;
  bool _activeSlotIsB = false;
  int _lastFrameIndex = -1;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: AppConstants.animationSpeedMs),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.linear,
    );
    _fadeController.value = 1.0;

    _fadeController.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        final timelineState = ref.read(timelineProvider);
        if (timelineState.frames.isEmpty) return;
        final currentIso = _activeSlotIsB ? _slotBIsoTime : _slotAIsoTime;
        if (currentIso == null) return;
        final nextIso = _findNextDifferentIsoTime(
          timelineState.currentIndex,
          timelineState.frames,
          currentIso,
        );
        if (nextIso != null && mounted) {
          setState(() {
            if (_activeSlotIsB) {
              _slotAIsoTime = nextIso;
            } else {
              _slotBIsoTime = nextIso;
            }
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  /// Resolves the EUMETSAT satellite ISO timestamp for a given frame.
  /// During prediction frames (nowcasting), holds the latest available observation frame's
  /// satellite image so the satellite view never disappears.
  String _resolveIsoTime(RadarFrame frame, List<RadarFrame> frames) {
    if (!frame.isPrediction) {
      return frame.eumetsatIsoTime;
    }
    final obsFrames = frames.where((f) => !f.isPrediction);
    if (obsFrames.isNotEmpty) {
      return obsFrames.last.eumetsatIsoTime;
    }
    return frame.eumetsatIsoTime;
  }

  /// Searches ahead in the timeline for the next frame that has a different satellite ISO timestamp.
  String? _findNextDifferentIsoTime(
    int currentIndex,
    List<RadarFrame> frames,
    String currentIso,
  ) {
    if (frames.isEmpty) return null;
    for (var i = 1; i < frames.length; i++) {
      final idx = (currentIndex + i) % frames.length;
      final iso = _resolveIsoTime(frames[idx], frames);
      if (iso != currentIso) {
        return iso;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final satelliteEnabled = ref.watch(
      layerSettingsProvider.select((s) => s.satelliteEnabled),
    );
    if (!satelliteEnabled) return const SizedBox.shrink();

    final satelliteOpacity = ref.watch(
      layerSettingsProvider.select((s) => s.satelliteOpacity),
    );
    final cloudsOnly = ref.watch(
      layerSettingsProvider.select((s) => s.cloudsOnly),
    );
    final currentFrame = ref.watch(
      timelineProvider.select((s) => s.currentFrame),
    );
    final currentIndex = ref.watch(
      timelineProvider.select((s) => s.currentIndex),
    );
    final isPlaying = ref.watch(timelineProvider.select((s) => s.isPlaying));
    final frames = ref.watch(timelineProvider.select((s) => s.frames));

    if (currentFrame == null || frames.isEmpty) {
      return const SizedBox.shrink();
    }

    final targetIsoTime = _resolveIsoTime(currentFrame, frames);

    if (_slotAIsoTime == null) {
      _slotAIsoTime = targetIsoTime;
      _activeSlotIsB = false;
      _lastFrameIndex = currentIndex;
      _fadeController.value = 1.0;

      final nextIso = _findNextDifferentIsoTime(
        currentIndex,
        frames,
        targetIsoTime,
      );
      _slotBIsoTime = nextIso ?? targetIsoTime;
    } else {
      final currentActiveIsoTime = _activeSlotIsB
          ? _slotBIsoTime
          : _slotAIsoTime;

      if (targetIsoTime != currentActiveIsoTime) {
        final stepDelta = (_lastFrameIndex - currentIndex).abs();
        _lastFrameIndex = currentIndex;

        if (isPlaying) {
          _fadeController.duration = const Duration(
            milliseconds: AppConstants.animationSpeedMs,
          );
        } else if (stepDelta <= 1) {
          _fadeController.duration = const Duration(milliseconds: 80);
        } else {
          _fadeController.duration = Duration.zero;
        }

        final inactiveHasTarget = _activeSlotIsB
            ? (_slotAIsoTime == targetIsoTime)
            : (_slotBIsoTime == targetIsoTime);

        if (_activeSlotIsB) {
          if (!inactiveHasTarget) _slotAIsoTime = targetIsoTime;
          _activeSlotIsB = false;
        } else {
          if (!inactiveHasTarget) _slotBIsoTime = targetIsoTime;
          _activeSlotIsB = true;
        }

        if (_fadeController.duration == Duration.zero) {
          _fadeController.value = 1.0;
          final nextIso = _findNextDifferentIsoTime(
            currentIndex,
            frames,
            targetIsoTime,
          );
          if (nextIso != null) {
            if (_activeSlotIsB) {
              _slotAIsoTime = nextIso;
            } else {
              _slotBIsoTime = nextIso;
            }
          }
        } else {
          _fadeController.forward(from: 0.0);
        }
      } else {
        // Active ISO has not changed (e.g. adjacent radar frames share the same satellite interval).
        // Ensure the inactive lookahead slot is pre-warmed with the next distinct ISO time.
        if (!_fadeController.isAnimating) {
          final nextIso = _findNextDifferentIsoTime(
            currentIndex,
            frames,
            targetIsoTime,
          );
          if (nextIso != null) {
            if (_activeSlotIsB && _slotAIsoTime != nextIso) {
              _slotAIsoTime = nextIso;
            } else if (!_activeSlotIsB && _slotBIsoTime != nextIso) {
              _slotBIsoTime = nextIso;
            }
          }
        }
      }
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _fadeAnimation,
        builder: (context, _) {
          final progress = _fadeAnimation.value;

          // Solid cross-dissolve:
          // The base (outgoing) slot is held at satelliteOpacity so the background never bleeds through.
          // The incoming top slot dissolves in from 0.0 to satelliteOpacity.
          // When idle (not animating), the active slot is at satelliteOpacity, and the inactive slot is at 0.0.
          final isAnimating = _fadeController.isAnimating;
          final double baseOpacity = isAnimating ? satelliteOpacity : 0.0;
          final double incomingOpacity = isAnimating
              ? progress * satelliteOpacity
              : satelliteOpacity;

          final Widget bottomWidget;
          final Widget topWidget;

          if (_activeSlotIsB) {
            // Slot B is incoming on top of Slot A (Slot A remains visible underneath at baseOpacity)
            bottomWidget = _buildSatelliteTileLayer(
              _slotAIsoTime,
              baseOpacity,
              cloudsOnly,
              'slotA',
            );
            topWidget = _buildSatelliteTileLayer(
              _slotBIsoTime,
              incomingOpacity,
              cloudsOnly,
              'slotB',
            );
          } else {
            // Slot A is incoming on top of Slot B (Slot B remains visible underneath at baseOpacity)
            bottomWidget = _buildSatelliteTileLayer(
              _slotBIsoTime,
              baseOpacity,
              cloudsOnly,
              'slotB',
            );
            topWidget = _buildSatelliteTileLayer(
              _slotAIsoTime,
              incomingOpacity,
              cloudsOnly,
              'slotA',
            );
          }

          return Stack(children: [bottomWidget, topWidget]);
        },
      ),
    );
  }

  Widget _buildSatelliteTileLayer(
    String? isoTime,
    double opacity,
    bool cloudsOnly,
    String slotKey,
  ) {
    if (isoTime == null) return const SizedBox.shrink();

    final clampedOpacity = opacity.clamp(0.0, 1.0);

    final tileLayer = TileLayer(
      key: ValueKey('satellite_$slotKey'),
      wmsOptions: WMSTileLayerOptions(
        baseUrl: 'https://view.eumetsat.int/geoserver/wms?',
        layers: const [AppConstants.eumetsatLayer],
        format: 'image/png',
        version: '1.3.0',
        transparent: true,
        otherParameters: {'time': isoTime},
      ),
      tileProvider: CachedTileProvider(sourceKey: 'eumetsat'),
      tileDisplay: const TileDisplay.instantaneous(),
      keepBuffer: 2,
      panBuffer: 1,
      minNativeZoom: 4,
      maxNativeZoom: 8,
      maxZoom: 18,
      errorImage: MemoryImage(kTransparentTileBytes),
      errorTileCallback: (tile, error, stackTrace) {},
      userAgentPackageName: 'cat.radarcat.app',
    );

    return Opacity(
      opacity: clampedOpacity,
      child: RepaintBoundary(
        child: cloudsOnly
            ? ColorFiltered(
                colorFilter: const ColorFilter.mode(
                  Colors.black,
                  BlendMode.screen,
                ),
                child: tileLayer,
              )
            : tileLayer,
      ),
    );
  }
}

/// User location dot with a low-pass-filtered heading arrow (factor 0.15)
/// rendered through [AnimatedRotation] so raw compass jitter never reaches
/// the screen; the arrow fades in/out on heading validity.
class _UserLocationMarkerWidget extends StatefulWidget {
  final double? heading;

  const _UserLocationMarkerWidget({this.heading});

  @override
  State<_UserLocationMarkerWidget> createState() =>
      _UserLocationMarkerWidgetState();
}

class _UserLocationMarkerWidgetState extends State<_UserLocationMarkerWidget> {
  double? _smoothedHeading;

  @override
  void didUpdateWidget(covariant _UserLocationMarkerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newHeading = widget.heading;
    if (newHeading == null) return;
    if (_smoothedHeading == null) {
      _smoothedHeading = newHeading;
      return;
    }
    // Low-pass filter with angular wrap-around (factor 0.15, plan §4.2).
    final delta = ((newHeading - _smoothedHeading! + 540.0) % 360.0) - 180.0;
    var next = (_smoothedHeading! + delta * 0.15) % 360.0;
    if (next < 0) next += 360.0;
    _smoothedHeading = next;
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final heading = _smoothedHeading ?? widget.heading;

    return RepaintBoundary(
      child: SizedBox(
        width: 44,
        height: 44,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Direction indicator arrow (fades on heading validity)
            AnimatedOpacity(
              opacity: heading != null ? 1.0 : 0.0,
              duration: reduced ? Duration.zero : AppGlassTheme.durMicro,
              child: AnimatedRotation(
                turns: (heading ?? 0.0) / 360.0,
                duration: reduced
                    ? Duration.zero
                    : const Duration(milliseconds: 120),
                curve: Curves.easeOut,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: CustomPaint(
                      size: const Size(12, 10),
                      painter: _HeadingArrowPainter(),
                    ),
                  ),
                ),
              ),
            ),

            // Translucent pulse aura
            Container(
              width: 26,
              height: 26,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0x33007AFF),
              ),
            ),

            // Crisp core blue dot with white border and shadow
            Container(
              width: 15,
              height: 15,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF007AFF),
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x4D000000),
                    blurRadius: 5,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeadingArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF007AFF)
      ..style = PaintingStyle.fill;

    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width / 2, size.height * 0.7)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
