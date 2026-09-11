import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../providers/radar_providers.dart';

/// Custom slider track shape that visually differentiates between
/// observation frames (blue) and nowcasting prediction frames (purple),
/// with a vertical divider notch marking the "Ara" (Now) transition point.
class PredictionSliderTrackShape extends RoundedRectSliderTrackShape {
  final double splitFraction;
  final Color observationActiveColor;
  final Color predictionActiveColor;
  final Color observationInactiveColor;
  final Color predictionInactiveColor;
  final Color dividerColor;

  const PredictionSliderTrackShape({
    this.splitFraction = 1.0,
    this.observationActiveColor = const Color(0xFF0084FF),
    this.predictionActiveColor = const Color(0xFFA855F7),
    this.observationInactiveColor = const Color(0x38FFFFFF),
    this.predictionInactiveColor = const Color(0x40A855F7),
    this.dividerColor = Colors.white,
  });

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 0,
  }) {
    if (sliderTheme.trackHeight == null || sliderTheme.trackHeight! <= 0) {
      return;
    }

    final Rect trackRect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );

    final canvas = context.canvas;
    final trackRadius = Radius.circular(trackRect.height / 2);
    final hasSplit = splitFraction > 0.0 && splitFraction < 1.0;
    final splitX = hasSplit
        ? (trackRect.left + trackRect.width * splitFraction).clamp(trackRect.left, trackRect.right)
        : trackRect.right;
    final thumbX = thumbCenter.dx.clamp(trackRect.left, trackRect.right);

    // Save canvas state and clip to rounded track bounds
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(trackRect, trackRadius));

    // 1. Inactive background track segments
    if (hasSplit) {
      // Inactive observation segment
      final obsInactivePaint = Paint()..color = observationInactiveColor;
      canvas.drawRect(
        Rect.fromLTRB(trackRect.left, trackRect.top, splitX, trackRect.bottom),
        obsInactivePaint,
      );

      // Inactive prediction segment
      final predInactivePaint = Paint()..color = predictionInactiveColor;
      canvas.drawRect(
        Rect.fromLTRB(splitX, trackRect.top, trackRect.right, trackRect.bottom),
        predInactivePaint,
      );
    } else {
      final inactivePaint = Paint()..color = observationInactiveColor;
      canvas.drawRect(trackRect, inactivePaint);
    }

    // 2. Active track segments (up to thumbX)
    if (thumbX > trackRect.left) {
      if (!hasSplit || thumbX <= splitX) {
        // Only observation active
        final obsActivePaint = Paint()..color = observationActiveColor;
        canvas.drawRect(
          Rect.fromLTRB(trackRect.left, trackRect.top, thumbX, trackRect.bottom),
          obsActivePaint,
        );
      } else {
        // Observation fully active up to split, then prediction active up to thumb
        final obsActivePaint = Paint()..color = observationActiveColor;
        canvas.drawRect(
          Rect.fromLTRB(trackRect.left, trackRect.top, splitX, trackRect.bottom),
          obsActivePaint,
        );

        final predActivePaint = Paint()..color = predictionActiveColor;
        canvas.drawRect(
          Rect.fromLTRB(splitX, trackRect.top, thumbX, trackRect.bottom),
          predActivePaint,
        );
      }
    }

    canvas.restore();

    // 3. Crisp vertical notch divider at the "Ara" split point
    if (hasSplit) {
      final notchPaint = Paint()
        ..color = dividerColor
        ..style = PaintingStyle.fill;
      const notchWidth = 2.0;
      final notchHeight = trackRect.height + 6.0;
      final notchRect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(splitX, trackRect.center.dy),
          width: notchWidth,
          height: notchHeight,
        ),
        const Radius.circular(1.0),
      );
      canvas.drawRRect(notchRect, notchPaint);
    }
  }
}

class TimelineSlider extends ConsumerWidget {
  const TimelineSlider({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(timelineProvider);
    final notifier = ref.read(timelineProvider.notifier);

    final hasFrames = state.frames.isNotEmpty;
    final totalCount = state.frames.length;
    final currentFrame = state.currentFrame;
    final isPrediction = currentFrame?.isPrediction ?? false;
    final hasPredictionFrames = state.frames.any((f) => f.isPrediction);
    final lastObsIdx = state.lastObservationIndex;
    final isAtNow = hasFrames && lastObsIdx != -1 && state.currentIndex == lastObsIdx;

    final splitFraction = (hasPredictionFrames && lastObsIdx != -1 && totalCount > 1)
        ? (lastObsIdx / (totalCount - 1)).clamp(0.0, 1.0)
        : 1.0;

    final displayTime = currentFrame != null
        ? currentFrame.formattedDisplay
        : (state.isLoading ? 'Cercant dades...' : (state.errorMessage ?? 'Sense dades'));

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xF0181F28),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12, width: 0.8),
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
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: hasFrames
                          ? (state.isPlaying ? const Color(0xFF0084FF) : Colors.white12)
                          : Colors.white10,
                      border: Border.all(
                        color: state.isPlaying ? const Color(0xFF2196F3) : Colors.white24,
                        width: 1.0,
                      ),
                    ),
                    child: Icon(
                      state.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: hasFrames ? Colors.white : Colors.white30,
                      size: 24,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // Controls column
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header row: Date/time, status badge, jump-to-now action button, counter
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  displayTime,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (isPrediction)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF2E1065),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: const Color(0xFFA855F7), width: 0.8),
                                  ),
                                  child: Text(
                                    'PRED. ${currentFrame?.predictionOffsetMinutes != null ? '+${currentFrame!.predictionOffsetMinutes}m' : ''}',
                                    style: const TextStyle(
                                      color: Color(0xFFD8B4FE),
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                )
                              else if (isAtNow && hasPredictionFrames)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0084FF).withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: const Color(0xFF0084FF).withValues(alpha: 0.45),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.circle, size: 5, color: Color(0xFF0084FF)),
                                      SizedBox(width: 4),
                                      Text(
                                        'ARA',
                                        style: TextStyle(
                                          color: Color(0xFF90CAF9),
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),

                        // Dedicated, intuitive "Ara" jump button when navigated away from current observation
                        if (hasPredictionFrames && !isAtNow && lastObsIdx != -1) ...[
                          Tooltip(
                            message: 'Tornar al moment actual',
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () {
                                  if (state.isPlaying) notifier.togglePlay(false);
                                  notifier.setIndex(lastObsIdx);
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0084FF).withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: const Color(0xFF0084FF).withValues(alpha: 0.55),
                                      width: 1.0,
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.replay_rounded,
                                        size: 12.5,
                                        color: Color(0xFF60A5FA),
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Ara',
                                        style: TextStyle(
                                          color: Color(0xFF90CAF9),
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],

                        if (hasFrames)
                          Text(
                            '${state.currentIndex + 1}/${state.frames.length}',
                            style: const TextStyle(
                              color: Colors.white38,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),

                    // Slider Track with separate observation (blue) & prediction (purple) colors
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3.5,
                        trackShape: PredictionSliderTrackShape(
                          splitFraction: splitFraction,
                          observationActiveColor: const Color(0xFF0084FF),
                          predictionActiveColor: const Color(0xFFA855F7),
                          observationInactiveColor: Colors.white24,
                          predictionInactiveColor: const Color(0x38A855F7),
                          dividerColor: Colors.white,
                        ),
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
                        activeTrackColor: const Color(0xFF0084FF),
                        inactiveTrackColor: Colors.white24,
                        thumbColor: isPrediction ? const Color(0xFFA855F7) : Colors.white,
                        overlayColor: (isPrediction ? const Color(0xFFA855F7) : const Color(0xFF0084FF))
                            .withValues(alpha: 0.15),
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

                    // Color-coded range indicators: Observation (blue) & Prediction (purple)
                    if (hasPredictionFrames) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: Color(0xFF0084FF),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Observació',
                                  style: TextStyle(
                                    color: Color(0xFF90CAF9),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: Color(0xFFA855F7),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Predicció (+1h)',
                                  style: TextStyle(
                                    color: Color(0xFFC084FC),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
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
