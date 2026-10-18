import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../data/datasources/database/app_database.dart';
import '../providers/layers_providers.dart';
import '../providers/location_providers.dart';
import '../providers/precipitation_providers.dart';
import '../providers/radar_providers.dart';
import '../widgets/cupertino_glass.dart';
import '../widgets/layer_control_panel.dart';
import '../widgets/legend_widget.dart';
import '../widgets/radar_map_view.dart';
import '../widgets/search_bar_widget.dart';
import '../widgets/cupertino_more_menu.dart';
import '../widgets/timeline_slider.dart';
import 'favorites_screen.dart';
import 'general_forecast_screen.dart';
import 'municipal_forecast_screen.dart';
import 'social_media_screen.dart';

class RadarScreen extends ConsumerStatefulWidget {
  const RadarScreen({super.key});

  @override
  ConsumerState<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends ConsumerState<RadarScreen> {
  late final MapController _mapController;
  bool _isLayerPanelOpen = false;
  bool _isLandscapeSearchOpen = false;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _showLayerOptions() {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final isWide = MediaQuery.of(context).size.width >= 720;
    if (isLandscape || isWide) {
      setState(() => _isLayerPanelOpen = !_isLayerPanelOpen);
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      enableDrag: false,
      useSafeArea: true,
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.78,
          minChildSize: 0.35,
          maxChildSize: 0.90,
          snap: true,
          snapSizes: const [0.78],
          builder: (context, scrollController) {
            return LayerControlPanel(
              scrollController: scrollController,
              onClose: () => Navigator.of(context).pop(),
            );
          },
        );
      },
    );
  }

  void _showNotice(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xF218202A),
        content: Text(
          msg,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Colors.white24, width: 0.8),
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _centerOnUserLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showNotice('El servei de localització (GPS) està desactivat.');
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _showNotice("Permís d'ubicació denegat.");
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _showNotice(
          "El permís d'ubicació està blocat als ajustos del dispositiu.",
        );
        return;
      }

      // Permission granted: activate location layer & invalidate provider
      ref.read(layerSettingsProvider.notifier).setShowLocation(true);
      ref.invalidate(locationPermissionProvider);

      // Fast jump to last known location if available
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null && mounted) {
        _mapController.move(
          LatLng(lastKnown.latitude, lastKnown.longitude),
          13.0,
        );
      }

      // Accurate current GPS fix
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      if (mounted) {
        _mapController.move(LatLng(pos.latitude, pos.longitude), 13.0);
      }
    } catch (_) {
      _showNotice("No s'ha pogut obtenir la ubicació actual.");
    }
  }

  Future<void> _openFavorites() async {
    final selectedFav = await Navigator.of(context).push<FavoriteLocation?>(
      LiquidPageRoute(builder: (_) => const FavoritesScreen()),
    );

    if (selectedFav != null && mounted) {
      final point = LatLng(selectedFav.latitude, selectedFav.longitude);
      _mapController.move(point, 13.0);
      ref
          .read(pointPrecipitationProvider.notifier)
          .calculateForPoint(point, locationName: selectedFav.name);
    }
  }

  Future<void> _openSocialMedia() async {
    await Navigator.of(context).push(
      LiquidPageRoute(builder: (_) => const SocialMediaScreen()),
    );
  }

  void _openGeneralForecast() {
    Navigator.of(context).push(
      LiquidPageRoute(builder: (_) => const GeneralForecastScreen()),
    );
  }

  void _openMunicipalForecast() {
    final precip = ref.read(pointPrecipitationProvider);
    final userPos = ref.read(userPositionStreamProvider).value;
    final targetLat = precip.tappedPoint?.latitude ?? userPos?.latitude;
    final targetLon = precip.tappedPoint?.longitude ?? userPos?.longitude;
    final targetName = precip.tappedPoint != null ? precip.locationName : null;

    Navigator.of(context).push(
      LiquidPageRoute(
        builder: (_) => MunicipalForecastScreen(
          lat: targetLat,
          lon: targetLon,
          municipalityName: targetName,
        ),
      ),
    );
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final timelineState = ref.read(timelineProvider);
    final timelineNotifier = ref.read(timelineProvider.notifier);

    if (event.logicalKey == LogicalKeyboardKey.space) {
      timelineNotifier.togglePlay();
      return KeyEventResult.handled;
    } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      if (timelineState.currentIndex > 0) {
        if (timelineState.isPlaying) timelineNotifier.togglePlay(false);
        timelineNotifier.setIndex(timelineState.currentIndex - 1);
      }
      return KeyEventResult.handled;
    } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      if (timelineState.currentIndex < timelineState.frames.length - 1) {
        if (timelineState.isPlaying) timelineNotifier.togglePlay(false);
        timelineNotifier.setIndex(timelineState.currentIndex + 1);
      }
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final isWide = MediaQuery.of(context).size.width >= 720;
    final useLateralLayout = isLandscape || isWide;
    final showLegend = ref.watch(
      layerSettingsProvider.select((s) => s.showLegend),
    );

    return Focus(
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            // 1. Full Screen Map
            Positioned.fill(child: RadarMapView(mapController: _mapController)),

            // 2. Landscape / Horizontal Lateral Bar
            if (useLateralLayout) ...[
              // Left Lateral Bar (Navigation & Controls Rail)
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.only(left: 14, top: 12, bottom: 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: CupertinoGlassContainer(
                      width: 66,
                      borderRadius: 22,
                      blurSigma: 12,
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                        horizontal: 8,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Search expander button
                          CupertinoGlassIconButton(
                            icon: CupertinoIcons.search,
                            tooltip: 'Cerca municipis',
                            isActive: _isLandscapeSearchOpen,
                            onPressed: () => setState(
                              () => _isLandscapeSearchOpen =
                                  !_isLandscapeSearchOpen,
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Location button
                          CupertinoGlassIconButton(
                            icon: CupertinoIcons.location_fill,
                            tooltip: 'La meva ubicació',
                            onPressed: _centerOnUserLocation,
                          ),
                          const SizedBox(height: 12),

                          // Favorites button
                          CupertinoGlassIconButton(
                            icon: CupertinoIcons.star_fill,
                            tooltip: 'Punts Preferits',
                            onPressed: _openFavorites,
                          ),
                          const SizedBox(height: 12),

                          // Community & Social Media button
                          CupertinoGlassIconButton(
                            icon: CupertinoIcons.paperplane_fill,
                            tooltip: 'Comunitat & Xarxes',
                            onPressed: _openSocialMedia,
                          ),
                          const SizedBox(height: 12),

                          // General Forecast button
                          CupertinoGlassIconButton(
                            icon: CupertinoIcons.map_fill,
                            tooltip: 'Predicció General',
                            onPressed: _openGeneralForecast,
                          ),
                          const SizedBox(height: 12),

                          // Municipal Forecast button
                          CupertinoGlassIconButton(
                            icon: CupertinoIcons.building_2_fill,
                            tooltip: 'Predicció Municipal',
                            onPressed: _openMunicipalForecast,
                          ),
                          const SizedBox(height: 12),

                          // Layers button
                          CupertinoGlassIconButton(
                            icon: CupertinoIcons.layers_alt_fill,
                            tooltip: 'Opcions del Mapa',
                            isActive: _isLayerPanelOpen,
                            onPressed: _showLayerOptions,
                          ),
                          const SizedBox(height: 12),

                          // Legend toggle button
                          CupertinoGlassIconButton(
                            icon: CupertinoIcons.chart_bar_alt_fill,
                            tooltip: 'Llegenda de colors',
                            isActive: showLegend,
                            onPressed: () => ref
                                .read(layerSettingsProvider.notifier)
                                .toggleLegend(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Search Bar overlay in landscape if toggled
              if (_isLandscapeSearchOpen)
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.only(
                      left: 92,
                      top: 12,
                      right: 380,
                    ),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: SearchBarWidget(mapController: _mapController),
                      ),
                    ),
                  ),
                ),

              // Right Docked Lateral Bar for Layer Control Panel
              if (_isLayerPanelOpen)
                Positioned(
                  top: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    child: LayerControlPanel(
                      isDocked: true,
                      onClose: () => setState(() => _isLayerPanelOpen = false),
                    ),
                  ),
                ),
            ] else ...[
              // Portrait Top Controls Bar: Search & Quick Buttons
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Search Bar (Strictly Catalonia Cities)
                      Expanded(
                        child: SearchBarWidget(mapController: _mapController),
                      ),
                      const SizedBox(width: 8),

                      // User Location Center Button
                      CupertinoGlassIconButton(
                        icon: CupertinoIcons.location_fill,
                        tooltip: 'La meva ubicació',
                        size: 48,
                        onPressed: _centerOnUserLocation,
                      ),
                      const SizedBox(width: 8),

                      // Menu / Layers Button
                      CupertinoGlassIconButton(
                        icon: CupertinoIcons.layers_alt_fill,
                        tooltip: 'Opcions del Mapa',
                        size: 48,
                        onPressed: _showLayerOptions,
                      ),
                      const SizedBox(width: 8),

                      // More Options Menu / Speed Dial (Favorites, Social Media & Forecasts)
                      CupertinoLiquidSpeedDial(
                        onOpenFavorites: _openFavorites,
                        onOpenSocialMedia: _openSocialMedia,
                        onOpenGeneralForecast: _openGeneralForecast,
                        onOpenMunicipalForecast: _openMunicipalForecast,
                      ),
                    ],
                  ),
                ),
              ),
            ],

            // 3. Floating Legend on the left below top bar
            SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: useLateralLayout ? 92 : 14,
                  top: useLateralLayout ? 14 : 70,
                ),
                child: const Align(
                  alignment: Alignment.topLeft,
                  child: LegendWidget(),
                ),
              ),
            ),

            // 4. Bottom Control Dock (Timeline Player & Station Details Morph Sheet)
            Positioned.fill(
              child: TimelineSlider(
                useLateralLayout: useLateralLayout,
                isLayerPanelOpen: _isLayerPanelOpen,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
