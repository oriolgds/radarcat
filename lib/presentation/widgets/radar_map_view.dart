import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../core/constants/app_constants.dart';
import '../../data/datasources/cached_tile_provider.dart';
import '../../data/datasources/database/app_database.dart';
import '../../data/datasources/meteocat_tile_provider.dart';
import '../../domain/entities/app_entities.dart';
import '../providers/favorites_providers.dart';
import '../providers/layers_providers.dart';
import '../providers/location_providers.dart';
import '../providers/precipitation_providers.dart';
import '../providers/radar_providers.dart';
import '../providers/search_providers.dart';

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
    final settings = ref.watch(layerSettingsProvider);
    final comarquesAsync = ref.watch(comarquesDataProvider);
    final searchState = ref.watch(searchProvider);
    final searchNotifier = ref.read(searchProvider.notifier);
    final userPosAsync = ref.watch(userPositionStreamProvider);
    final compassHeadingAsync = ref.watch(compassHeadingStreamProvider);
    final precipNotifier = ref.read(pointPrecipitationProvider.notifier);
    final favoritesAsync = ref.watch(favoritesStreamProvider);
    final favoritesController = ref.read(favoritesControllerProvider);

    // Only load heavy municipis polygons if user enabled them in settings
    final municipisAsync =
        (settings.showMunicipis && settings.municipisOpacity > 0.01)
        ? ref.watch(municipisDataProvider)
        : null;

    final showComarquesLabels =
        settings.textOpacity > 0.01 &&
        _currentZoom >= AppConstants.comarquesLabelMinZoom;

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
        },
        onTap: (tapPosition, point) {
          precipNotifier.calculateForPoint(point);
        },
      ),
      children: [
        // 1. Basemap Layer (with persistent disk & memory tile cache)
        RepaintBoundary(child: _buildBasemapLayer(settings.basemap)),

        // 2. EUMETSAT Satellite Layer (WMS)
        if (settings.satelliteEnabled)
          _SatelliteLayerWidget(settings: settings),

        // 3. High-Performance Radar Layer
        _RadarAnimationLayer(settings: settings),

        // 4. ICGC Municipis Polygons (lazy-loaded only when enabled)
        if (municipisAsync != null)
          RepaintBoundary(
            child: municipisAsync.when(
              data: (data) => PolygonLayer(
                polygons: data.features.expand((f) {
                  return f.rings.map(
                    (r) => Polygon(
                      points: r.points,
                      color: Colors.transparent,
                      borderColor: Color.fromRGBO(
                        100,
                        100,
                        100,
                        settings.municipisOpacity,
                      ),
                      borderStrokeWidth: 0.8,
                    ),
                  );
                }).toList(),
              ),
              loading: () => const SizedBox.shrink(),
              error: (e, stack) => const SizedBox.shrink(),
            ),
          ),

        // 5. ICGC Comarques Polygons
        if (settings.comarquesOpacity > 0.01)
          RepaintBoundary(
            child: comarquesAsync.when(
              data: (data) => PolygonLayer(
                polygons: data.features.expand((f) {
                  return f.rings.map(
                    (r) => Polygon(
                      points: r.points,
                      color: Colors.transparent,
                      borderColor: Color.fromRGBO(
                        34,
                        34,
                        34,
                        settings.comarquesOpacity,
                      ),
                      borderStrokeWidth: 1.5,
                    ),
                  );
                }).toList(),
              ),
              loading: () => const SizedBox.shrink(),
              error: (e, stack) => const SizedBox.shrink(),
            ),
          ),

        // 6. Comarques Centroid Text Labels (only shown when zoomed in)
        if (showComarquesLabels)
          comarquesAsync.when(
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
                          fontSize: settings.textSize,
                          fontWeight: FontWeight.w700,
                          color: Color.fromRGBO(
                            20,
                            20,
                            20,
                            settings.textOpacity,
                          ),
                          shadows: [
                            Shadow(
                              color: Color.fromRGBO(
                                255,
                                255,
                                255,
                                settings.textOpacity * 0.9,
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

        // 7. Favorite Saved Points Markers (Drift database)
        favoritesAsync.when(
          data: (favorites) => MarkerLayer(
            markers: favorites
                .map((fav) => _buildFavoriteMarker(fav, precipNotifier))
                .toList(),
          ),
          loading: () => const SizedBox.shrink(),
          error: (e, stack) => const SizedBox.shrink(),
        ),

        // 8. Search Markers (Temporary and Pinned)
        MarkerLayer(
          markers: [
            ...searchState.pinnedMarkers.map(
              (marker) => _buildSearchMarker(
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
                location: searchState.tempMarker!,
                notifier: searchNotifier,
                favorites: favoritesAsync.value ?? const [],
                favoritesController: favoritesController,
                precipNotifier: precipNotifier,
              ),
          ],
        ),

        // 9. User GPS Location & Compass Cone
        if (settings.showLocation)
          userPosAsync.when(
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
          ),
      ],
    );
  }

  Widget _buildBasemapLayer(BasemapType basemap) {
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
  Marker _buildSearchMarker({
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
      width: 240,
      height: 114,
      alignment: Alignment.bottomCenter,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              decoration: BoxDecoration(
                color: const Color(0x99161D26),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isFav ? const Color(0xCCF5A623) : Colors.white.withValues(alpha: 0.18),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Top row: Location name + Favorite toggle + Close button
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              size: 16,
                              color: Color(0xFF0084FF),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                location.shortName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 4),
                            // Favorite star button (replaces old "fix/pin" button)
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () async {
                                final added = await favoritesController
                                    .toggleFavorite(
                                      name: location.shortName,
                                      displayName: location.displayName,
                                      latitude: location.lat,
                                      longitude: location.lon,
                                    );
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      backgroundColor: const Color(0xF21E2530),
                                      content: Text(
                                        added
                                            ? 'Afegit "${location.shortName}" als preferits'
                                            : 'Eliminat "${location.shortName}" dels preferits',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      duration: const Duration(seconds: 2),
                                      behavior: SnackBarBehavior.floating,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        side: const BorderSide(
                                          color: Colors.white24,
                                          width: 0.8,
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  isFav
                                      ? Icons.star_rounded
                                      : Icons.star_border_rounded,
                                  size: 22,
                                  color: isFav
                                      ? const Color(0xFFF5A623)
                                      : Colors.white60,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            // Dismiss / remove search marker
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => notifier.removeMarker(location),
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 19,
                                  color: Colors.white54,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        // Option to open details modal ("Veure detalls")
                        Material(
                          color: const Color(0x1FFFFFFF),
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              precipNotifier.calculateForPoint(
                                LatLng(location.lat, location.lon),
                                locationName: location.shortName,
                              );
                            },
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6.5,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.water_drop_rounded,
                                        size: 14,
                                        color: Color(0xFF0084FF),
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'Veure detalls',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Icon(
                                    Icons.arrow_forward_ios_rounded,
                                    size: 11,
                                    color: Colors.white60,
                                  ),
                                ],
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
            const SizedBox(height: 4),
            // Pin dot pointing to exact location
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: isFav
                    ? const Color(0xFFF5A623)
                    : const Color(0xFF0084FF),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black45,
                    blurRadius: 4,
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

/// Dedicated, isolated widget for the animated radar layer.
/// Only rebuilds when current frame or radar settings change, preventing full map redraws!
class _RadarAnimationLayer extends ConsumerWidget {
  final LayerSettings settings;

  const _RadarAnimationLayer({required this.settings});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentFrame = ref.watch(
      timelineProvider.select((s) => s.currentFrame),
    );
    if (currentFrame == null) return const SizedBox.shrink();

    final isSnow = settings.radarMode == RadarMode.snow;
    final template = isSnow
        ? currentFrame.snowTileUrlTemplate
        : currentFrame.rainTileUrlTemplate;

    return RepaintBoundary(
      child: Opacity(
        opacity: settings.radarOpacity,
        child: TileLayer(
          key: ValueKey(template),
          urlTemplate: template,
          tileProvider: MeteocatTileProvider(
            headers: {'User-Agent': 'RadarCAT-Flutter/1.0'},
          ),
          minNativeZoom: AppConstants.radarNativeZoom,
          maxNativeZoom: AppConstants.radarNativeZoom,
          maxZoom: 18,
          errorImage: MemoryImage(kTransparentTileBytes),
          errorTileCallback: (tile, error, stackTrace) {},
          userAgentPackageName: 'cat.radarcat.app',
        ),
      ),
    );
  }
}

class _SatelliteLayerWidget extends ConsumerWidget {
  final LayerSettings settings;

  const _SatelliteLayerWidget({required this.settings});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentFrame = ref.watch(
      timelineProvider.select((s) => s.currentFrame),
    );
    if (currentFrame == null || currentFrame.isPrediction) return const SizedBox.shrink();

    return RepaintBoundary(
      child: Opacity(
        opacity: settings.satelliteOpacity,
        child: TileLayer(
          wmsOptions: WMSTileLayerOptions(
            baseUrl: 'https://view.eumetsat.int/geoserver/wms?',
            layers: const [AppConstants.eumetsatLayer],
            format: 'image/png',
            version: '1.3.0',
            transparent: true,
            otherParameters: {'time': currentFrame.eumetsatIsoTime},
          ),
          tileBuilder: settings.cloudsOnly
              ? (context, tileWidget, tile) {
                  return ColorFiltered(
                    colorFilter: const ColorFilter.mode(
                      Colors.black,
                      BlendMode.screen,
                    ),
                    child: tileWidget,
                  );
                }
              : null,
          userAgentPackageName: 'cat.radarcat.app',
        ),
      ),
    );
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
