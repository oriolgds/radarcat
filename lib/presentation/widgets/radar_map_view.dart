import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import '../../core/constants/app_constants.dart';
import '../../data/datasources/meteocat_tile_provider.dart';
import '../../domain/entities/app_entities.dart';
import '../providers/layers_providers.dart';
import '../providers/location_providers.dart';
import '../providers/precipitation_providers.dart';
import '../providers/radar_providers.dart';
import '../providers/search_providers.dart';

class RadarMapView extends ConsumerWidget {
  final MapController mapController;

  const RadarMapView({super.key, required this.mapController});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(layerSettingsProvider);
    final timelineState = ref.watch(timelineProvider);
    final comarquesAsync = ref.watch(comarquesDataProvider);
    final municipisAsync = ref.watch(municipisDataProvider);
    final searchState = ref.watch(searchProvider);
    final searchNotifier = ref.read(searchProvider.notifier);
    final userPosAsync = ref.watch(userPositionStreamProvider);
    final compassHeadingAsync = ref.watch(compassHeadingStreamProvider);
    final precipNotifier = ref.read(pointPrecipitationProvider.notifier);

    final currentFrame = timelineState.currentFrame;

    return FlutterMap(
      mapController: mapController,
      options: MapOptions(
        initialCenter: AppConstants.catalunyaCenter,
        initialZoom: AppConstants.defaultZoom,
        minZoom: AppConstants.minZoom,
        maxZoom: AppConstants.maxZoom,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onTap: (tapPosition, point) {
          precipNotifier.calculateForPoint(point);
        },
      ),
      children: [
        // 1. Basemap Layer
        _buildBasemapLayer(settings.basemap),

        // 2. EUMETSAT Satellite Layer (WMS)
        if (settings.satelliteEnabled && currentFrame != null)
          _buildSatelliteLayer(settings, currentFrame.eumetsatIsoTime),

        // 3. Meteocat Radar TMS TileLayer stack (all frames pre-loaded; only the
        //    current frame is visible). Mirrors the HTML prototype's approach of
        //    creating one layer per timestamp with opacity:0, so tiles load in
        //    the background and animation is an instant opacity swap.
        if (timelineState.frames.isNotEmpty)
          _buildRadarLayerStack(settings, timelineState),

        // 4. ICGC Municipis Polygons
        if (settings.showMunicipis && settings.municipisOpacity > 0.01)
          municipisAsync.when(
            data: (data) => PolygonLayer(
              polygons: data.features.expand((f) {
                return f.rings.map(
                  (r) => Polygon(
                    points: r.points,
                    color: Colors.transparent,
                    borderColor: Color.fromRGBO(100, 100, 100, settings.municipisOpacity),
                    borderStrokeWidth: 0.8,
                  ),
                );
              }).toList(),
            ),
            loading: () => const SizedBox.shrink(),
            error: (e, stack) => const SizedBox.shrink(),
          ),

        // 5. ICGC Comarques Polygons
        if (settings.comarquesOpacity > 0.01)
          comarquesAsync.when(
            data: (data) => PolygonLayer(
              polygons: data.features.expand((f) {
                return f.rings.map(
                  (r) => Polygon(
                    points: r.points,
                    color: Colors.transparent,
                    borderColor: Color.fromRGBO(34, 34, 34, settings.comarquesOpacity),
                    borderStrokeWidth: 1.5,
                  ),
                );
              }).toList(),
            ),
            loading: () => const SizedBox.shrink(),
            error: (e, stack) => const SizedBox.shrink(),
          ),

        // 6. Comarques Centroid Text Labels
        if (settings.textOpacity > 0.01)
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
                          color: Color.fromRGBO(20, 20, 20, settings.textOpacity),
                          shadows: [
                            Shadow(
                              color: Color.fromRGBO(255, 255, 255, settings.textOpacity * 0.9),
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

        // 7. Search Markers (Pinned and Temporary)
        MarkerLayer(
          markers: [
            ...searchState.pinnedMarkers.map(
              (marker) => _buildSearchMarker(marker, searchNotifier),
            ),
            if (searchState.tempMarker != null)
              _buildSearchMarker(searchState.tempMarker!, searchNotifier),
          ],
        ),

        // 8. User GPS Location & Compass Cone
        if (settings.showLocation)
          userPosAsync.when(
            data: (pos) {
              if (pos == null) return const SizedBox.shrink();
              final userPoint = LatLng(pos.latitude, pos.longitude);
              final heading = compassHeadingAsync.valueOrNull ?? pos.heading;

              return Stack(
                children: [
                  // Accuracy Circle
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

                  // Location Dot & Orientation Cone
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: userPoint,
                        width: 70,
                        height: 70,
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
          retinaMode: true,
          maxZoom: 20,
          userAgentPackageName: 'cat.radarcat.app',
        );
      case BasemapType.osm:
        return TileLayer(
          urlTemplate: AppConstants.osmUrl,
          subdomains: AppConstants.osmSubdomains,
          maxZoom: 19,
          userAgentPackageName: 'cat.radarcat.app',
        );
      case BasemapType.google:
        return TileLayer(
          urlTemplate: AppConstants.googleMapsUrl,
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
          maxZoom: 16,
          userAgentPackageName: 'cat.radarcat.app',
        );
    }
  }

  Widget _buildSatelliteLayer(LayerSettings settings, String isoTime) {
    return Opacity(
      opacity: settings.satelliteOpacity,
      child: TileLayer(
        wmsOptions: WMSTileLayerOptions(
          baseUrl: 'https://view.eumetsat.int/geoserver/wms?',
          layers: const [AppConstants.eumetsatLayer],
          format: 'image/png',
          version: '1.3.0',
          transparent: true,
          otherParameters: {'time': isoTime},
        ),
        tileBuilder: settings.cloudsOnly
            ? (context, tileWidget, tile) {
                // "Només núvols": Screen blend mode to filter out dark ground/sea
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
    );
  }

  Widget _buildRadarLayerStack(LayerSettings settings, TimelineState timelineState) {
    final isSnow = settings.radarMode == RadarMode.snow;
    return Stack(
      children: timelineState.frames.map((frame) {
        final isActive = frame == timelineState.currentFrame;
        final template = isSnow
            ? frame.snowTileUrlTemplate
            : frame.rainTileUrlTemplate;
        return Opacity(
          opacity: isActive ? settings.radarOpacity : 0.0,
          child: TileLayer(
            // Stable key: widget (and its tile cache) is never destroyed
            // during animation — only the opacity above changes.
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
        );
      }).toList(),
    );
  }

  Marker _buildSearchMarker(SearchLocation location, SearchNotifier notifier) {
    final isPinned = location.isPinned;
    final dotColor = isPinned ? const Color(0xFFF5A623) : const Color(0xFFE11D2E);

    return Marker(
      point: LatLng(location.lat, location.lon),
      width: 140,
      height: 60,
      alignment: Alignment.topCenter,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xEB1E242B),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: dotColor, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    location.shortName,
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: () => notifier.togglePinMarker(location),
                  child: Icon(
                    isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                    size: 13,
                    color: isPinned ? const Color(0xFFF5A623) : Colors.white70,
                  ),
                ),
                const SizedBox(width: 2),
                GestureDetector(
                  onTap: () => notifier.removeMarker(location),
                  child: const Icon(
                    Icons.delete_outline_rounded,
                    size: 13,
                    color: Colors.redAccent,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: const [
                BoxShadow(color: Colors.black45, blurRadius: 4, offset: Offset(0, 2)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UserLocationMarkerWidget extends StatelessWidget {
  final double? heading;

  const _UserLocationMarkerWidget({this.heading});

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // Compass Orientation Cone
        if (heading != null)
          Transform.rotate(
            angle: heading! * math.pi / 180.0,
            child: CustomPaint(
              size: const Size(60, 60),
              painter: _CompassConePainter(),
            ),
          ),

        // Outer pulse circle
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0x330084FF),
            border: Border.all(color: const Color(0x660084FF), width: 1),
          ),
        ),

        // Inner solid location dot
        Container(
          width: 13,
          height: 13,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF0084FF),
            border: Border.all(color: Colors.white, width: 2.2),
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
    );
  }
}

class _CompassConePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0x800084FF),
          const Color(0x000084FF),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: size.width / 2));

    final path = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(
        Rect.fromCircle(center: center, radius: size.width / 2),
        -math.pi / 2 - 0.45,
        0.90,
        false,
      )
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CompassConePainter oldDelegate) => false;
}
