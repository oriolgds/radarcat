import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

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
  final GlobalKey<GlassContentAwareScopeState> _contentAwareKey =
      GlobalKey<GlassContentAwareScopeState>();
  StreamSubscription<MapEvent>? _mapEventSub;
  DateTime _lastSampleRequest = DateTime.fromMillisecondsSinceEpoch(0);
  bool _isLayerPanelOpen = false;
  bool _isLandscapeSearchOpen = false;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    // Drive content-aware chrome sampling from map pans/zooms (the map does
    // not emit scroll notifications). Throttled by the scope's own async
    // capture dedup plus a time gate.
    _mapEventSub = _mapController.mapEventStream.listen((event) {
      final now = DateTime.now();
      if (now.difference(_lastSampleRequest) <
          const Duration(milliseconds: 250)) {
        return;
      }
      _lastSampleRequest = now;
      _contentAwareKey.currentState?.requestSample();
    });
  }

  @override
  void dispose() {
    _mapEventSub?.cancel();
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

    // Modal Rule (contextual budgeting): while the glass sheet is open we
    // flag it so overlay chrome (legend) stops its own backdrop sampling,
    // focusing GPU power on the modal's refraction.
    //
    // enableDrag (default true): dragging the sheet chrome follows the
    // finger position and dismisses past the threshold, instead of a
    // fixed-speed slide-down.
    setState(() => _isLayerPanelOpen = true);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      useSafeArea: true,
      builder: (context) {
        // Tap-outside catcher: Flutter wraps the sheet content in an opaque
        // semantics node (and isScrollControlled gives it full-height tight
        // constraints), so the route's ModalBarrier never receives taps over
        // the sheet area. This catcher sits BEHIND the DraggableScrollableSheet
        // and dismisses when a tap lands outside the panel card.
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).pop(),
                child: const SizedBox.expand(),
              ),
            ),
            DraggableScrollableSheet(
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
            ),
          ],
        );
      },
    ).whenComplete(() {
      if (mounted) setState(() => _isLayerPanelOpen = false);
    });
  }

  void _showNotice(String msg) {
    if (!mounted) return;
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final isWide = MediaQuery.of(context).size.width >= 720;
    final useLateralLayout = isLandscape || isWide;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        content: Center(
          child: CupertinoGlassContainer(
            borderRadius: 20,
            blurSigma: 20,
            platformViewBackdrop: true,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  CupertinoIcons.info_circle_fill,
                  size: 18,
                  color: Color(0xFF60A5FA),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    msg,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        margin: EdgeInsets.only(
          bottom: useLateralLayout ? 94.0 : 185.0,
          left: useLateralLayout ? 80.0 : 20.0,
          right: 20.0,
        ),
        behavior: SnackBarBehavior.floating,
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
    await Navigator.of(context)
        .push(LiquidPageRoute(builder: (_) => const SocialMediaScreen()));
  }

  void _openGeneralForecast() {
    FocusScope.of(context).unfocus();
    Navigator.of(context)
        .push(LiquidPageRoute(builder: (_) => const GeneralForecastScreen()));
  }

  void _openMunicipalForecast() {
    FocusScope.of(context).unfocus();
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

    final secondaryAnimation = ModalRoute.of(context)?.secondaryAnimation;
    final isReducedMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    final screenContent = GlassContentAwareScope(
      key: _contentAwareKey,
      child: Focus(
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: Stack(
            children: [
              // 1. Full Screen Map (sampled content region for adaptive chrome)
              Positioned.fill(
                child: GlassContentAwareContent(
                  child: RadarMapView(mapController: _mapController),
                ),
              ),

              // 2. Landscape / Horizontal Lateral Bar
              if (useLateralLayout) ...[
                // Left Lateral Bar (Navigation & Controls Rail)
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.only(
                      left: 12,
                      top: 10,
                      bottom: 10,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: CupertinoGlassContainer(
                        width: 58,
                        borderRadius: 20,
                        blurSigma: 18,
                        platformViewBackdrop: true,
                        padding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 6,
                        ),
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.of(context).size.height - 24,
                        ),
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Search expander button
                              CupertinoGlassIconButton(
                                icon: CupertinoIcons.search,
                                tooltip: 'Cerca municipis',
                                size: 40,
                                iconSize: 20,
                                isActive: _isLandscapeSearchOpen,
                                onPressed: () => setState(
                                  () => _isLandscapeSearchOpen =
                                      !_isLandscapeSearchOpen,
                                ),
                              ),
                              const SizedBox(height: 6),

                              // Location button
                              CupertinoGlassIconButton(
                                icon: CupertinoIcons.location_fill,
                                tooltip: 'La meva ubicació',
                                size: 40,
                                iconSize: 20,
                                onPressed: _centerOnUserLocation,
                              ),
                              const SizedBox(height: 6),

                              // Favorites button
                              CupertinoGlassIconButton(
                                icon: CupertinoIcons.star_fill,
                                tooltip: 'Punts Preferits',
                                size: 40,
                                iconSize: 20,
                                onPressed: _openFavorites,
                              ),
                              const SizedBox(height: 6),

                              // Community & Social Media button
                              CupertinoGlassIconButton(
                                icon: CupertinoIcons.paperplane_fill,
                                tooltip: 'Comunitat & Xarxes',
                                size: 40,
                                iconSize: 20,
                                onPressed: _openSocialMedia,
                              ),
                              const SizedBox(height: 6),

                              // General Forecast button
                              CupertinoGlassIconButton(
                                icon: CupertinoIcons.map_fill,
                                tooltip: 'Predicció General',
                                size: 40,
                                iconSize: 20,
                                onPressed: _openGeneralForecast,
                              ),
                              const SizedBox(height: 6),

                              // Municipal Forecast button
                              CupertinoGlassIconButton(
                                icon: CupertinoIcons.cloud_sun_fill,
                                tooltip: 'Predicció Municipal',
                                size: 40,
                                iconSize: 20,
                                onPressed: _openMunicipalForecast,
                              ),
                              const SizedBox(height: 6),

                              // Layers button
                              CupertinoGlassIconButton(
                                icon: CupertinoIcons.layers_alt_fill,
                                tooltip: 'Opcions del Mapa',
                                size: 40,
                                iconSize: 20,
                                isActive: _isLayerPanelOpen,
                                onPressed: _showLayerOptions,
                              ),
                              const SizedBox(height: 6),

                              // Legend toggle button
                              CupertinoGlassIconButton(
                                icon: CupertinoIcons.chart_bar_alt_fill,
                                tooltip: 'Llegenda de colors',
                                size: 40,
                                iconSize: 20,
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
                ),

                // Search Bar overlay in landscape if toggled
                if (_isLandscapeSearchOpen)
                  SafeArea(
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: 80,
                        top: 12,
                        right: _isLayerPanelOpen ? 380 : 16,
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

                // Scrim behind the docked layer panel: tapping outside
                // dismisses it (matching the portrait modal's barrier).
                if (_isLayerPanelOpen)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          setState(() => _isLayerPanelOpen = false),
                      child: ColoredBox(
                        color: Colors.black.withValues(alpha: 0.45),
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
                        onClose: () =>
                            setState(() => _isLayerPanelOpen = false),
                      ),
                    ),
                  ),
              ] else ...[
                // Portrait Top Controls Bar: Search & Quick Buttons.
                // Content-aware chrome: glyphs flip with the brightness of the
                // map tiles beneath the glass (WCAG contrast vote).
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: GlassContentAwareBrightness(
                      builder: (context, chromeBrightness, darkAmount) {
                        final onSurface = chromeBrightness == Brightness.dark
                            ? Colors.white
                            : const Color(0xFF1B1B1D);
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Search Bar (Strictly Catalonia Cities)
                            Expanded(
                              child: SearchBarWidget(
                                mapController: _mapController,
                                contentBrightness: chromeBrightness,
                              ),
                            ),
                            const SizedBox(width: 8),

                            // User Location Center Button
                            CupertinoGlassIconButton(
                              icon: CupertinoIcons.location_fill,
                              tooltip: 'La meva ubicació',
                              size: 48,
                              iconColor: onSurface,
                              onPressed: _centerOnUserLocation,
                            ),
                            const SizedBox(width: 8),

                            // Menu / Layers Button
                            CupertinoGlassIconButton(
                              icon: CupertinoIcons.layers_alt_fill,
                              tooltip: 'Opcions del Mapa',
                              size: 48,
                              iconColor: onSurface,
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
                        );
                      },
                    ),
                  ),
                ),
              ],

              // 3. Floating Legend on the left below top bar
              if (!useLateralLayout || !_isLandscapeSearchOpen)
                SafeArea(
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: useLateralLayout ? 80 : 14,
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
      ),
    );

    if (secondaryAnimation == null || isReducedMotion) {
      return screenContent;
    }

    return AnimatedBuilder(
      animation: secondaryAnimation,
      child: RepaintBoundary(child: screenContent),
      builder: (context, child) {
        final raw = secondaryAnimation.value;
        if (raw == 0.0) return child!;
        final progress = secondaryAnimation.status == AnimationStatus.reverse
            ? const Cubic(0.16, 1.0, 0.3, 1.0).flipped.transform(raw)
            : const Cubic(0.16, 1.0, 0.3, 1.0).transform(raw);
        return FractionalTranslation(
          translation: Offset(-1.0 * progress, 0.0),
          child: Transform.scale(scale: 1.0 - (0.015 * progress), child: child),
        );
      },
    );
  }
}
