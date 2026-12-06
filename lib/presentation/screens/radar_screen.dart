import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' hide GlassToast;

import '../../core/theme/app_glass_theme.dart';
import '../../data/datasources/database/app_database.dart';
import '../../domain/entities/app_entities.dart';
import '../providers/layers_providers.dart';
import '../providers/location_providers.dart';
import '../providers/precipitation_providers.dart';
import '../providers/radar_providers.dart';
import '../providers/rain_alert_providers.dart';
import '../widgets/cupertino_glass.dart';
import '../widgets/radar_prediction_capsule_host.dart'
    show kForecastRouteName, kGeneralForecastRouteName;
import '../widgets/glass_feedback.dart';
import '../widgets/layer_control_panel.dart';
import '../widgets/legend_widget.dart';
import '../widgets/radar_map_view.dart';
import '../widgets/search_bar_widget.dart';
import '../widgets/cupertino_more_menu.dart';
import '../widgets/timeline_slider.dart';
import 'favorites_screen.dart';
import 'experimental_screen.dart';
import 'general_forecast_screen.dart';
import 'municipal_forecast_screen.dart';
import 'social_media_screen.dart';

class RadarScreen extends ConsumerStatefulWidget {
  const RadarScreen({super.key});

  @override
  ConsumerState<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends ConsumerState<RadarScreen>
    with SingleTickerProviderStateMixin {
  late final MapController _mapController;
  StreamSubscription<MapEvent>? _mapEventSub;

  /// Chrome brightness verdict derived from the active map content. The
  /// package's documented escape hatch for content that cannot be captured
  /// (live maps): instead of GPU-readback sampling the map every 500 ms, the
  /// verdict follows the selected basemap / satellite layer.
  final ValueNotifier<Brightness> _chromeBrightness =
      ValueNotifier<Brightness>(Brightness.light);
  bool _isLayerPanelOpen = false;
  bool _isLandscapeSearchOpen = false;
  bool _isLocating = false;
  double _lastSheetExtent = 0.78;

  // App-load reveal: one 900 ms controller driving the staged cascade of
  // plan §4.1 (map fade → chrome slide → legend scale → timeline rise).
  late final AnimationController _revealController;
  late final Animation<double> _mapReveal;
  late final Animation<double> _chromeReveal;
  late final Animation<double> _legendReveal;
  late final Animation<double> _timelineReveal;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    // User-driven gestures cancel any in-flight CameraFlyTo (plan §4.1
    // camera moves). Chrome brightness is driven by the basemap verdict, not
    // by map events (no per-pan GPU readbacks).
    _mapEventSub = _mapController.mapEventStream.listen((event) {
      if (event.source != MapEventSource.mapController) {
        CameraFlyTo.cancel();
      }
    });

    _revealController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _mapReveal = CurvedAnimation(
      parent: _revealController,
      curve: const Interval(0.0, 0.5, curve: AppGlassTheme.spring),
    );
    _chromeReveal = CurvedAnimation(
      parent: _revealController,
      curve: const Interval(120 / 900, 500 / 900, curve: AppGlassTheme.spring),
    );
    _legendReveal = CurvedAnimation(
      parent: _revealController,
      curve: const Interval(260 / 900, 560 / 900, curve: AppGlassTheme.spring),
    );
    _timelineReveal = CurvedAnimation(
      parent: _revealController,
      curve: const Interval(380 / 900, 1.0, curve: AppGlassTheme.spring),
    );

    // Reduced motion: the whole cascade lands instantly in its final state.
    if (WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations) {
      _revealController.value = 1.0;
    } else {
      _revealController.forward();
    }
  }

  @override
  void dispose() {
    _mapEventSub?.cancel();
    _chromeBrightness.dispose();
    _mapController.dispose();
    _revealController.dispose();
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
      // Apple spring presentation + standardized black 0.45 barrier
      // (plan §4.1 portrait sheet presentation; matches the landscape scrim).
      barrierColor: Colors.black.withValues(alpha: 0.45),
      sheetAnimationStyle: AnimationStyle(
        duration: const Duration(milliseconds: 380),
        reverseDuration: const Duration(milliseconds: 300),
        curve: AppGlassTheme.spring,
        reverseCurve: AppGlassTheme.spring.flipped,
      ),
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
            NotificationListener<DraggableScrollableNotification>(
              onNotification: (notification) {
                // Detent haptic when the sheet crosses its snap point
                // (haptic master table §5: sheet dock = selectionClick).
                const snapSize = 0.78;
                final crossed =
                    (notification.extent >= snapSize) !=
                    (_lastSheetExtent >= snapSize);
                if (crossed) AppGlassTheme.hapticSelect();
                _lastSheetExtent = notification.extent;
                return false;
              },
              child: DraggableScrollableSheet(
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
            ),
          ],
        );
      },
    ).whenComplete(() {
      if (mounted) setState(() => _isLayerPanelOpen = false);
    });
  }

  /// Crystal notice toast (GlassToast). Variants carry the haptic voice:
  /// warning → mediumImpact, error → heavyImpact (haptic master table §5).
  void _showNotice(
    String msg, {
    GlassToastVariant variant = GlassToastVariant.warning,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    if (!mounted) return;
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final isWide = MediaQuery.of(context).size.width >= 720;

    GlassToast.show(
      context,
      message: msg,
      variant: variant,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: const Duration(seconds: 3),
      bottomOffset: (isLandscape || isWide) ? 94.0 : 185.0,
    );
  }

  Future<void> _centerOnUserLocation() async {
    if (_isLocating) return;
    setState(() => _isLocating = true);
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
        // V10: never a dead end — offer the direct path to app settings.
        _showNotice(
          "El permís d'ubicació està blocat als ajustos del dispositiu.",
          actionLabel: 'Ajustos',
          onAction: () => Geolocator.openAppSettings(),
        );
        return;
      }

      // Permission granted: activate location layer & invalidate provider
      ref.read(layerSettingsProvider.notifier).setShowLocation(true);
      ref.invalidate(locationPermissionProvider);

      // Fast jump to last known location if available
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null && mounted) {
        CameraFlyTo.animate(
          mapController: _mapController,
          target: LatLng(lastKnown.latitude, lastKnown.longitude),
          zoom: 13.0,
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
        // Arrival at the fix speaks with a selection detent (plan §4.1
        // location lifecycle), then flies the camera there.
        AppGlassTheme.hapticSelect();
        CameraFlyTo.animate(
          mapController: _mapController,
          target: LatLng(pos.latitude, pos.longitude),
          zoom: 13.0,
        );
      }
    } catch (_) {
      _showNotice(
        "No s'ha pogut obtenir la ubicació actual.",
        variant: GlassToastVariant.error,
      );
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  Future<void> _openFavorites() async {
    final selectedFav = await Navigator.of(context).push<FavoriteLocation?>(
      LiquidPageRoute(builder: (_) => const FavoritesScreen()),
    );

    if (selectedFav != null && mounted) {
      final point = LatLng(selectedFav.latitude, selectedFav.longitude);
      CameraFlyTo.animate(
        mapController: _mapController,
        target: point,
        zoom: 13.0,
        onArrive: AppGlassTheme.hapticSelect,
      );
      ref
          .read(pointPrecipitationProvider.notifier)
          .calculateForPoint(point, locationName: selectedFav.name);
    }
  }

  void _openSocialMedia() {
    FocusScope.of(context).unfocus();
    Navigator.of(context)
        .push(LiquidPageRoute(builder: (_) => const SocialMediaScreen()));
  }

  Future<void> _openExperimental() async {
    FocusScope.of(context).unfocus();
    await Navigator.of(context)
        .push(LiquidPageRoute(builder: (_) => const ExperimentalScreen()));
    // Config may have changed (cadence, thresholds): refresh the status.
    if (mounted) {
      unawaited(ref.read(rainAlertStatusProvider.notifier).refresh());
    }
  }

  void _openGeneralForecast() {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      LiquidPageRoute(
        settings: const RouteSettings(name: kGeneralForecastRouteName),
        builder: (_) => const GeneralForecastScreen(),
      ),
    );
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
        settings: const RouteSettings(name: kForecastRouteName),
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
    // Key auto-repeat arrives as KeyRepeatEvent, already excluded above —
    // each press is honored exactly once.

    if (event.logicalKey == LogicalKeyboardKey.escape) {
      // Escape closes the layer panel or the landscape search, in that order.
      if (_isLayerPanelOpen) {
        setState(() => _isLayerPanelOpen = false);
        return KeyEventResult.handled;
      }
      if (_isLandscapeSearchOpen) {
        setState(() => _isLandscapeSearchOpen = false);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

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
    final basemap = ref.watch(
      layerSettingsProvider.select((s) => s.basemap),
    );
    final satelliteEnabled = ref.watch(
      layerSettingsProvider.select((s) => s.satelliteEnabled),
    );

    // Map-derived chrome verdict (see [_chromeBrightness]): imagery and dark
    // relief basemaps read dark, vector basemaps read light. Published
    // post-frame so listeners never run during build.
    final chromeVerdict =
        (satelliteEnabled || basemap == BasemapType.pnoa || basemap == BasemapType.hillshade)
            ? Brightness.dark
            : Brightness.light;
    if (_chromeBrightness.value != chromeVerdict) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _chromeBrightness.value = chromeVerdict;
      });
    }

    final secondaryAnimation = ModalRoute.of(context)?.secondaryAnimation;
    final isReducedMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    final screenContent = Focus(
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: Stack(
            children: [
              // 1. Full Screen Map (chrome brightness follows the basemap
              // verdict, no GPU content sampling)
              // Reveal stage 1: fade 0→1 over 0–450 ms (plan §4.1).
              Positioned.fill(
                child: FadeTransition(
                  opacity: _mapReveal,
                  child: RadarMapView(mapController: _mapController),
                ),
              ),

              // 2. Chrome cluster (lateral rail in wide layouts, top bar in
              // portrait). AnimatedSwitcher keyed on layout cross-fades the
              // clusters on rotation (280 ms, scale 0.97) instead of letting
              // them teleport; wrapped in the reveal slide stage (−16→0,
              // 120–500 ms, plan §4.1).
              AnimatedBuilder(
                animation: _chromeReveal,
                builder: (context, child) => Transform.translate(
                  offset: Offset(0, -16 * (1 - _chromeReveal.value)),
                  child: child,
                ),
                child: AnimatedSwitcher(
                  duration: isReducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 280),
                  switchInCurve: AppGlassTheme.spring,
                  switchOutCurve: AppGlassTheme.spring.flipped,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(
                        begin: 0.97,
                        end: 1.0,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  layoutBuilder: (currentChild, previousChildren) => Stack(
                    alignment: Alignment.topLeft,
                    children: [...previousChildren, ?currentChild],
                  ),
                  child: useLateralLayout
                      ? KeyedSubtree(
                          key: const ValueKey('chrome-lateral'),
                          child: SafeArea(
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
                                    maxHeight:
                                        MediaQuery.of(context).size.height - 24,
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

                                        // Location button (locating: 12 px arc
                                        // spinner; hapticSelect fires on fix)
                                        _LocationButton(
                                          size: 40,
                                          iconSize: 20,
                                          isLocating: _isLocating,
                                          animate: !isReducedMotion,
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
                                          icon:
                                              CupertinoIcons.chart_bar_alt_fill,
                                          tooltip: 'Llegenda de colors',
                                          size: 40,
                                          iconSize: 20,
                                          isActive: showLegend,
                                          onPressed: () => ref
                                              .read(
                                                layerSettingsProvider.notifier,
                                              )
                                              .toggleLegend(),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        )
                      : KeyedSubtree(
                          key: const ValueKey('chrome-portrait'),
                          child: SafeArea(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: GlassContentAwareBrightness(
                                brightnessOverride: _chromeBrightness,
                                builder:
                                    (context, chromeBrightness, darkAmount) {
                                      final targetOnSurface =
                                          chromeBrightness == Brightness.dark
                                          ? Colors.white
                                          : const Color(0xFF1B1B1D);
                                      // Glyph brightness vote cross-fades over
                                      // 220 ms instead of strobing (plan §4.1).
                                      return TweenAnimationBuilder<Color?>(
                                        tween: Tween<Color?>(
                                          end: targetOnSurface,
                                        ),
                                        duration: isReducedMotion
                                            ? Duration.zero
                                            : AppGlassTheme.durSwap,
                                        curve: Curves.easeOutCubic,
                                        builder: (context, onSurfaceColor, _) {
                                          final onSurface =
                                              onSurfaceColor ?? targetOnSurface;
                                          return Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              // Search Bar (Strictly Catalonia Cities)
                                              Expanded(
                                                child: SearchBarWidget(
                                                  mapController: _mapController,
                                                  contentBrightness:
                                                      chromeBrightness,
                                                ),
                                              ),
                                              const SizedBox(width: 8),

                                              // User Location Center Button
                                              _LocationButton(
                                                size: 48,
                                                iconSize: 24,
                                                iconColor: onSurface,
                                                isLocating: _isLocating,
                                                animate: !isReducedMotion,
                                                onPressed:
                                                    _centerOnUserLocation,
                                              ),
                                              const SizedBox(width: 8),

                                              // Menu / Layers Button
                                              CupertinoGlassIconButton(
                                                icon: CupertinoIcons
                                                    .layers_alt_fill,
                                                tooltip: 'Opcions del Mapa',
                                                size: 48,
                                                iconColor: onSurface,
                                                onPressed: _showLayerOptions,
                                              ),
                                              const SizedBox(width: 8),

                                              // More Options Menu / Speed Dial (Favorites, Social Media & Forecasts)
                                              CupertinoLiquidSpeedDial(
                                                onOpenFavorites: _openFavorites,
                                                onOpenSocialMedia:
                                                    _openSocialMedia,
                                                onOpenGeneralForecast:
                                                    _openGeneralForecast,
                                                onOpenMunicipalForecast:
                                                    _openMunicipalForecast,
                                                onOpenExperimental:
                                                    _openExperimental,
                                              ),
                                            ],
                                          );
                                        },
                                      );
                                    },
                              ),
                            ),
                          ),
                        ),
                ),
              ),

              // Search Bar overlay in landscape if toggled — 260 ms entrance
              // reveal (fade + 12 px slide + 0.96 scale, plan §4.1).
              if (useLateralLayout && _isLandscapeSearchOpen)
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
                        child: _LandscapeSearchReveal(
                          animate: !isReducedMotion,
                          child: SearchBarWidget(mapController: _mapController),
                        ),
                      ),
                    ),
                  ),
                ),

              // Scrim behind the docked layer panel: tapping outside
              // dismisses it (matching the portrait modal's barrier, black
              // 0.45). Kept mounted with an animated opacity so it never pops;
              // ignores pointers while hidden (plan §4.1).
              if (useLateralLayout)
                Positioned.fill(
                  child: IgnorePointer(
                    ignoring: !_isLayerPanelOpen,
                    child: AnimatedOpacity(
                      opacity: _isLayerPanelOpen ? 1.0 : 0.0,
                      duration: isReducedMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _isLayerPanelOpen = false),
                        child: const ColoredBox(color: Color(0x73000000)),
                      ),
                    ),
                  ),
                ),

              // Right Docked Lateral Bar for Layer Control Panel — kept
              // mounted, spring-slides in from the right edge (350 ms) with a
              // 250 ms opacity ramp; ignores pointers while hidden (plan §4.1).
              if (useLateralLayout)
                Positioned(
                  top: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    child: IgnorePointer(
                      ignoring: !_isLayerPanelOpen,
                      child: AnimatedSlide(
                        offset: _isLayerPanelOpen
                            ? Offset.zero
                            : const Offset(1.05, 0),
                        duration: isReducedMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 350),
                        curve: AppGlassTheme.spring,
                        child: AnimatedOpacity(
                          opacity: _isLayerPanelOpen ? 1.0 : 0.0,
                          duration: isReducedMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 250),
                          curve: Curves.easeOut,
                          child: LayerControlPanel(
                            isDocked: true,
                            onClose: () =>
                                setState(() => _isLayerPanelOpen = false),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // 3. Floating Legend on the left below top bar — reveal stage 3
              // (scale 0.94→1, 260–560 ms); AnimatedPadding slides it below
              // the landscape search when that opens (plan §4.1 search
              // reveal); always mounted, visibility animated inside
              // LegendWidget itself.
              SafeArea(
                child: AnimatedPadding(
                  duration: isReducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 260),
                  curve: AppGlassTheme.spring,
                  padding: EdgeInsets.only(
                    left: useLateralLayout ? 80 : 14,
                    top: useLateralLayout
                        ? (_isLandscapeSearchOpen ? 76.0 : 14.0)
                        : 70.0,
                  ),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: ScaleTransition(
                      scale: Tween<double>(
                        begin: 0.94,
                        end: 1.0,
                      ).animate(_legendReveal),
                      alignment: Alignment.topLeft,
                      child: LegendWidget(layerPanelOpen: _isLayerPanelOpen),
                    ),
                  ),
                ),
              ),

              // 4. Bottom Control Dock (Timeline Player & Station Details Morph
              // Sheet) — reveal stage 4: rises 28 px between 380–900 ms
              // (plan §4.1).
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _timelineReveal,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(0, 28 * (1 - _timelineReveal.value)),
                    child: child,
                  ),
                  child: TimelineSlider(
                    useLateralLayout: useLateralLayout,
                    isLayerPanelOpen: _isLayerPanelOpen,
                  ),
                ),
              ),
            ],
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

/// Location chrome button with its locating lifecycle state (plan §4.1):
/// while the GPS fix is pending the icon swaps to a 12 px crystal arc
/// spinner and re-taps are ignored; the icon cross-fades back on arrival.
class _LocationButton extends StatelessWidget {
  final double size;
  final double iconSize;
  final Color? iconColor;
  final bool isLocating;
  final bool animate;
  final VoidCallback onPressed;

  const _LocationButton({
    required this.size,
    required this.iconSize,
    required this.isLocating,
    required this.animate,
    required this.onPressed,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: animate ? AppGlassTheme.durMicro : Duration.zero,
      switchInCurve: AppGlassTheme.spring,
      switchOutCurve: AppGlassTheme.spring.flipped,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.8, end: 1.0).animate(animation),
          child: child,
        ),
      ),
      child: isLocating
          ? KeyedSubtree(
              key: const ValueKey('location-locating'),
              child: CupertinoGlassContainer(
                width: size,
                height: size,
                borderRadius: AppGlassTheme.radiusControl,
                blurSigma: 18,
                platformViewBackdrop: true,
                child: Center(
                  child: LiquidProgressRing(
                    size: 12,
                    strokeWidth: 2.0,
                    color: iconColor ?? Colors.white,
                  ),
                ),
              ),
            )
          : KeyedSubtree(
              key: const ValueKey('location-idle'),
              child: CupertinoGlassIconButton(
                icon: CupertinoIcons.location_fill,
                tooltip: 'La meva ubicació',
                size: size,
                iconSize: iconSize,
                iconColor: iconColor,
                onPressed: onPressed,
              ),
            ),
    );
  }
}

/// One-shot entrance reveal for the landscape search bar: fade + 12 px slide
/// + 0.96 scale on the house spring (plan §4.1 landscape search reveal).
class _LandscapeSearchReveal extends StatelessWidget {
  final Widget child;
  final bool animate;

  const _LandscapeSearchReveal({required this.child, this.animate = true});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: 1.0),
      duration: animate ? const Duration(milliseconds: 260) : Duration.zero,
      curve: AppGlassTheme.spring,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(-12 * (1 - t), 0),
          child: Transform.scale(
            scale: 0.96 + 0.04 * t,
            alignment: Alignment.topLeft,
            child: child,
          ),
        ),
      ),
      child: child,
    );
  }
}
