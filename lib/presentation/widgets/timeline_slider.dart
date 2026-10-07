import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../providers/radar_providers.dart';
import 'cupertino_glass.dart';
import 'precip_bottom_sheet.dart';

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
        ? (trackRect.left + trackRect.width * splitFraction).clamp(
            trackRect.left,
            trackRect.right,
          )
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
        // Only observation active with liquid blue gradient
        final obsRect = Rect.fromLTRB(
          trackRect.left,
          trackRect.top,
          thumbX,
          trackRect.bottom,
        );
        final obsActivePaint = Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFF007AFF), Color(0xFF00C7FF)],
          ).createShader(obsRect);
        canvas.drawRect(obsRect, obsActivePaint);

        // Specular top highlight line
        final specularPaint = Paint()
          ..color = Colors.white.withValues(alpha: 0.35)
          ..strokeWidth = 1.0
          ..style = PaintingStyle.stroke;
        canvas.drawLine(
          Offset(trackRect.left, trackRect.top + 0.5),
          Offset(thumbX, trackRect.top + 0.5),
          specularPaint,
        );
      } else {
        // Observation fully active up to split
        final obsRect = Rect.fromLTRB(
          trackRect.left,
          trackRect.top,
          splitX,
          trackRect.bottom,
        );
        final obsActivePaint = Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFF007AFF), Color(0xFF00C7FF)],
          ).createShader(obsRect);
        canvas.drawRect(obsRect, obsActivePaint);

        // Prediction active from split up to thumb with liquid purple gradient
        final predRect = Rect.fromLTRB(
          splitX,
          trackRect.top,
          thumbX,
          trackRect.bottom,
        );
        final predActivePaint = Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFFA855F7), Color(0xFFE879F9)],
          ).createShader(predRect);
        canvas.drawRect(predRect, predActivePaint);

        // Specular top highlight line across entire active length
        final specularPaint = Paint()
          ..color = Colors.white.withValues(alpha: 0.35)
          ..strokeWidth = 1.0
          ..style = PaintingStyle.stroke;
        canvas.drawLine(
          Offset(trackRect.left, trackRect.top + 0.5),
          Offset(thumbX, trackRect.top + 0.5),
          specularPaint,
        );
      }
    }

    canvas.restore();

    // 3. Specular conduit rim border
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.28),
          Colors.white.withValues(alpha: 0.05),
        ],
      ).createShader(trackRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(trackRect, trackRadius),
      borderPaint,
    );

    // 4. Crisp vertical notch divider at the "Ara" split point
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

  String _formatOffsetBadge({
    required bool isPrediction,
    required bool isAtNow,
    required int? predictionOffsetMinutes,
    required int? pastOffsetMinutes,
  }) {
    if (isPrediction && predictionOffsetMinutes != null) {
      if (predictionOffsetMinutes < 60) {
        return 'PRED. +${predictionOffsetMinutes}m';
      }
      final h = predictionOffsetMinutes ~/ 60;
      final m = predictionOffsetMinutes % 60;
      return m == 0 ? 'PRED. +${h}h' : 'PRED. +${h}h ${m}m';
    }
    if (!isAtNow && pastOffsetMinutes != null && pastOffsetMinutes > 0) {
      if (pastOffsetMinutes < 60) {
        return '-${pastOffsetMinutes}m';
      }
      final h = pastOffsetMinutes ~/ 60;
      final m = pastOffsetMinutes % 60;
      return m == 0 ? '-${h}h' : '-${h}h ${m}m';
    }
    return '';
  }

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
    final isAtNow =
        hasFrames && lastObsIdx != -1 && state.currentIndex == lastObsIdx;

    final splitFraction =
        (hasPredictionFrames && lastObsIdx != -1 && totalCount > 1)
        ? (lastObsIdx / (totalCount - 1)).clamp(0.0, 1.0)
        : 1.0;

    final lastObsFrame =
        (hasFrames && lastObsIdx >= 0 && lastObsIdx < state.frames.length)
        ? state.frames[lastObsIdx]
        : null;

    final pastOffsetMinutes =
        (!isPrediction &&
            !isAtNow &&
            lastObsFrame != null &&
            currentFrame != null)
        ? lastObsFrame.dateUtc.difference(currentFrame.dateUtc).inMinutes
        : null;

    final offsetBadgeText = _formatOffsetBadge(
      isPrediction: isPrediction,
      isAtNow: isAtNow,
      predictionOffsetMinutes: currentFrame?.predictionOffsetMinutes,
      pastOffsetMinutes: pastOffsetMinutes,
    );

    final displayTime = currentFrame != null
        ? currentFrame.formattedDisplay
        : (state.isLoading
              ? 'Cercant dades...'
              : (state.errorMessage ?? 'Sense dades'));

    return CupertinoGlassContainer(
      borderRadius: 24,
      blurSigma: 26,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      backgroundColor: const Color(0x40141E2B),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: Alignment.bottomCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const PrecipExtension(),

            // Row 1: Header (Play/Pause button, Time & Context Badge, Live / Jump-to-Now button)
            Row(
              children: [
                // Play/Pause button with BouncyPressable spring scale
                BouncyPressable(
                  scaleDown: 0.90,
                  onTap: hasFrames ? () => notifier.togglePlay() : null,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: hasFrames
                          ? (state.isPlaying
                                ? const LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Color(0xFF2997FF),
                                      Color(0xFF0071E3),
                                    ],
                                  )
                                : LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Colors.white.withValues(alpha: 0.22),
                                      Colors.white.withValues(alpha: 0.08),
                                    ],
                                  ))
                          : null,
                      color: hasFrames ? null : Colors.white10,
                      border: Border.all(
                        color: state.isPlaying
                            ? const Color(0xFF60A5FA)
                            : Colors.white.withValues(alpha: 0.28),
                        width: 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: state.isPlaying
                              ? const Color(0xFF007AFF).withValues(alpha: 0.55)
                              : Colors.black.withValues(alpha: 0.22),
                          blurRadius: state.isPlaying ? 14 : 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: state.isWaitingToPlay
                        ? const Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Color(0xFF60A5FA),
                              ),
                            ),
                          )
                        : Icon(
                            state.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: hasFrames ? Colors.white : Colors.white30,
                            size: 28,
                          ),
                  ),
                ),
                const SizedBox(width: 12),

                // Timestamp & Dynamic Context Badge (-Xm, PRED. +Xm, or CARREGANT)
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
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                      if (state.isWaitingToPlay) ...[
                        const SizedBox(width: 8),
                        CupertinoCrystalPill(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6.5,
                            vertical: 2,
                          ),
                          backgroundColor: const Color(0xFF0084FF)
                              .withValues(alpha: 0.18),
                          borderColor: const Color(0xFF0084FF)
                              .withValues(alpha: 0.5),
                          borderRadius: 6,
                          child: Text(
                            'CARREGANT ${(state.preloadProgress * 100).round()}%',
                            style: const TextStyle(
                              color: Color(0xFF90CAF9),
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ] else if (offsetBadgeText.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        CupertinoCrystalPill(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6.5,
                            vertical: 2,
                          ),
                          backgroundColor: isPrediction
                              ? const Color(0x33A855F7)
                              : Colors.white.withValues(alpha: 0.1),
                          borderColor: isPrediction
                              ? const Color(0x80A855F7)
                              : Colors.white24,
                          glowColor: isPrediction
                              ? const Color(0xFFA855F7)
                              : null,
                          borderRadius: 6,
                          child: Text(
                            offsetBadgeText,
                            style: TextStyle(
                              color: isPrediction
                                  ? const Color(0xFFD8B4FE)
                                  : Colors.white70,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Right side: Dedicated "Ara" jump button when moved, or "En directe" live badge
                if (hasFrames && !isAtNow && lastObsIdx != -1)
                  Tooltip(
                    message: 'Tornar al moment actual',
                    child: CupertinoCrystalPill(
                      onTap: () {
                        if (state.isPlaying) notifier.togglePlay(false);
                        notifier.setIndex(lastObsIdx);
                      },
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      backgroundColor: const Color(0xFF007AFF)
                          .withValues(alpha: 0.22),
                      borderColor: const Color(0xFF007AFF)
                          .withValues(alpha: 0.7),
                      glowColor: const Color(0xFF007AFF),
                      borderRadius: 20,
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.replay_rounded,
                            size: 14,
                            color: Color(0xFF60A5FA),
                          ),
                          SizedBox(width: 5),
                          Text(
                            'Ara',
                            style: TextStyle(
                              color: Color(0xFF90CAF9),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (isAtNow)
                  CupertinoCrystalPill(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    backgroundColor: const Color(0xFF007AFF)
                        .withValues(alpha: 0.16),
                    borderColor: const Color(0xFF007AFF)
                        .withValues(alpha: 0.45),
                    borderRadius: 20,
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _PulsingLiveDot(),
                        SizedBox(width: 6),
                        Text(
                          'En directe',
                          style: TextStyle(
                            color: Color(0xFF90CAF9),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),

            // Row 2: Full-width Slider Track with custom shape
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 5.5,
                trackShape: PredictionSliderTrackShape(
                  splitFraction: splitFraction,
                  observationActiveColor: const Color(0xFF007AFF),
                  predictionActiveColor: const Color(0xFFA855F7),
                  observationInactiveColor: Colors.white.withValues(
                    alpha: 0.16,
                  ),
                  predictionInactiveColor: const Color(0x38A855F7),
                  dividerColor: Colors.white,
                ),
                thumbShape: LiquidCrystalThumbShape(
                  enabledThumbRadius: 11.5,
                  thumbColor: isPrediction
                      ? const Color(0xFFE879F9)
                      : Colors.white,
                ),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 22),
                activeTrackColor: const Color(0xFF007AFF),
                inactiveTrackColor: Colors.white24,
                thumbColor: isPrediction
                    ? const Color(0xFFE879F9)
                    : Colors.white,
                overlayColor:
                    (isPrediction
                            ? const Color(0xFFA855F7)
                            : const Color(0xFF007AFF))
                        .withValues(alpha: 0.2),
              ),
              child: Slider(
                value: hasFrames
                    ? state.currentIndex.toDouble().clamp(
                        0.0,
                        (state.frames.length - 1).toDouble(),
                      )
                    : 0.0,
                allowedInteraction: SliderInteraction.slideThumb,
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

            // Row 3: Color-coded Range Indicators (Observation & Prediction)
            if (hasPredictionFrames)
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
                        SizedBox(width: 5),
                        Text(
                          'Observació',
                          style: TextStyle(
                            color: Color(0xFF90CAF9),
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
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
                        SizedBox(width: 5),
                        Text(
                          'Predicció (+1h)',
                          style: TextStyle(
                            color: Color(0xFFC084FC),
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PulsingLiveDot extends StatefulWidget {
  const _PulsingLiveDot();

  @override
  State<_PulsingLiveDot> createState() => _PulsingLiveDotState();
}

class _PulsingLiveDotState extends State<_PulsingLiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) {
        final val = _anim.value;
        return Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF007AFF),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF007AFF)
                    .withValues(alpha: 0.4 + val * 0.5),
                blurRadius: 3 + val * 5,
                spreadRadius: val * 1.5,
              ),
            ],
          ),
        );
      },
    );
  }
}
