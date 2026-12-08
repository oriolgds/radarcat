import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../core/constants/app_constants.dart';
import '../../data/datasources/cache/tile_cache_manager.dart';
import '../../data/datasources/cached_tile_provider.dart';
import '../../data/models/radar_frame.dart';
import '../../data/repositories/radar_repository_impl.dart';
import '../../domain/entities/app_entities.dart';
import '../../domain/usecases/fetch_timeline_usecase.dart';
import 'layers_providers.dart';
import 'satellite_providers.dart';

final radarRepositoryProvider = Provider<RadarRepository>((ref) {
  return RadarRepositoryImpl();
});

final fetchTimelineUseCaseProvider = Provider<FetchTimelineUseCase>((ref) {
  final repo = ref.watch(radarRepositoryProvider);
  return FetchTimelineUseCase(repo);
});

class TimelineState {
  final List<RadarFrame> frames;
  final int currentIndex;
  final bool isPlaying;
  final bool isLoading;
  final String? errorMessage;
  final bool isPreloading;
  final double preloadProgress;
  final bool isAllPreloaded;
  final bool isWaitingToPlay;

  /// Performance: when true, the play gem breathe animation pauses to save GPU
  /// cycles during active scrubbing (plan §4.2).
  final bool isPlayheadGrabbed;

  const TimelineState({
    this.frames = const [],
    this.currentIndex = 0,
    this.isPlaying = false,
    this.isLoading = false,
    this.errorMessage,
    this.isPreloading = false,
    this.preloadProgress = 0.0,
    this.isAllPreloaded = false,
    this.isWaitingToPlay = false,
    this.isPlayheadGrabbed = false,
  });

  RadarFrame? get currentFrame =>
      (frames.isNotEmpty && currentIndex >= 0 && currentIndex < frames.length)
      ? frames[currentIndex]
      : null;

  int get lastObservationIndex => frames.lastIndexWhere((f) => !f.isPrediction);
  bool get isCurrentPrediction => currentFrame?.isPrediction ?? false;

  TimelineState copyWith({
    List<RadarFrame>? frames,
    int? currentIndex,
    bool? isPlaying,
    bool? isLoading,
    String? errorMessage,
    bool? isPreloading,
    double? preloadProgress,
    bool? isAllPreloaded,
    bool? isWaitingToPlay,
    bool? isPlayheadGrabbed,
  }) {
    return TimelineState(
      frames: frames ?? this.frames,
      currentIndex: currentIndex ?? this.currentIndex,
      isPlaying: isPlaying ?? this.isPlaying,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      isPreloading: isPreloading ?? this.isPreloading,
      preloadProgress: preloadProgress ?? this.preloadProgress,
      isAllPreloaded: isAllPreloaded ?? this.isAllPreloaded,
      isWaitingToPlay: isWaitingToPlay ?? this.isWaitingToPlay,
      isPlayheadGrabbed: isPlayheadGrabbed ?? this.isPlayheadGrabbed,
    );
  }
}

class TimelineNotifier extends StateNotifier<TimelineState>
    with WidgetsBindingObserver {
  final Ref _ref;
  final bool _autoPreload;
  Timer? _playTimer;
  Timer? _loopPauseTimer;
  Timer? _pollTimer;
  int _pollDelayMs = AppConstants.radarPollBaseMs;
  int _preloadEpoch = 0;
  bool _playWhenReady = false;
  bool _isBackgrounded = false;

  TimelineNotifier(this._ref, {bool autoPoll = true, this._autoPreload = true})
    : super(const TimelineState(isLoading: true)) {
    initTimeline();
    if (autoPoll) {
      _startPolling();
    }
    WidgetsBinding.instance.addObserver(this);
  }

  void updatePreloadProgress(double progress) {
    if (state.isWaitingToPlay) {
      state = state.copyWith(preloadProgress: progress);
    }
  }

  Future<void> initTimeline() async {
    final mode = _ref.read(layerSettingsProvider).radarMode;
    await refreshTimeline(mode);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasBackgrounded = _isBackgrounded;
    _isBackgrounded =
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive;
    // Resume polling when coming back to foreground; suspend when backgrounded.
    if (wasBackgrounded && !_isBackgrounded) {
      _pollDelayMs = AppConstants.radarPollBaseMs;
      _startPolling();
    } else if (!wasBackgrounded && _isBackgrounded) {
      _pollTimer?.cancel();
    }
  }

  Future<bool> refreshTimeline(RadarMode mode) async {
    final settings = _ref.read(layerSettingsProvider);
    final useCase = _ref.read(fetchTimelineUseCaseProvider);
    try {
      final frames = await useCase(
        mode,
        includePrediction: settings.showPrediction,
      );
      if (frames.isNotEmpty) {
        final lastObsIndex = frames.lastIndexWhere((f) => !f.isPrediction);
        final defaultIndex = lastObsIndex != -1
            ? lastObsIndex
            : (frames.length - 1);

        final previousFrames = state.frames;
        int newIndex;
        if (previousFrames.isEmpty) {
          newIndex = defaultIndex;
        } else {
          final prevLastObsIndex = previousFrames.lastIndexWhere(
            (f) => !f.isPrediction,
          );
          final wasAtLastObs = state.currentIndex == prevLastObsIndex;
          final wasAtEnd = state.currentIndex == (previousFrames.length - 1);
          if (wasAtLastObs) {
            newIndex = defaultIndex;
          } else if (wasAtEnd) {
            newIndex = frames.length - 1;
          } else {
            newIndex = state.currentIndex.clamp(0, frames.length - 1);
          }
        }

        state = state.copyWith(
          frames: frames,
          currentIndex: newIndex,
          isLoading: false,
          errorMessage: null,
        );
        _pollDelayMs = AppConstants.radarPollBaseMs;
        if (_autoPreload) {
          _preloadAllFrames(frames, mode);
        }
        return true;
      } else {
        state = state.copyWith(
          isLoading: false,
          errorMessage: "No s'han trobat imatges recents del radar.",
        );
        return false;
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: "Error en carregar les imatges del radar.",
      );
      return false;
    }
  }

  /// Concurrently pre-warms all 333 tiles for all timeline frames using a 12-worker pool.
  void _preloadAllFrames(List<RadarFrame> frames, RadarMode mode) {
    final epoch = ++_preloadEpoch;
    final urls = <String>[];
    for (final frame in frames) {
      final template = switch (mode) {
        RadarMode.snow => frame.snowTileUrlTemplate,
        RadarMode.radarLightning => frame.radarLightningTileUrlTemplate,
        _ => frame.rainTileUrlTemplate,
      };
      for (var x = 63; x <= 65; x++) {
        for (var yTms = 79; yTms <= 81; yTms++) {
          final zStr = '07';
          final xStr = x.toString().padLeft(3, '0');
          final yStr = yTms.toString().padLeft(3, '0');
          urls.add(
            template
                .replaceAll('{z}', zStr)
                .replaceAll('{x}', xStr)
                .replaceAll('{y}', yStr),
          );
        }
      }
    }

    state = state.copyWith(
      isPreloading: true,
      preloadProgress: 0.0,
      isAllPreloaded: false,
    );

    Future.microtask(() async {
      await TileCacheManager.instance.prefetchTilesConcurrently(
        urls,
        concurrency: 12,
        headers: const {'User-Agent': 'RadarCAT-Flutter/1.0'},
        sourceKey: 'meteocat_radar',
        onProgress: (completed, total) {
          if (epoch != _preloadEpoch) return;
          final progress = (completed / total).clamp(0.0, 1.0);
          if (completed % 12 == 0 || completed == total) {
            state = state.copyWith(
              preloadProgress: progress,
              isAllPreloaded: completed == total,
            );
          }
        },
      );

      if (epoch != _preloadEpoch) return;

      // Pre-warm Flutter's decoded image cache for all tiles. Resolving 243
      // providers in one synchronous loop kicked off ~243 PNG decodes at
      // once — a main-isolate CPU burst right as playback starts. Staggered
      // in small batches so decodes spread over a fraction of a second
      // (plan §4.2).
      for (var i = 0; i < urls.length; i++) {
        CachedTileImageProvider(
          url: urls[i],
          sourceKey: 'meteocat_radar',
        ).resolve(ImageConfiguration.empty);
        if (i % 12 == 11) {
          await Future<void>.delayed(const Duration(milliseconds: 12));
        }
      }

      state = state.copyWith(
        isPreloading: false,
        preloadProgress: 1.0,
        isAllPreloaded: true,
      );

      if (_ref.read(layerSettingsProvider).satelliteEnabled) {
        _ref.read(satellitePreloadProvider.notifier).triggerPreloadNow();
      }

      checkPlayWhenReady();
    }).ignore();
  }

  void _startPolling() {
    // Suspend polling while the app is backgrounded to avoid unnecessary
    // network fetches and provider rebuilds that compete with the frame budget.
    if (_isBackgrounded) return;
    _pollTimer?.cancel();
    _pollTimer = Timer(Duration(milliseconds: _pollDelayMs), () async {
      final mode = _ref.read(layerSettingsProvider).radarMode;
      final success = await refreshTimeline(mode);
      _pollDelayMs = success
          ? AppConstants.radarPollBaseMs
          : (_pollDelayMs * 2).clamp(
              AppConstants.radarPollBaseMs,
              AppConstants.radarPollMaxMs,
            );
      _startPolling();
    });
  }

  void setIndex(int newIndex) {
    if (state.frames.isEmpty) return;
    final clamped = newIndex.clamp(0, state.frames.length - 1);
    state = state.copyWith(currentIndex: clamped);
  }

  void togglePlay([bool? forcePlay]) {
    if (state.frames.isEmpty) return;
    final nextPlay = forcePlay ?? (!state.isPlaying && !state.isWaitingToPlay);

    _playTimer?.cancel();
    _loopPauseTimer?.cancel();
    _pollTimer?.cancel();

    if (!nextPlay) {
      _playWhenReady = false;
      state = state.copyWith(isPlaying: false, isWaitingToPlay: false);
      // Resume polling now that playback has stopped.
      _startPolling();
      return;
    }

    final isSatEnabled = _ref.read(layerSettingsProvider).satelliteEnabled;
    final satNotifier = _ref.read(satellitePreloadProvider.notifier);
    final isSatReady =
        !isSatEnabled || satNotifier.isCurrentViewportPreloaded();
    final isRadarReady = !state.isPreloading && state.isAllPreloaded;

    // If preloading is still in progress or not all preloaded for radar or satellite, wait for completion
    if (!isRadarReady || !isSatReady) {
      _playWhenReady = true;
      final progress = !isRadarReady
          ? state.preloadProgress
          : _ref.read(satellitePreloadProvider).preloadProgress;
      state = state.copyWith(
        isWaitingToPlay: true,
        isPlaying: false,
        preloadProgress: progress,
      );

      if (isSatEnabled && !isSatReady) {
        satNotifier.triggerPreloadNow();
      }
      return;
    }

    _playWhenReady = false;

    // If already at the end, restart from beginning
    if (state.currentIndex >= state.frames.length - 1) {
      state = state.copyWith(
        currentIndex: 0,
        isPlaying: true,
        isWaitingToPlay: false,
      );
    } else {
      state = state.copyWith(isPlaying: true, isWaitingToPlay: false);
    }

    _scheduleNextAnimationFrame();
  }

  /// Automatically starts playback if user tapped play while images were still being preloaded.
  void checkPlayWhenReady() {
    if (!_playWhenReady) return;
    final isSatEnabled = _ref.read(layerSettingsProvider).satelliteEnabled;
    final satNotifier = _ref.read(satellitePreloadProvider.notifier);
    final isSatReady =
        !isSatEnabled || satNotifier.isCurrentViewportPreloaded();
    final isRadarReady = !state.isPreloading && state.isAllPreloaded;

    if (isRadarReady && isSatReady) {
      _playWhenReady = false;
      state = state.copyWith(isWaitingToPlay: false);
      togglePlay(true);
    }
  }

  void _scheduleNextAnimationFrame() {
    _playTimer?.cancel();
    _playTimer = Timer.periodic(
      const Duration(milliseconds: AppConstants.animationSpeedMs),
      (timer) {
        if (!state.isPlaying || state.frames.isEmpty) {
          timer.cancel();
          return;
        }

        final nextIndex = state.currentIndex + 1;
        if (nextIndex >= state.frames.length) {
          timer.cancel();
          state = state.copyWith(currentIndex: state.frames.length - 1);
          // Pause for 1 second at the end before looping
          _loopPauseTimer = Timer(
            const Duration(milliseconds: AppConstants.loopPauseMs),
            () {
              if (state.isPlaying) {
                state = state.copyWith(currentIndex: 0);
                _scheduleNextAnimationFrame();
              }
            },
          );
        } else {
          state = state.copyWith(currentIndex: nextIndex);
        }
      },
    );
  }

  /// Performance: Update isPlayheadGrabbed without exposing protected state setter.
  /// Called from _RadarChronoScrubber when user starts/stops scrubbing.
  void updateIsPlayheadGrabbed(bool grabbed) {
    state = state.copyWith(isPlayheadGrabbed: grabbed);
  }

  @override
  void dispose() {
    _playTimer?.cancel();
    _loopPauseTimer?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }
}

final timelineProvider = StateNotifierProvider<TimelineNotifier, TimelineState>(
  (ref) {
    return TimelineNotifier(ref);
  },
);
