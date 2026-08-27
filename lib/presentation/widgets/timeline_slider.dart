import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../providers/radar_providers.dart';

class TimelineSlider extends ConsumerWidget {
  const TimelineSlider({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(timelineProvider);
    final notifier = ref.read(timelineProvider.notifier);

    final hasFrames = state.frames.isNotEmpty;
    final currentFrame = state.currentFrame;
    final displayTime = currentFrame?.formattedDisplay ??
        (state.isLoading ? 'Cercant dades...' : (state.errorMessage ?? 'Sense dades'));

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xDC181F28),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white24, width: 0.8),
            boxShadow: const [
              BoxShadow(
                color: Colors.black45,
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              // Play/Pause button
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: hasFrames ? () => notifier.togglePlay() : null,
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: hasFrames
                          ? (state.isPlaying ? const Color(0xFF0084FF) : Colors.white12)
                          : Colors.white10,
                      border: Border.all(
                        color: state.isPlaying ? const Color(0xFF00D4FF) : Colors.white24,
                        width: 1.2,
                      ),
                    ),
                    child: Icon(
                      state.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: hasFrames ? Colors.white : Colors.white30,
                      size: 26,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // Slider and Date text
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          displayTime,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                        if (hasFrames)
                          Text(
                            '${state.currentIndex + 1}/${state.frames.length}',
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 5,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                        activeTrackColor: const Color(0xFF0084FF),
                        inactiveTrackColor: Colors.white24,
                        thumbColor: Colors.white,
                      ),
                      child: Slider(
                        value: hasFrames
                            ? state.currentIndex.toDouble().clamp(0.0, (state.frames.length - 1).toDouble())
                            : 0.0,
                        min: 0.0,
                        max: hasFrames
                            ? (state.frames.length - 1).toDouble()
                            : (AppConstants.timelineLength - 1).toDouble(),
                        divisions: hasFrames && state.frames.length > 1
                            ? state.frames.length - 1
                            : null,
                        onChanged: hasFrames
                            ? (val) {
                                if (state.isPlaying) {
                                  notifier.togglePlay(false);
                                }
                                notifier.setIndex(val.round());
                              }
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
