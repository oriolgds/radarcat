import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:latlong2/latlong.dart';

import '../../core/constants/app_constants.dart';
import '../../data/datasources/satellite_tile_preloader.dart';
import 'layers_providers.dart';
import 'radar_providers.dart';

class SatellitePreloadState {
  final bool isPreloading;
  final double preloadProgress;
  final int totalPreloaded;
  final LatLngBounds? currentBounds;
  final double currentZoom;

  const SatellitePreloadState({
    this.isPreloading = false,
    this.preloadProgress = 0.0,
    this.totalPreloaded = 0,
    this.currentBounds,
    this.currentZoom = AppConstants.defaultZoom,
  });

  SatellitePreloadState copyWith({
    bool? isPreloading,
    double? preloadProgress,
    int? totalPreloaded,
    LatLngBounds? currentBounds,
    double? currentZoom,
  }) {
    return SatellitePreloadState(
      isPreloading: isPreloading ?? this.isPreloading,
      preloadProgress: preloadProgress ?? this.preloadProgress,
      totalPreloaded: totalPreloaded ?? this.totalPreloaded,
      currentBounds: currentBounds ?? this.currentBounds,
      currentZoom: currentZoom ?? this.currentZoom,
    );
  }
}

class SatellitePreloadNotifier extends StateNotifier<SatellitePreloadState> {
  final Ref _ref;
  Timer? _debounceTimer;
  final Set<String> _preloadedUrls = {};
  int _epoch = 0;

  SatellitePreloadNotifier(this._ref) : super(const SatellitePreloadState()) {
    _initListeners();
  }

  void _initListeners() {
    // When satellite layer is enabled, trigger immediate preloading
    _ref.listen<bool>(
      layerSettingsProvider.select((s) => s.satelliteEnabled),
      (prev, next) {
        if (next && (prev == null || !prev)) {
          triggerPreloadNow();
        }
      },
    );

    // When timeline frames change, prefetch satellite images for all new observation frames
    _ref.listen(
      timelineProvider.select((s) => s.frames),
      (prev, next) {
        if (next.isNotEmpty) {
          final isSatEnabled = _ref.read(layerSettingsProvider).satelliteEnabled;
          if (isSatEnabled) {
            triggerPreloadNow();
          }
        }
      },
    );
  }

  /// Updates viewport bounds with 250ms debouncing so dragging the map doesn't thrash network.
  void updateViewport(LatLngBounds bounds, double zoom) {
    state = state.copyWith(currentBounds: bounds, currentZoom: zoom);

    final isSatEnabled = _ref.read(layerSettingsProvider).satelliteEnabled;
    if (!isSatEnabled) return;

    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 250), () {
      triggerPreloadNow(bounds: bounds, zoom: zoom);
    });
  }

  /// Immediately triggers preloading for the specified or current viewport.
  Future<void> triggerPreloadNow({LatLngBounds? bounds, double? zoom}) async {
    final activeBounds = bounds ??
        state.currentBounds ??
        LatLngBounds(
          const LatLng(40.4, 0.0),
          const LatLng(43.0, 3.5),
        );
    final activeZoom = zoom ?? state.currentZoom;
    final timeline = _ref.read(timelineProvider);
    final frames = timeline.frames;

    if (frames.isEmpty) return;

    final zInt = activeZoom.round().clamp(AppConstants.minZoom.toInt(), 14);
    final coords = SatelliteTilePreloader.getTileCoordinatesForBounds(
      activeBounds,
      zInt,
      margin: 1,
    );

    final urls = SatelliteTilePreloader.generateUrlsForFrames(
      tileCoordinates: coords,
      frames: frames,
    );

    final newUrls = urls.where((u) => !_preloadedUrls.contains(u)).toList();
    if (newUrls.isEmpty) return;

    final currentEpoch = ++_epoch;

    state = state.copyWith(
      isPreloading: true,
      preloadProgress: 0.0,
    );

    await SatelliteTilePreloader.prefetchAndPrewarm(
      newUrls,
      concurrency: 12,
      onProgress: (completed, total) {
        if (_epoch != currentEpoch) return;
        final progress = (completed / total).clamp(0.0, 1.0);
        state = state.copyWith(preloadProgress: progress);
      },
    );

    if (_epoch != currentEpoch) return;

    _preloadedUrls.addAll(newUrls);
    state = state.copyWith(
      isPreloading: false,
      preloadProgress: 1.0,
      totalPreloaded: _preloadedUrls.length,
    );
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    super.dispose();
  }
}

final satellitePreloadProvider =
    StateNotifierProvider<SatellitePreloadNotifier, SatellitePreloadState>((
      ref,
    ) {
      return SatellitePreloadNotifier(ref);
    });
