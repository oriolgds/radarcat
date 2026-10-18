import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../core/constants/app_constants.dart';
import '../../core/utils/geo_math.dart';
import '../../data/datasources/cached_tile_provider.dart';
import '../../data/datasources/database/app_database.dart';
import '../../data/datasources/meteocat_tile_provider.dart';
import '../../data/models/geojson_layer_data.dart';
import '../../data/models/radar_frame.dart';
import '../../domain/entities/app_entities.dart';
import '../../domain/entities/xdde_lightning.dart';
import '../providers/favorites_providers.dart';
import '../providers/forecast_providers.dart';
import '../providers/layers_providers.dart';
import '../providers/lightning_providers.dart';
import '../providers/location_providers.dart';
import '../providers/precipitation_providers.dart';
import '../providers/radar_providers.dart';
import '../providers/satellite_providers.dart';
import '../providers/search_providers.dart';
import '../providers/xema_providers.dart';
import 'cupertino_glass.dart';

class RadarMapView extends ConsumerStatefulWidget {
  final MapController mapController;

  const RadarMapView({super.key, required this.mapController});

  @override
  ConsumerState<RadarMapView> createState() => _RadarMapViewState();
}

class _RadarMapViewState extends ConsumerState<RadarMapView> {
  double _currentZoom = AppConstants.defaultZoom;

  @override
  Widget build(BuildContext context) {
    final precipNotifier = ref.read(pointPrecipitationProvider.notifier);

    return FlutterMap(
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
            HapticFeedback.selectionClick();
            showGlassSnackBar(
              context,
              'Només hi ha dades disponibles per a punts de Catalunya.',
              icon: CupertinoIcons.exclamationmark_triangle_fill,
              iconColor: const Color(0xFFFF9500),
              duration: const Duration(seconds: 2),
            );
            return;
          }
          precipNotifier.calculateForPoint(point);
        },
      ),
      children: [
        // 1. Basemap Layer (memoized, only rebuilds on basemap type switch)
        const _BasemapLayerWidget(),

        // 2. EUMETSAT Satellite Layer (WMS)
        const _SatelliteLayerWidget(),

        // 3. High-Performance Radar Layer
        const _RadarAnimationLayer(),

        // 4. ICGC Municipis Polygons (isolated, memoized, with hardware simplification)
        const _MunicipisLayerWidget(),

        // 5. ICGC Comarques Polygons (isolated, memoized)
        const _ComarquesLayerWidget(),

        // 5.5 SMP Weather Hazard Warning Polygons (isolated, memoized)
        const _SmpWarningsOverlayWidget(),

        // 6. Comarques Centroid Text Labels (only shown when zoomed in)
        _ComarquesLabelsWidget(currentZoom: _currentZoom),

        // 6.5 XDDE Real-time Lightning Strikes Layer
        const _LightningLayerWidget(),

        // 7. Meteocat XEMA Weather Stations Layer (with LOD optimization for zoom < 9.5)
        _XemaStationsLayerWidget(currentZoom: _currentZoom),

        // 8. Favorite & Search Markers
        const _SearchAndFavoritesMarkersWidget(),

        // 9. User GPS Location & Compass Cone (isolated to prevent 60fps full-map rebuilds)
        const _UserLocationLayerWidget(),
      ],
    );
  }
}

class _BasemapLayerWidget extends ConsumerWidget {
  const _BasemapLayerWidget();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final satelliteEnabled = ref.watch(
      layerSettingsProvider.select((s) => s.satelliteEnabled),
    );
    if (satelliteEnabled) return const SizedBox.shrink();

    final basemap = ref.watch(layerSettingsProvider.select((s) => s.basemap));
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
}

class _MunicipisLayerWidget extends ConsumerStatefulWidget {
  const _MunicipisLayerWidget();

  @override
  ConsumerState<_MunicipisLayerWidget> createState() =>
      _MunicipisLayerWidgetState();
}

class _MunicipisLayerWidgetState extends ConsumerState<_MunicipisLayerWidget> {
  GeoJsonLayerData? _lastData;
  double? _lastOpacity;
  List<Polyline>? _cachedPolylines;

  @override
  Widget build(BuildContext context) {
    final showMunicipis = ref.watch(
      layerSettingsProvider.select((s) => s.showMunicipis),
    );
    final opacity = ref.watch(
      layerSettingsProvider.select((s) => s.municipisOpacity),
    );

    if (!showMunicipis || opacity <= 0.01) return const SizedBox.shrink();

    final municipisAsync = ref.watch(municipisDataProvider);

    return RepaintBoundary(
      child: municipisAsync.when(
        data: (data) {
          final clampedOpacity = opacity.clamp(0.0, 1.0);
          if (_cachedPolylines == null ||
              _lastData != data ||
              _lastOpacity != clampedOpacity) {
            _lastData = data;
            _lastOpacity = clampedOpacity;
            final color = const Color(0xFF646464)
                .withValues(alpha: clampedOpacity);
            final lines = data.borderLines.isNotEmpty
                ? data.borderLines
                : data.features
                      .expand((f) => f.rings.map((r) => r.points))
                      .toList(growable: false);
            _cachedPolylines = lines
                .map(
                  (pts) =>
                      Polyline(points: pts, color: color, strokeWidth: 0.8),
                )
                .toList(growable: false);
          }

          return PolylineLayer(
            polylines: _cachedPolylines!,
            simplificationTolerance: 0.4,
            cullingMargin: 10,
          );
        },
        loading: () => const SizedBox.shrink(),
        error: (e, stack) => const SizedBox.shrink(),
      ),
    );
  }
}

class _ComarquesLayerWidget extends ConsumerStatefulWidget {
  const _ComarquesLayerWidget();

  @override
  ConsumerState<_ComarquesLayerWidget> createState() =>
      _ComarquesLayerWidgetState();
}

class _ComarquesLayerWidgetState extends ConsumerState<_ComarquesLayerWidget> {
  GeoJsonLayerData? _lastData;
  double? _lastOpacity;
  List<Polyline>? _cachedPolylines;

  @override
  Widget build(BuildContext context) {
    final opacity = ref.watch(
      layerSettingsProvider.select((s) => s.comarquesOpacity),
    );
    if (opacity <= 0.01) return const SizedBox.shrink();

    final comarquesAsync = ref.watch(comarquesDataProvider);

    return RepaintBoundary(
      child: comarquesAsync.when(
        data: (data) {
          final clampedOpacity = opacity.clamp(0.0, 1.0);
          if (_cachedPolylines == null ||
              _lastData != data ||
              _lastOpacity != clampedOpacity) {
            _lastData = data;
            _lastOpacity = clampedOpacity;
            final color = const Color(0xFF222222)
                .withValues(alpha: clampedOpacity);
            final lines = data.borderLines.isNotEmpty
                ? data.borderLines
                : data.features
                      .expand((f) => f.rings.map((r) => r.points))
                      .toList(growable: false);
            _cachedPolylines = lines
                .map(
                  (pts) =>
                      Polyline(points: pts, color: color, strokeWidth: 1.5),
                )
                .toList(growable: false);
          }

          return PolylineLayer(
            polylines: _cachedPolylines!,
            simplificationTolerance: 0.4,
            cullingMargin: 10,
          );
        },
        loading: () => const SizedBox.shrink(),
        error: (e, stack) => const SizedBox.shrink(),
      ),
    );
  }
}

class _SmpWarningsOverlayWidget extends ConsumerStatefulWidget {
  const _SmpWarningsOverlayWidget();

  @override
  ConsumerState<_SmpWarningsOverlayWidget> createState() =>
      _SmpWarningsOverlayWidgetState();
}

class _SmpWarningsOverlayWidgetState
    extends ConsumerState<_SmpWarningsOverlayWidget> {
  GeoJsonLayerData? _lastComarques;
  List<dynamic>? _lastAlerts;
  List<Polygon>? _cachedPolygons;

  @override
  Widget build(BuildContext context) {
    final showSmpWarnings = ref.watch(
      layerSettingsProvider.select((s) => s.showSmpWarnings),
    );
    if (!showSmpWarnings) return const SizedBox.shrink();

    final comarquesAsync = ref.watch(comarquesDataProvider);
    final generalForecastAsync = ref.watch(generalForecastProvider);

    return RepaintBoundary(
      child: comarquesAsync.maybeWhen(
        data: (comarquesData) {
          return generalForecastAsync.maybeWhen(
            data: (forecasts) {
              if (forecasts.isEmpty) return const SizedBox.shrink();
              final todayForecast = forecasts.first;
              final activeAlerts =
                  todayForecast.alerts.where((a) => a.isCurrentlyActive).toList();
              if (activeAlerts.isEmpty) return const SizedBox.shrink();

              // Check if we can reuse cached polygons
              if (_cachedPolygons == null ||
                  _lastComarques != comarquesData ||
                  !_areAlertsEqual(_lastAlerts, activeAlerts)) {
                _lastComarques = comarquesData;
                _lastAlerts = activeAlerts;

                final Map<int, double> comarcaMaxDanger = {};
                for (final alert in activeAlerts) {
                  for (final aff in alert.affectations) {
                    if (aff.comarcaId > 0 && aff.dangerLevel > 0) {
                      final current = comarcaMaxDanger[aff.comarcaId] ?? 0.0;
                      if (aff.dangerLevel > current) {
                        comarcaMaxDanger[aff.comarcaId] = aff.dangerLevel;
                      }
                    }
                  }
                }

                if (comarcaMaxDanger.isEmpty) {
                  _cachedPolygons = const [];
                } else {
                  final polygons = <Polygon>[];
                  for (final feature in comarquesData.features) {
                    final cid = feature.comarcaId;
                    if (cid == null || !comarcaMaxDanger.containsKey(cid)) {
                      continue;
                    }
                    final danger = comarcaMaxDanger[cid]!;
                    final Color fillColor;
                    final Color borderColor;

                    if (danger >= 5) {
                      // Molt Alt (Red)
                      fillColor = const Color(0x44FF3B30);
                      borderColor = const Color(0xCCFF453A);
                    } else if (danger >= 3) {
                      // Alt (Orange)
                      fillColor = const Color(0x3FFF9500);
                      borderColor = const Color(0xCCFF9F0A);
                    } else {
                      // Moderat (Yellow)
                      fillColor = const Color(0x38FFCC00);
                      borderColor = const Color(0xCCFFD60A);
                    }

                    for (final ring in feature.rings) {
                      polygons.add(
                        Polygon(
                          points: ring.points,
                          color: fillColor,
                          borderColor: borderColor,
                          borderStrokeWidth: 1.8,
                        ),
                      );
                    }
                  }
                  _cachedPolygons = polygons;
                }
              }

              if (_cachedPolygons == null || _cachedPolygons!.isEmpty) {
                return const SizedBox.shrink();
              }

              return PolygonLayer(
                polygons: _cachedPolygons!,
                simplificationTolerance: 0.3,
              );
            },
            orElse: () => const SizedBox.shrink(),
          );
        },
        orElse: () => const SizedBox.shrink(),
      ),
    );
  }

  bool _areAlertsEqual(List<dynamic>? a, List<dynamic>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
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
    return RepaintBoundary(
      child: comarquesAsync.when(
        data: (data) => MarkerLayer(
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
        loading: () => const SizedBox.shrink(),
        error: (e, stack) => const SizedBox.shrink(),
      ),
    );
  }
}

class _LightningLayerWidget extends ConsumerStatefulWidget {
  const _LightningLayerWidget();

  @override
  ConsumerState<_LightningLayerWidget> createState() =>
      _LightningLayerWidgetState();
}

class _LightningLayerWidgetState extends ConsumerState<_LightningLayerWidget> {
  List<XddeLightningStrike>? _lastStrikes;
  List<CircleMarker>? _cachedCircles;
  final Set<String> _alertedStrikeKeys = {};

  void _checkProximityAlert(List<XddeLightningStrike> strikes) {
    final userPos = ref.read(userPositionStreamProvider).value;
    if (userPos == null) return;
    final userCoord = LatLng(userPos.latitude, userPos.longitude);
    final now = DateTime.now();

    for (final s in strikes) {
      final ageMinutes = now.difference(s.dateTime).inMinutes;
      if (ageMinutes > 10) continue;
      final key =
          '${s.dateTime.millisecondsSinceEpoch}_${s.position.latitude}_${s.position.longitude}';
      if (_alertedStrikeKeys.contains(key)) continue;

      final distKm = s.distanceKmTo(userCoord);
      if (distKm <= 15.0) {
        _alertedStrikeKeys.add(key);
        HapticFeedback.lightImpact();
        break; // Emit max 1 tactile alert per polling tick
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final showLightningLive = ref.watch(
      layerSettingsProvider.select((s) => s.showLightningLive),
    );
    final radarMode = ref.watch(
      layerSettingsProvider.select((s) => s.radarMode),
    );

    // Visible if explicitly toggled on OR if Radar + Llamps mode is active
    if (!showLightningLive && radarMode != RadarMode.radarLightning) {
      return const SizedBox.shrink();
    }

    final lightningAsync = ref.watch(realtimeLightningProvider);

    return RepaintBoundary(
      child: lightningAsync.maybeWhen(
        data: (strikes) {
          if (strikes.isEmpty) return const SizedBox.shrink();

          if (_cachedCircles == null || _lastStrikes != strikes) {
            _checkProximityAlert(strikes);
            _lastStrikes = strikes;
            final now = DateTime.now();
            final circles = <CircleMarker>[];

            for (final s in strikes) {
              final ageMinutes = now.difference(s.dateTime).inMinutes;
              // Omit strikes older than 60 minutes
              if (ageMinutes > 60) continue;

              final Color color;
              final Color borderColor;
              final double radius;

              if (ageMinutes < 10) {
                // < 10 min: Radiant electric yellow with white specular rim
                color = const Color(0xE6FFEB3B);
                borderColor = const Color(0xFFFFFFFF);
                radius = 6.0;
              } else if (ageMinutes < 30) {
                // 10-30 min: Refractive amber/orange
                color = const Color(0xCCFF9800);
                borderColor = const Color(0xB3FFFFFF);
                radius = 5.0;
              } else {
                // 30-60 min: Attenuated red
                color = const Color(0x99E53935);
                borderColor = const Color(0x66FFFFFF);
                radius = 4.0;
              }

              circles.add(
                CircleMarker(
                  point: s.position,
                  radius: radius,
                  color: color,
                  borderColor: borderColor,
                  borderStrokeWidth: 1.5,
                ),
              );
            }
            _cachedCircles = circles;
          }

          if (_cachedCircles == null || _cachedCircles!.isEmpty) {
            return const SizedBox.shrink();
          }

          return CircleLayer(circles: _cachedCircles!);
        },
        orElse: () => const SizedBox.shrink(),
      ),
    );
  }
}

class _XemaStationsLayerWidget extends ConsumerWidget {
  final double currentZoom;
  const _XemaStationsLayerWidget({this.currentZoom = 10.0});

  Color _getTemperatureColor(double temp) {
    if (temp <= 0) return const Color(0xFF6C5CE7); // Below 0°C: Violet/Purple
    if (temp < 10) return const Color(0xFF0984E3); // Cold: Crisp Blue
    if (temp < 18) return const Color(0xFF00B894); // Mild/Pleasant: Emerald Green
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
        // GPU Level of Detail: render ~180 stations as lightweight crystal dots in a single Canvas draw call
        if (currentZoom < 9.5) {
          final circles = stations.map((st) {
            final temp = st.currentTemperature;
            final color = temp != null
                ? _getTemperatureColor(temp)
                : const Color(0xFF007AFF);
            return CircleMarker(
              point: st.coordinates,
              radius: 4.5,
              color: color.withValues(alpha: 0.92),
              borderColor: Colors.white.withValues(alpha: 0.85),
              borderStrokeWidth: 1.0,
            );
          }).toList(growable: false);

          return CircleLayer(circles: circles);
        }

        return MarkerLayer(
          markers: stations.map((st) {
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
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  precipNotifier.loadForStation(st);
                },
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: LinearGradient(
                      colors: [
                        badgeColor.withValues(alpha: 0.95),
                        badgeColor.withValues(alpha: 0.78),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.85),
                      width: 1.0,
                    ),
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
                  child: Center(
                    child: Text(
                      tempStr,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: Colors.white,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (e, stack) => const SizedBox.shrink(),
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

        return Stack(
          children: [
            CircleLayer(
              circles: [
                CircleMarker(
                  point: userPoint,
                  radius: pos.accuracy,
                  useRadiusInMeter: true,
                  color: const Color(0x1A0084FF),
                  borderColor: const Color(0x660084FF),
                  borderStrokeWidth: 1,
                ),
              ],
            ),
            MarkerLayer(
              markers: [
                Marker(
                  point: userPoint,
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  child: _UserLocationMarkerWidget(heading: heading),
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

/// Display all favorites on the map with very little yellow dots.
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
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          precipNotifier.calculateForPoint(
            LatLng(fav.latitude, fav.longitude),
            locationName: fav.name,
          );
        },
        child: Center(
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: const Color(0xFFF5A623), // Distinct warm yellow
              shape: BoxShape.circle,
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
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.lightImpact();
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

  const _LiquidCrystalMapPin({
    required this.name,
    this.isFavorite = false,
  });

  @override
  State<_LiquidCrystalMapPin> createState() => _LiquidCrystalMapPinState();
}

class _LiquidCrystalMapPinState extends State<_LiquidCrystalMapPin>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseScale;
  late final Animation<double> _pulseOpacity;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    _pulseScale = Tween<double>(begin: 1.0, end: 1.7).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOutCubic),
    );
    _pulseOpacity = Tween<double>(begin: 0.65, end: 0.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor =
        widget.isFavorite ? const Color(0xFFF5A623) : const Color(0xFF007AFF);
    final secondaryColor =
        widget.isFavorite ? const Color(0xFFE65100) : const Color(0xFF0051B3);

    return SizedBox(
      width: 44,
      height: 52,
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          // 1. Pulsing radar target ground halo
          Positioned(
            bottom: 0,
            child: AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                return Transform.scale(
                  scale: _pulseScale.value,
                  child: Opacity(
                    opacity: _pulseOpacity.value,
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
                );
              },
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
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
          ),

          // 3. Liquid Crystal Drop Pin Body
          Positioned(
            bottom: 5,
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
        ],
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
      RadarMode.accumRain => frame.accumRainTileUrlTemplate,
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
    final isPlaying = ref.watch(
      timelineProvider.select((s) => s.isPlaying),
    );
    final frames = ref.watch(
      timelineProvider.select((s) => s.frames),
    );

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
      final currentActiveTemplate =
          _activeSlotIsB ? _slotBTemplate : _slotATemplate;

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
              if (_slotATemplate != null)
                TileLayer(
                  key: ValueKey('radar_slotA_$_slotATemplate'),
                  urlTemplate: _slotATemplate!,
                  tileDisplay: const TileDisplay.instantaneous(),
                  keepBuffer: 3,
                  panBuffer: 1,
                  tileBuilder: (context, tileWidget, tile) {
                    final clamped = opacityA.clamp(0.0, 1.0);
                    if (clamped >= 1.0) return tileWidget;
                    return ColorFiltered(
                      colorFilter: ColorFilter.mode(
                        Colors.white.withValues(alpha: clamped),
                        BlendMode.modulate,
                      ),
                      child: tileWidget,
                    );
                  },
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

              // Slot B: Permanent mounted TileLayer with instantaneous tile rendering
              if (_slotBTemplate != null)
                TileLayer(
                  key: ValueKey('radar_slotB_$_slotBTemplate'),
                  urlTemplate: _slotBTemplate!,
                  tileDisplay: const TileDisplay.instantaneous(),
                  keepBuffer: 3,
                  panBuffer: 1,
                  tileBuilder: (context, tileWidget, tile) {
                    final clamped = opacityB.clamp(0.0, 1.0);
                    if (clamped >= 1.0) return tileWidget;
                    return ColorFiltered(
                      colorFilter: ColorFilter.mode(
                        Colors.white.withValues(alpha: clamped),
                        BlendMode.modulate,
                      ),
                      child: tileWidget,
                    );
                  },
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
    final isPlaying = ref.watch(
      timelineProvider.select((s) => s.isPlaying),
    );
    final frames = ref.watch(
      timelineProvider.select((s) => s.frames),
    );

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
      final currentActiveIsoTime =
          _activeSlotIsB ? _slotBIsoTime : _slotAIsoTime;

      if (targetIsoTime != currentActiveIsoTime) {
        final stepDelta = (_lastFrameIndex - currentIndex).abs();
        _lastFrameIndex = currentIndex;

        if (isPlaying) {
          _fadeController.duration =
              const Duration(milliseconds: AppConstants.animationSpeedMs);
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

          return Stack(
            children: [
              bottomWidget,
              topWidget,
            ],
          );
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
      tileBuilder: (context, tileWidget, tile) {
        Widget child = tileWidget;
        if (cloudsOnly) {
          child = ColorFiltered(
            colorFilter: const ColorFilter.mode(
              Colors.black,
              BlendMode.screen,
            ),
            child: child,
          );
        }
        if (clampedOpacity < 1.0) {
          child = ColorFiltered(
            colorFilter: ColorFilter.mode(
              Colors.white.withValues(alpha: clampedOpacity),
              BlendMode.modulate,
            ),
            child: child,
          );
        }
        return child;
      },
      tileProvider: CachedTileProvider(sourceKey: 'eumetsat'),
      tileDisplay: const TileDisplay.instantaneous(),
      keepBuffer: 3,
      panBuffer: 1,
      minNativeZoom: 4,
      maxNativeZoom: 8,
      maxZoom: 18,
      errorImage: MemoryImage(kTransparentTileBytes),
      errorTileCallback: (tile, error, stackTrace) {},
      userAgentPackageName: 'cat.radarcat.app',
    );

    return tileLayer;
  }
}

class _UserLocationMarkerWidget extends StatelessWidget {
  final double? heading;

  const _UserLocationMarkerWidget({this.heading});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Direction indicator arrow (if heading is available)
          if (heading != null)
            Transform.rotate(
              angle: heading! * math.pi / 180.0,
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
