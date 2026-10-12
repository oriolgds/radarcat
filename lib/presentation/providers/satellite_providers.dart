import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:latlong2/latlong.dart';

import '../../core/constants/app_constants.dart';
import '../../data/datasources/cache/tile_cache_manager.dart';
import '../../data/datasources/satellite_tile_preloader.dart';
import 'layers_providers.dart';
import 'radar_providers.dart';

class SatellitePreloadState {
  final bool isPreloading;
  final double preloadProgress;
  final int totalPreloaded;
  final LatLngBounds? currentBounds;
  final double currentZoom;
  final bool isAllPreloaded;

  const SatellitePreloadState({
    this.isPreloading = false,
    this.preloadProgress = 0.0,
    this.totalPreloaded = 0,
    this.currentBounds,
    this.currentZoom = AppConstants.defaultZoom,
    this.isAllPreloaded = false,
  });

  SatellitePreloadState copyWith({
    bool? isPreloading,
    double? preloadProgress,
    int? totalPreloaded,
    LatLngBounds? currentBounds,
    double? currentZoom,
    bool? isAllPreloaded,
  }) {
    return SatellitePreloadState(
      isPreloading: isPreloading ?? this.isPreloading,
      preloadProgress: preloadProgress ?? this.preloadProgress,
      totalPreloaded: totalPreloaded ?? this.totalPreloaded,
      currentBounds: currentBounds ?? this.currentBounds,
      currentZoom: currentZoom ?? this.currentZoom,
      isAllPreloaded: isAllPreloaded ?? this.isAllPreloaded,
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

  /// Calculates the full list of URLs for the current/given viewport across all observation frames.
  List<String> getUrlsForViewport({LatLngBounds? bounds, double? zoom}) {
    final activeBounds = bounds ??
        state.currentBounds ??
        LatLngBounds(
          const LatLng(40.4, 0.0),
          const LatLng(43.0, 3.5),
        );
    final activeZoom = zoom ?? state.currentZoom;
    final timeline = _ref.read(timelineProvider);
    final frames = timeline.frames;
    if (frames.isEmpty) return const [];

    final zInt = activeZoom.round().clamp(4, 8);
    final coords = SatelliteTilePreloader.getTileCoordinatesForBounds(
      activeBounds,
      zInt,
      margin: 1,
    );
    return SatelliteTilePreloader.generateUrlsForFrames(
      tileCoordinates: coords,
      frames: frames,
      currentIsoTime: timeline.currentFrame?.eumetsatIsoTime,
    );
  }

  /// Checks if all satellite tiles for the current viewport across all observation frames
  /// are already preloaded in memory or disk cache.
  bool isCurrentViewportPreloaded({LatLngBounds? bounds, double? zoom}) {
    final urls = getUrlsForViewport(bounds: bounds, zoom: zoom);
    if (urls.isEmpty) return true;

    for (final url in urls) {
      if (!_preloadedUrls.contains(url) &&
          !TileCacheManager.instance.isTileCached(url, sourceKey: 'eumetsat')) {
        return false;
      }
    }
    return true;
  }

  /// Updates viewport bounds with 200ms debouncing so dragging the map doesn't thrash network,
  /// but immediately recalculates and preloads the new viewport.
  void updateViewport(LatLngBounds bounds, double zoom) {
    state = state.copyWith(currentBounds: bounds, currentZoom: zoom);

    final isSatEnabled = _ref.read(layerSettingsProvider).satelliteEnabled;
    if (!isSatEnabled) return;

    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 200), () {
      triggerPreloadNow(bounds: bounds, zoom: zoom);
    });
  }

  /// Immediately triggers preloading for the specified or current viewport.
  Future<void> triggerPreloadNow({LatLngBounds? bounds, double? zoom}) async {
    final urls = getUrlsForViewport(bounds: bounds, zoom: zoom);
    if (urls.isEmpty) {
      state = state.copyWith(
        isPreloading: false,
        isAllPreloaded: true,
        preloadProgress: 1.0,
      );
      return;
    }

    final missingUrls = urls
        .where(
          (u) =>
              !_preloadedUrls.contains(u) &&
              !TileCacheManager.instance.isTileCached(u, sourceKey: 'eumetsat'),
        )
        .toList();

    if (missingUrls.isEmpty) {
      _preloadedUrls.addAll(urls);
      state = state.copyWith(
        isPreloading: false,
        preloadProgress: 1.0,
        isAllPreloaded: true,
        totalPreloaded: _preloadedUrls.length,
      );
      _ref.read(timelineProvider.notifier).checkPlayWhenReady();
      return;
    }

    final totalCount = urls.length;
    final cachedCount = totalCount - missingUrls.length;
    final initialProgress = (cachedCount / totalCount).clamp(0.0, 1.0);

    final currentEpoch = ++_epoch;

    state = state.copyWith(
      isPreloading: true,
      preloadProgress: initialProgress,
      isAllPreloaded: false,
    );
    _ref.read(timelineProvider.notifier).updatePreloadProgress(initialProgress);

    await SatelliteTilePreloader.prefetchAndPrewarm(
      missingUrls,
      concurrency: 16,
      isCancelled: () => _epoch != currentEpoch,
      onProgress: (completed, _) {
        if (_epoch != currentEpoch) return;
        final progress =
            ((cachedCount + completed) / totalCount).clamp(0.0, 1.0);
        state = state.copyWith(preloadProgress: progress);
        _ref.read(timelineProvider.notifier).updatePreloadProgress(progress);
      },
    );

    if (_epoch != currentEpoch) return;

    _preloadedUrls.addAll(urls);
    state = state.copyWith(
      isPreloading: false,
      preloadProgress: 1.0,
      isAllPreloaded: true,
      totalPreloaded: _preloadedUrls.length,
    );

    _ref.read(timelineProvider.notifier).checkPlayWhenReady();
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
