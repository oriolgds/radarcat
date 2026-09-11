import 'dart:ui';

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
import '../widgets/layer_control_panel.dart';
import '../widgets/legend_widget.dart';
import '../widgets/precip_bottom_sheet.dart';
import '../widgets/radar_map_view.dart';
import '../widgets/search_bar_widget.dart';
import '../widgets/timeline_slider.dart';
import 'favorites_screen.dart';

class RadarScreen extends ConsumerStatefulWidget {
  const RadarScreen({super.key});

  @override
  ConsumerState<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends ConsumerState<RadarScreen> {
  late final MapController _mapController;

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
    showDialog(
      context: context,
      barrierColor: Colors.black45,
      builder: (context) => const Center(
        child: Material(color: Colors.transparent, child: LayerControlPanel()),
      ),
    );
  }

  void _showNotice(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xF21E2530),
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
          borderRadius: BorderRadius.circular(12),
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
      MaterialPageRoute(builder: (_) => const FavoritesScreen()),
    );

    if (selectedFav != null && mounted) {
      final point = LatLng(selectedFav.latitude, selectedFav.longitude);
      _mapController.move(point, 13.0);
      ref
          .read(pointPrecipitationProvider.notifier)
          .calculateForPoint(point, locationName: selectedFav.name);
    }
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
    return Focus(
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            // 1. Full Screen Map
            Positioned.fill(child: RadarMapView(mapController: _mapController)),

            // 2. Top Controls Bar: Search & Quick Buttons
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
                    _TopIconButton(
                      icon: Icons.my_location_rounded,
                      tooltip: 'La meva ubicació',
                      onPressed: _centerOnUserLocation,
                    ),
                    const SizedBox(width: 8),

                    // Favorites Button (Drift Database)
                    _TopIconButton(
                      icon: Icons.star_rounded,
                      tooltip: 'Punts Preferits',
                      onPressed: _openFavorites,
                    ),
                    const SizedBox(width: 8),

                    // Menu / Layers Button
                    _TopIconButton(
                      icon: Icons.layers_rounded,
                      tooltip: 'Opcions del Mapa',
                      onPressed: _showLayerOptions,
                    ),
                  ],
                ),
              ),
            ),

            // 3. Floating Legend on the left below top bar
            const SafeArea(
              child: Padding(
                padding: EdgeInsets.only(left: 14, top: 68),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: LegendWidget(),
                ),
              ),
            ),

            // 4. Point Precipitation Bottom Sheet (when tapped)
            const PrecipBottomSheet(),

            // 5. Bottom Timeline Slider Bar
            const SafeArea(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: TimelineSlider(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _TopIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: const Color(0xDC181F28),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white24, width: 0.8),
            boxShadow: const [
              BoxShadow(
                color: Colors.black38,
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: IconButton(
            icon: Icon(icon, color: Colors.white, size: 22),
            tooltip: tooltip,
            onPressed: onPressed,
          ),
        ),
      ),
    );
  }
}
