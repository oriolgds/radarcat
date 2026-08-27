import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../data/models/radar_frame.dart';
import '../../data/repositories/radar_repository_impl.dart';
import '../../domain/entities/app_entities.dart';
import '../../domain/usecases/fetch_timeline_usecase.dart';
import 'layers_providers.dart';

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

  const TimelineState({
    this.frames = const [],
    this.currentIndex = 0,
    this.isPlaying = false,
    this.isLoading = false,
    this.errorMessage,
  });

  RadarFrame? get currentFrame =>
      (frames.isNotEmpty && currentIndex >= 0 && currentIndex < frames.length)
          ? frames[currentIndex]
          : null;

  TimelineState copyWith({
    List<RadarFrame>? frames,
    int? currentIndex,
    bool? isPlaying,
    bool? isLoading,
    String? errorMessage,
  }) {
    return TimelineState(
      frames: frames ?? this.frames,
      currentIndex: currentIndex ?? this.currentIndex,
      isPlaying: isPlaying ?? this.isPlaying,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
    );
  }
}

class TimelineNotifier extends StateNotifier<TimelineState> {
  final Ref _ref;
  Timer? _playTimer;
  Timer? _loopPauseTimer;
  Timer? _pollTimer;
  int _pollDelayMs = AppConstants.radarPollBaseMs;

  TimelineNotifier(this._ref, {bool autoPoll = true}) : super(const TimelineState(isLoading: true)) {
    initTimeline();
    if (autoPoll) {
      _startPolling();
    }
  }

  Future<void> initTimeline() async {
    final mode = _ref.read(layerSettingsProvider).radarMode;
    await refreshTimeline(mode);
  }

  Future<bool> refreshTimeline(RadarMode mode) async {
    final useCase = _ref.read(fetchTimelineUseCaseProvider);
    try {
      final frames = await useCase(mode);
      if (frames.isNotEmpty) {
        final previousFrames = state.frames;
        final wasAtEnd = state.currentIndex == (previousFrames.length - 1);
        final newIndex = wasAtEnd || previousFrames.isEmpty
            ? frames.length - 1
            : state.currentIndex.clamp(0, frames.length - 1);

        state = state.copyWith(
          frames: frames,
          currentIndex: newIndex,
          isLoading: false,
          errorMessage: null,
        );
        _pollDelayMs = AppConstants.radarPollBaseMs;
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

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer(Duration(milliseconds: _pollDelayMs), () async {
      final mode = _ref.read(layerSettingsProvider).radarMode;
      final success = await refreshTimeline(mode);
      _pollDelayMs = success
          ? AppConstants.radarPollBaseMs
          : (_pollDelayMs * 2).clamp(AppConstants.radarPollBaseMs, AppConstants.radarPollMaxMs);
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
    final nextPlay = forcePlay ?? !state.isPlaying;

    _playTimer?.cancel();
    _loopPauseTimer?.cancel();

    if (!nextPlay) {
      state = state.copyWith(isPlaying: false);
      return;
    }

    // If already at the end, restart from beginning
    if (state.currentIndex >= state.frames.length - 1) {
      state = state.copyWith(currentIndex: 0, isPlaying: true);
    } else {
      state = state.copyWith(isPlaying: true);
    }

    _scheduleNextAnimationFrame();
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

  @override
  void dispose() {
    _playTimer?.cancel();
    _loopPauseTimer?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }
}

final timelineProvider = StateNotifierProvider<TimelineNotifier, TimelineState>((ref) {
  return TimelineNotifier(ref);
});
