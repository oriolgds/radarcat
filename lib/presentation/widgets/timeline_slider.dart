import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../providers/favorites_providers.dart';
import '../providers/location_providers.dart';
import '../providers/precipitation_providers.dart';
import '../providers/radar_providers.dart';
import '../providers/search_providers.dart';
import '../screens/municipal_forecast_screen.dart';
import '../screens/station_detail_screen.dart';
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
    canvas.drawRRect(RRect.fromRectAndRadius(trackRect, trackRadius), borderPaint);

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


class TimelinePlayerControls extends ConsumerWidget {
  final bool isLandscape;

  const TimelinePlayerControls({super.key, this.isLandscape = false});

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

    final effectiveLandscape = isLandscape;

    if (effectiveLandscape) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 500;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Row 1: Header (Play/Pause, Time, Range Indicators, Mode Switcher, Live badge)
              Row(
                children: [
              // Play/Pause button (compact 36x36)
              BouncyPressable(
                scaleDown: 0.90,
                onTap: hasFrames ? () => notifier.togglePlay() : null,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: hasFrames
                        ? (state.isPlaying
                            ? const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0xFF2997FF), Color(0xFF0071E3)],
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
                        blurRadius: state.isPlaying ? 10 : 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: state.isWaitingToPlay
                      ? const Center(
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.0,
                              color: Color(0xFF60A5FA),
                            ),
                          ),
                        )
                      : Icon(
                          state.isPlaying
                              ? CupertinoIcons.pause_fill
                              : CupertinoIcons.play_fill,
                          color: hasFrames ? Colors.white : Colors.white30,
                          size: 18,
                        ),
                ),
              ),
              const SizedBox(width: 8),

              // Timestamp & Dynamic Context Badge
              Flexible(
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
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    if (state.isWaitingToPlay) ...[
                      const SizedBox(width: 6),
                      CupertinoCrystalPill(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        backgroundColor: const Color(0xFF0084FF)
                            .withValues(alpha: 0.18),
                        borderColor: const Color(0xFF0084FF)
                            .withValues(alpha: 0.5),
                        borderRadius: 5,
                        child: Text(
                          '${(state.preloadProgress * 100).round()}%',
                          style: const TextStyle(
                            color: Color(0xFF90CAF9),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ] else if (offsetBadgeText.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      CupertinoCrystalPill(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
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
                        borderRadius: 5,
                        child: Text(
                          offsetBadgeText,
                          style: TextStyle(
                            color: isPrediction
                                ? const Color(0xFFD8B4FE)
                                : Colors.white70,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // Range indicators in landscape
              if (hasPredictionFrames) ...[
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: const BoxDecoration(
                        color: Color(0xFF0084FF),
                        shape: BoxShape.circle,
                      ),
                    ),
                    if (!isNarrow) ...[
                      const SizedBox(width: 3),
                      const Text(
                        'Obs.',
                        style: TextStyle(
                          color: Color(0xFF90CAF9),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(width: 5),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: const BoxDecoration(
                        color: Color(0xFFA855F7),
                        shape: BoxShape.circle,
                      ),
                    ),
                    if (!isNarrow) ...[
                      const SizedBox(width: 3),
                      const Text(
                        'Pred.',
                        style: TextStyle(
                          color: Color(0xFFC084FC),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ],

              const Spacer(),

              // Mode Switcher (Radar | Predicció) compact 28px
              _buildRadarPredictionSwitcher(context, ref, isLandscape: true),
              const SizedBox(width: 8),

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
                      horizontal: 9,
                      vertical: 4,
                    ),
                    backgroundColor: const Color(0xFF007AFF)
                        .withValues(alpha: 0.22),
                    borderColor: const Color(0xFF007AFF).withValues(alpha: 0.7),
                    glowColor: const Color(0xFF007AFF),
                    borderRadius: 16,
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          CupertinoIcons.arrow_counterclockwise,
                          size: 11,
                          color: Color(0xFF60A5FA),
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Ara',
                          style: TextStyle(
                            color: Color(0xFF90CAF9),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else if (isAtNow)
                CupertinoCrystalPill(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  backgroundColor: const Color(0xFF007AFF)
                      .withValues(alpha: 0.16),
                  borderColor: const Color(0xFF007AFF).withValues(alpha: 0.45),
                  borderRadius: 16,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _PulsingLiveDot(),
                      SizedBox(width: 5),
                      Text(
                        'En directe',
                        style: TextStyle(
                          color: Color(0xFF90CAF9),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),

          // Row 2: Full-width Slider Track with custom shape
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4.5,
              trackShape: PredictionSliderTrackShape(
                splitFraction: splitFraction,
                observationActiveColor: const Color(0xFF007AFF),
                predictionActiveColor: const Color(0xFFA855F7),
                observationInactiveColor: Colors.white.withValues(alpha: 0.16),
                predictionInactiveColor: const Color(0x38A855F7),
                dividerColor: Colors.white,
              ),
              thumbShape: LiquidCrystalThumbShape(
                enabledThumbRadius: 9.5,
                thumbColor: isPrediction ? const Color(0xFFE879F9) : Colors.white,
              ),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
              activeTrackColor: const Color(0xFF007AFF),
              inactiveTrackColor: Colors.white24,
              thumbColor: isPrediction ? const Color(0xFFE879F9) : Colors.white,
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
        ],
      );
    },
  );
}

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [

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
                                colors: [Color(0xFF2997FF), Color(0xFF0071E3)],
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
                              ? CupertinoIcons.pause_fill
                              : CupertinoIcons.play_fill,
                          color: hasFrames ? Colors.white : Colors.white30,
                          size: 26,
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
                    borderColor: const Color(0xFF007AFF).withValues(alpha: 0.7),
                    glowColor: const Color(0xFF007AFF),
                    borderRadius: 20,
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          CupertinoIcons.arrow_counterclockwise,
                          size: 13,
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
                  borderColor: const Color(0xFF007AFF).withValues(alpha: 0.45),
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
                observationInactiveColor: Colors.white.withValues(alpha: 0.16),
                predictionInactiveColor: const Color(0x38A855F7),
                dividerColor: Colors.white,
              ),
              thumbShape: LiquidCrystalThumbShape(
                enabledThumbRadius: 11.5,
                thumbColor: isPrediction ? const Color(0xFFE879F9) : Colors.white,
              ),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 22),
              activeTrackColor: const Color(0xFF007AFF),
              inactiveTrackColor: Colors.white24,
              thumbColor: isPrediction ? const Color(0xFFE879F9) : Colors.white,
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

          // Row 4: Mode Switcher (Radar | Predicció)
          const SizedBox(height: 8),
          _buildRadarPredictionSwitcher(context, ref),
        ],
      );
    }

  Widget _buildRadarPredictionSwitcher(BuildContext context, WidgetRef ref, {bool isLandscape = false}) {
    final trackRadius = isLandscape ? 18.0 : 24.0;
    final innerRadius = isLandscape ? 15.0 : 20.0;
    final trackHeight = isLandscape ? 36.0 : 48.0;
    final paddingVal = isLandscape ? 3.0 : 4.0;
    final iconSize = isLandscape ? 12.0 : 13.0;
    final fontSize = isLandscape ? 11.5 : 12.5;

    return RepaintBoundary(
      child: Container(
        height: trackHeight,
        padding: EdgeInsets.all(paddingVal),
        decoration: BoxDecoration(
          color: const Color(0x35141E2B),
          borderRadius: BorderRadius.circular(trackRadius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Directional specular border for the track well
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: SpecularBorderPainter(
                    borderRadius: trackRadius,
                    borderWidth: 0.8,
                    gradient: kAppleCardBorderGradient,
                  ),
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. Radar (active)
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(innerRadius),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF2997FF),
                        Color(0xFF0071E3),
                        Color(0xFF0051B3),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF007AFF).withValues(alpha: 0.55),
                        blurRadius: 14,
                        spreadRadius: 1,
                        offset: const Offset(0, 2),
                      ),
                      BoxShadow(
                        color: const Color(0xFF00D4FF).withValues(alpha: 0.35),
                        blurRadius: 8,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(innerRadius),
                    child: Stack(
                      children: [
                        // Top Bevel Specular Sheen
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: isLandscape ? 10 : 14,
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.white.withValues(alpha: 0.50),
                                  Colors.white.withValues(alpha: 0.05),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: isLandscape ? 12 : 16,
                            vertical: isLandscape ? 6 : 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                CupertinoIcons.dot_radiowaves_left_right,
                                size: iconSize,
                                color: Colors.white,
                              ),
                              SizedBox(width: isLandscape ? 4 : 6),
                              Text(
                                'Radar',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: fontSize,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                // 2. Predicció (inactive)
                BouncyPressable(
                  scaleDown: 0.94,
                  onTap: () {
                    HapticFeedback.lightImpact();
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
                  },
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isLandscape ? 12 : 16,
                      vertical: isLandscape ? 6 : 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(innerRadius),
                      color: Colors.transparent,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          CupertinoIcons.cloud_sun_fill,
                          size: iconSize,
                          color: Colors.white.withValues(alpha: 0.70),
                        ),
                        SizedBox(width: isLandscape ? 4 : 6),
                        Text(
                          'Predicció',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.75),
                            fontSize: fontSize,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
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
    );
    if (!WidgetsBinding.instance.runtimeType.toString().contains('Test')) {
      _anim.repeat(reverse: true);
    }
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

/// Liquid Crystal Control Dock & Station Details Morph Sheet.
///
/// When in standard radar playback mode, renders the sleek floating crystal dock.
/// When a location or weather station is tapped, provides an interactive 1:1 finger-tracked
/// sheet expansion that smoothly pulls up and converts into the full Station Detail screen.
class TimelineSlider extends ConsumerStatefulWidget {
  final bool useLateralLayout;
  final bool isLayerPanelOpen;

  const TimelineSlider({
    super.key,
    this.useLateralLayout = false,
    this.isLayerPanelOpen = false,
  });

  @override
  ConsumerState<TimelineSlider> createState() => _TimelineSliderState();
}

class _TimelineSliderState extends ConsumerState<TimelineSlider>
    with TickerProviderStateMixin {
  late final AnimationController _expandController;
  late final AnimationController _entranceController;
  late final AnimationController _heightController;
  late final ScrollController _detailScrollController;

  PointPrecipitationState? _lastKnownPrecipState;
  bool _isClosing = false;
  double _dragStartY = 0.0;
  bool _dragActionTriggered = false;
  double _dragStartValue = 0.0;
  bool _isCollapsing = false;
  final GlobalKey _timelineDockKey = GlobalKey();
  double _measuredTimelineDockHeight = 138.0;
  bool? _measuredHasPredictionFrames;

  @override
  void initState() {
    super.initState();
    _expandController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _expandController.addStatusListener((status) {
      if (status == AnimationStatus.dismissed ||
          status == AnimationStatus.completed) {
        _isCollapsing = false;
      }
    });
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      reverseDuration: const Duration(milliseconds: 240),
    );
    _heightController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    _detailScrollController = ScrollController();

    final initialTimeline = ref.read(timelineProvider);
    final hasPrediction = initialTimeline.frames.any((f) => f.isPrediction);
    _measuredTimelineDockHeight = widget.useLateralLayout
        ? 78.0
        : (hasPrediction ? 176.0 : 160.0);
    _measuredHasPredictionFrames = null;

    // Preserve open state if mounted with active precipitation point
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _updateTimelineDockHeight();
      final initialPrecip = ref.read(pointPrecipitationProvider);
      final hasInitial = initialPrecip.isLoading ||
          initialPrecip.result != null ||
          initialPrecip.errorMessage != null;
      if (hasInitial) {
        _entranceController.value = 1.0;
        if (initialPrecip.result != null) {
          _heightController.value = 1.0;
        }
      }
    });
  }

  void _updateTimelineDockHeight() {
    final renderBox =
        _timelineDockKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox != null && renderBox.hasSize) {
      final h = renderBox.size.height;
      final hasPred =
          ref.read(timelineProvider).frames.any((f) => f.isPrediction);
      if ((h - _measuredTimelineDockHeight).abs() > 0.5 ||
          _measuredHasPredictionFrames != hasPred) {
        if (mounted) {
          setState(() {
            _measuredTimelineDockHeight = h;
            _measuredHasPredictionFrames = hasPred;
          });
        }
      }
    }
  }

  @override
  void dispose() {
    _expandController.dispose();
    _entranceController.dispose();
    _heightController.dispose();
    _detailScrollController.dispose();
    super.dispose();
  }

  Future<void> _dismissSheet() async {
    if (_isClosing) return;
    _isClosing = true;
    HapticFeedback.lightImpact();
    if (_expandController.value > 0.05) {
      await _expandController.animateTo(
        0.0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
      );
    }
    await _entranceController.reverse();
    if (mounted) {
      ref.read(pointPrecipitationProvider.notifier).clear();
      ref.read(searchProvider.notifier).clearSearch();
      _lastKnownPrecipState = null;
    }
    _isClosing = false;
  }

  void _animateToExpanded() {
    if (_isCollapsing ||
        _expandController.value >= 0.99 ||
        _expandController.status == AnimationStatus.forward) {
      return;
    }
    HapticFeedback.lightImpact();
    _expandController.animateTo(
      1.0,
      duration: const Duration(milliseconds: 320),
      curve: const Cubic(0.16, 1.0, 0.3, 1.0),
    );
  }

  void _animateToCollapsed() {
    if (_isCollapsing ||
        _expandController.value <= 0.01 ||
        _expandController.status == AnimationStatus.reverse) {
      return;
    }
    _isCollapsing = true;
    HapticFeedback.lightImpact();
    _expandController.animateTo(
      0.0,
      duration: const Duration(milliseconds: 280),
      curve: const Cubic(0.16, 1.0, 0.3, 1.0),
    );
  }

  void _onDragStart(DragStartDetails details) {
    _dragStartY = details.globalPosition.dy;
    _dragStartValue = _expandController.value;
    _dragActionTriggered = false;
  }

  void _onDragUpdate(DragUpdateDetails details, double travelDistance) {
    if (_dragActionTriggered) return;
    final deltaY = _dragStartY - details.globalPosition.dy;
    // When dragging from expanded/details state, only allow collapsing down
    if (_dragStartValue > 0.80) {
      if (deltaY < -15.0) {
        _dragActionTriggered = true;
        _animateToCollapsed();
      }
    } else if (_dragStartValue < 0.20) {
      // When dragging from collapsed modal preview: swipe up expands, swipe down dismisses
      if (deltaY > 10.0) {
        _dragActionTriggered = true;
        _animateToExpanded();
      } else if (deltaY < -15.0) {
        _dragActionTriggered = true;
        _dismissSheet();
      }
    }
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_dragActionTriggered) {
      final velocity = details.primaryVelocity ?? 0.0;
      if (_dragStartValue > 0.80) {
        if (velocity > 60) {
          _dragActionTriggered = true;
          _animateToCollapsed();
        }
      } else if (_dragStartValue < 0.20) {
        if (velocity < -30) {
          _dragActionTriggered = true;
          _animateToExpanded();
        } else if (velocity > 60) {
          _dragActionTriggered = true;
          _dismissSheet();
        }
      }
    }
    _dragActionTriggered = false;
  }

  void _onDragCancel() {
    if (!_isCollapsing) {
      if (_expandController.value >= 0.5) {
        _animateToExpanded();
      } else {
        _animateToCollapsed();
      }
    }
    _dragActionTriggered = false;
  }

  Widget _buildLoadingIndicator() {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8.5),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF007AFF).withValues(alpha: 0.14),
            const Color(0xFF00C7FF).withValues(alpha: 0.06),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF00C7FF).withValues(alpha: 0.32),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF007AFF).withValues(alpha: 0.10),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF00D4FF)),
            ),
          ),
          SizedBox(width: 10),
          Flexible(
            child: Text(
              'Consultant dades del radar...',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Color(0xFFE0F2FE),
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorIndicator(String message) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFF453A).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFFF453A).withValues(alpha: 0.35),
          width: 0.8,
        ),
      ),
      child: Row(
        children: [
          const Icon(
            CupertinoIcons.exclamationmark_triangle_fill,
            size: 14,
            color: Color(0xFFFF6961),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFFFFB4AB),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactCardBody(
    BuildContext context,
    PointPrecipitationState state,
    double travelDistance,
    double entranceOpacity,
    double entranceT,
  ) {
    final hasResult = state.result != null;
    final isLoading = state.isLoading;
    final hasError = state.errorMessage != null;

    return SingleChildScrollView(
      physics: widget.useLateralLayout
          ? const BouncingScrollPhysics()
          : const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Dynamic Middle Section: smoothly unfolds and fades in with entranceT
          ClipRect(
            child: Align(
              alignment: Alignment.bottomCenter,
              heightFactor: entranceT,
              child: Opacity(
                opacity: entranceOpacity,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isLoading && !hasResult)
                      _buildLoadingIndicator()
                    else if (hasError && !hasResult)
                      _buildErrorIndicator(state.errorMessage!)
                    else if (hasResult) ...[
                      _buildSummaryRow(state),
                      const SizedBox(height: 4),
                      if (state.result!.series.isNotEmpty) ...[
                        SizedBox(
                          height: widget.useLateralLayout ? 42 : 54,
                          child: PrecipLineChart(series: state.result!.series),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          state.isRealStationData
                              ? "Dades reals d'estació automàtica XEMA (Meteocat)"
                              : "Estimació radar Meteocat (imatge cada 6 min)",
                          style: const TextStyle(
                            fontSize: 9.5,
                            color: Colors.white38,
                          ),
                        ),
                      ],
                      if (state.nearestStation != null) ...[
                        const SizedBox(height: 3),
                        Center(
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTap: _animateToExpanded,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    CupertinoIcons.chevron_compact_up,
                                    size: 14,
                                    color: Colors.white.withValues(alpha: 0.45),
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      'Llisca cap amunt per veure més detalls',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        letterSpacing: -0.1,
                                        color: Colors.white.withValues(alpha: 0.55),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final precipState = ref.watch(pointPrecipitationProvider);
    final hasActivePrecip = precipState.isLoading ||
        precipState.result != null ||
        precipState.errorMessage != null;

    final timelineConfig = ref.watch(
      timelineProvider.select((s) => (
        hasFrames: s.frames.isNotEmpty,
        hasPredictionFrames: s.frames.any((f) => f.isPrediction),
      )),
    );

    if (hasActivePrecip) {
      _lastKnownPrecipState = precipState;
    }

    final effectiveState = hasActivePrecip
        ? precipState
        : (_lastKnownPrecipState ?? precipState);

    ref.listen<TimelineState>(timelineProvider, (prev, next) {
      final prevHasPrediction =
          prev?.frames.any((f) => f.isPrediction) ?? false;
      final nextHasPrediction = next.frames.any((f) => f.isPrediction);
      final prevCount = prev?.frames.length ?? 0;
      final nextCount = next.frames.length;
      if (prevHasPrediction != nextHasPrediction || prevCount != nextCount) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _updateTimelineDockHeight();
        });
      }
    });

    ref.listen<PointPrecipitationState>(pointPrecipitationProvider, (prev, next) {
      final hadPrecip = prev != null &&
          (prev.isLoading || prev.result != null || prev.errorMessage != null);
      final hasNow =
          next.isLoading || next.result != null || next.errorMessage != null;

      if (!hadPrecip && hasNow) {
        HapticFeedback.lightImpact();
        _expandController.value = 0.0;
        _entranceController.forward(from: 0.0);
        if (next.result != null) {
          _heightController.value = 1.0;
        } else {
          _heightController.value = 0.0;
        }
      } else if (hadPrecip && hasNow) {
        if (prev.result == null && next.result != null) {
          _heightController.animateTo(
            1.0,
            duration: const Duration(milliseconds: 340),
            curve: const Cubic(0.16, 1.0, 0.3, 1.0),
          );
        } else if (prev.result != null && next.result == null && next.isLoading) {
          _heightController.animateTo(
            0.0,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
          );
        }
      } else if (hadPrecip && !hasNow) {
        if (!_isClosing && _entranceController.value > 0.0) {
          _dismissSheet();
        }
      }
    });

    final mq = MediaQuery.of(context);
    final collapsedMarginLeft = widget.useLateralLayout ? 80.0 : 14.0;
    final collapsedMarginRight =
        (widget.useLateralLayout && widget.isLayerPanelOpen) ? 370.0 : 14.0;
    final collapsedMarginBottom =
        (widget.useLateralLayout ? 8.0 : 12.0) + mq.padding.bottom;

    final isModalVisible = hasActivePrecip || _entranceController.value > 0.001;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateTimelineDockHeight();
    });

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : mq.size.height;

        return AnimatedBuilder(
          animation: Listenable.merge([
            _expandController,
            _entranceController,
            _heightController,
          ]),
          builder: (context, _) {
            final t = _expandController.value;
            final entranceT = const Cubic(0.16, 1.0, 0.3, 1.0)
                .transform(_entranceController.value);
            final entranceOpacity = entranceT.clamp(0.0, 1.0);

            final hasChart = effectiveState.result != null &&
                effectiveState.result!.series.isNotEmpty;
            final targetLoadedHeight = widget.useLateralLayout
                ? (hasChart ? 165.0 : 110.0)
                : (hasChart ? 215.0 : 135.0);
            final loadingHeight = widget.useLateralLayout ? 85.0 : 120.0;

            final heightT = const Cubic(0.16, 1.0, 0.3, 1.0)
                .transform(_heightController.value);
            final targetHeight =
                lerpDouble(loadingHeight, targetLoadedHeight, heightT)!;
            final modalHeight =
                isModalVisible ? lerpDouble(0.0, targetHeight, entranceT)! : 0.0;

            final bool measurementMatchesPrediction =
                _measuredHasPredictionFrames == timelineConfig.hasPredictionFrames;
            final defaultDockHeight = widget.useLateralLayout
                ? 78.0
                : (timelineConfig.hasPredictionFrames ? 176.0 : 160.0);
            final minValidHeight = widget.useLateralLayout ? 50.0 : 100.0;
            final dockHeight = (measurementMatchesPrediction &&
                    _measuredTimelineDockHeight > minValidHeight)
                ? _measuredTimelineDockHeight
                : defaultDockHeight;
            final combinedHeight = dockHeight + modalHeight;

            final collapsedTop = (totalHeight -
                    collapsedMarginBottom -
                    combinedHeight)
                .clamp(0.0, totalHeight);
            final travelDistance = (totalHeight -
                    targetHeight -
                    collapsedMarginBottom -
                    dockHeight)
                .clamp(0.0, totalHeight);

            final currentTop = lerpDouble(collapsedTop, 0.0, t)!;
            final currentLeft = lerpDouble(collapsedMarginLeft, 0.0, t)!;
            final currentRight = lerpDouble(collapsedMarginRight, 0.0, t)!;
            final currentBottom = lerpDouble(collapsedMarginBottom, 0.0, t)!;
            final currentTopRadius = lerpDouble(24.0, 0.0, t)!;
            final currentBottomRadius = lerpDouble(24.0, 0.0, t)!;
            final topPadding = lerpDouble(8.0, mq.padding.top + 6.0, t)!;

            return Stack(
              clipBehavior: Clip.none,
              children: [
                // 1. Scrim backdrop when pulling up or expanded
                if (isModalVisible && t > 0.01)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _animateToCollapsed,
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.45 * t),
                      ),
                    ),
                  ),

                // 2. The Unified Liquid Crystal Glass Block (Dock + Modal as ONE sculpted envelope)
                Positioned(
                  top: currentTop,
                  left: currentLeft,
                  right: currentRight,
                  bottom: currentBottom,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: widget.useLateralLayout && t < 0.5
                            ? 680
                            : double.infinity,
                      ),
                      child: CupertinoGlassContainer(
                        borderRadius: 24,
                        customBorderRadius: BorderRadius.vertical(
                          top: Radius.circular(currentTopRadius),
                          bottom: Radius.circular(currentBottomRadius),
                        ),
                        blurSigma: lerpDouble(12.0, 0.0, t)!,
                        backgroundColor: t < 0.5
                            ? Color.lerp(
                                const Color(0x60141E2B),
                                const Color(0xFF142032),
                                t * 2,
                              )
                            : null,
                        backgroundGradient: t >= 0.5
                            ? LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color.lerp(
                                    const Color(0xFF18283E),
                                    const Color(0xFF142032),
                                    (t - 0.5) * 2,
                                  )!,
                                  Color.lerp(
                                    const Color(0xFF101C2B),
                                    const Color(0xFF0C131D),
                                    (t - 0.5) * 2,
                                  )!,
                                  Color.lerp(
                                    const Color(0xFF0A121C),
                                    const Color(0xFF080D14),
                                    (t - 0.5) * 2,
                                  )!,
                                ],
                              )
                            : null,
                        borderGradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Colors.white.withValues(
                              alpha: (0.35 * (1.0 - t)).clamp(0.0, 0.35),
                            ),
                            Colors.white.withValues(
                              alpha: (0.08 * (1.0 - t)).clamp(0.0, 0.08),
                            ),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: (0.35 * (1.0 - t * 0.4)).clamp(0.0, 0.35),
                            ),
                            blurRadius: lerpDouble(24.0, 0.0, t)!,
                            offset: Offset(0, lerpDouble(6.0, 0.0, t)!),
                          ),
                        ],
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            // Layer A: Stationary Timeline Player Controls (rock-solid at bottom)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: Opacity(
                                opacity: (1.0 - t * 2.8).clamp(0.0, 1.0),
                                child: IgnorePointer(
                                  ignoring: t > 0.05,
                                  child: Container(
                                    key: _timelineDockKey,
                                    padding: EdgeInsets.fromLTRB(
                                      14,
                                      widget.useLateralLayout ? 6 : 12,
                                      14,
                                      widget.useLateralLayout ? 6 : 10,
                                    ),
                                    child: TimelinePlayerControls(
                                      isLandscape: widget.useLateralLayout,
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // Layer B: Seamless Upper Modal Section (Header + Compact / Full Details)
                            if (isModalVisible)
                              Positioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                bottom: lerpDouble(dockHeight, 0.0, t)!,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    // Pinned Top Drag Handle & Header Row
                                    GestureDetector(
                                      behavior: HitTestBehavior.translucent,
                                      onVerticalDragStart: _onDragStart,
                                      onVerticalDragUpdate: (d) =>
                                          _onDragUpdate(d, travelDistance),
                                      onVerticalDragEnd: _onDragEnd,
                                      onVerticalDragCancel: _onDragCancel,
                                      child: ClipRect(
                                        child: Align(
                                          alignment: Alignment.bottomCenter,
                                          heightFactor: entranceT,
                                          child: Padding(
                                            padding: EdgeInsets.fromLTRB(
                                              14,
                                              topPadding * entranceT,
                                              14,
                                              6,
                                            ),
                                            child: Opacity(
                                              opacity: entranceOpacity,
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  // Grab handle pill
                                                  Center(
                                                    child: Container(
                                                      width: 38,
                                                      height: 4.0,
                                                      margin: const EdgeInsets.only(bottom: 6),
                                                      decoration: BoxDecoration(
                                                        color: Colors.white
                                                            .withValues(alpha: 0.28),
                                                        borderRadius:
                                                            BorderRadius.circular(2.0),
                                                      ),
                                                    ),
                                                  ),
                                                  // Header Row: Gem + Titles + Action Pills
                                                  _buildPinnedHeaderRow(
                                                    context,
                                                    effectiveState,
                                                    t,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),

                                    // Morphing Body: Compact Preview vs Full StationDetailView
                                    Expanded(
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.translucent,
                                        onVerticalDragStart:
                                            t < 0.99 ? _onDragStart : null,
                                        onVerticalDragUpdate: t < 0.99
                                            ? (d) => _onDragUpdate(
                                                d, travelDistance)
                                            : null,
                                        onVerticalDragEnd:
                                            t < 0.99 ? _onDragEnd : null,
                                        onVerticalDragCancel:
                                            t < 0.99 ? _onDragCancel : null,
                                        child: Stack(
                                          children: [
                                            // 1. Compact View (Preview only)
                                            if (t < 0.45)
                                              Positioned.fill(
                                                child: Opacity(
                                                  opacity: ((0.45 - t) / 0.45)
                                                      .clamp(0.0, 1.0),
                                                  child: IgnorePointer(
                                                    ignoring: t > 0.05,
                                                    child: _buildCompactCardBody(
                                                      context,
                                                      effectiveState,
                                                      travelDistance,
                                                      entranceOpacity,
                                                      entranceT,
                                                    ),
                                                  ),
                                                ),
                                              ),

                                            // 2. Full Station Detail View
                                            if (t >= 0.15 &&
                                                effectiveState.nearestStation != null)
                                              Positioned.fill(
                                                child: Opacity(
                                                  opacity: ((t - 0.15) / 0.85)
                                                      .clamp(0.0, 1.0),
                                                  child: IgnorePointer(
                                                    ignoring: t < 0.99,
                                                    child: NotificationListener<
                                                        ScrollNotification>(
                                                      onNotification:
                                                          (notification) {
                                                        // Prevent multi-firing / vibration storm
                                                        if (_isCollapsing ||
                                                            _expandController.status ==
                                                                AnimationStatus.reverse ||
                                                            _expandController.value <
                                                                0.95) {
                                                          return false;
                                                        }
                                                        if (notification
                                                                is OverscrollNotification &&
                                                            notification
                                                                    .overscroll <
                                                                -45) {
                                                          _animateToCollapsed();
                                                        } else if (notification
                                                                is ScrollUpdateNotification &&
                                                            notification
                                                                    .metrics.pixels <
                                                                -70) {
                                                          _animateToCollapsed();
                                                        }
                                                        return false;
                                                      },
                                                      child: StationDetailView(
                                                        station: effectiveState
                                                            .nearestStation!,
                                                        distanceKm: effectiveState
                                                            .stationDistanceKm,
                                                        initialDetails:
                                                            effectiveState
                                                                .stationDetails,
                                                        showHeader: false,
                                                        scrollController:
                                                            _detailScrollController,
                                                        physics: t >= 0.99
                                                            ? const BouncingScrollPhysics()
                                                            : const NeverScrollableScrollPhysics(),
                                                        onClose:
                                                            _animateToCollapsed,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildPinnedHeaderRow(
    BuildContext context,
    PointPrecipitationState state,
    double t,
  ) {
    final favoritesAsync = ref.watch(favoritesStreamProvider);
    final favoritesController = ref.read(favoritesControllerProvider);

    final point = state.tappedPoint;
    final isFavorite = point != null &&
        favoritesAsync.value?.any(
          (f) =>
              (f.latitude - point.latitude).abs() < 0.005 &&
              (f.longitude - point.longitude).abs() < 0.005,
        ) == true;

    final locationName = (state.locationName != null && state.locationName!.isNotEmpty)
        ? state.locationName!
        : 'Punt al mapa';

    final totalMm = state.result != null
        ? (state.result!.totalMm as num).toDouble()
        : 0.0;
    final hasRain = totalMm > 0.05;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Liquid Crystal Location Gem
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: hasRain
                  ? const [Color(0x50007AFF), Color(0x200051B3)]
                  : const [Color(0x35007AFF), Color(0x120051B3)],
            ),
            border: Border.all(
              color: const Color(0x8060A5FA),
              width: 0.8,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF007AFF).withValues(alpha: 0.25),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Center(
            child: Icon(
              hasRain ? CupertinoIcons.drop_fill : CupertinoIcons.location_fill,
              color: const Color(0xFF60A5FA),
              size: 15,
            ),
          ),
        ),
        const SizedBox(width: 10),

        // Title and Station Subtitle (tap to expand/collapse when station exists)
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (state.nearestStation != null) {
                if (t > 0.05) {
                  _animateToCollapsed();
                } else {
                  _animateToExpanded();
                }
              }
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  locationName,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: Colors.white,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  state.nearestStation != null
                      ? 'Estació: ${state.nearestStation!.name}${state.stationDistanceKm != null && state.stationDistanceKm! > 0.1 ? ' (a ${state.stationDistanceKm!.toStringAsFixed(1)} km)' : ''}'
                      : (point != null
                          ? '${point.latitude.toStringAsFixed(3)}° N, ${point.longitude.toStringAsFixed(3)}° E'
                          : 'Radar Meteocat'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: Colors.white54,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),

        // Action Buttons: Favorite, Chevron, Close
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (point != null)
              CupertinoCrystalPill(
                padding: const EdgeInsets.all(6),
                borderRadius: 10,
                backgroundColor: isFavorite
                    ? const Color(0xFFF5A623).withValues(alpha: 0.22)
                    : Colors.white.withValues(alpha: 0.08),
                borderColor: isFavorite
                    ? const Color(0xFFF5A623).withValues(alpha: 0.5)
                    : Colors.white.withValues(alpha: 0.16),
                glowColor: isFavorite ? const Color(0xFFF5A623) : null,
                onTap: () async {
                  HapticFeedback.lightImpact();
                  String name;
                  String displayName;
                  if (state.locationName != null && state.locationName!.isNotEmpty) {
                    name = state.locationName!;
                    displayName = state.locationName!;
                  } else {
                    final searchUseCase = ref.read(searchLocationUseCaseProvider);
                    final resolved = await searchUseCase.reverseGeocode(
                      point.latitude,
                      point.longitude,
                    );
                    name = resolved.name;
                    displayName = resolved.displayName;
                  }
                  final added = await favoritesController.toggleFavorite(
                    name: name,
                    displayName: displayName,
                    latitude: point.latitude,
                    longitude: point.longitude,
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: const Color(0xF218202A),
                        content: Text(
                          added
                              ? 'Afegit "$name" als preferits'
                              : 'Eliminat "$name" dels preferits',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        duration: const Duration(seconds: 2),
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(
                            color: Colors.white24,
                            width: 0.8,
                          ),
                        ),
                      ),
                    );
                  }
                },
                child: Icon(
                  isFavorite ? CupertinoIcons.star_fill : CupertinoIcons.star,
                  size: 15,
                  color: isFavorite ? const Color(0xFFF5A623) : Colors.white70,
                ),
              ),
            const SizedBox(width: 6),

            // Chevron Button: expands if collapsed, collapses if expanded
            if (state.nearestStation != null) ...[
              CupertinoCrystalPill(
                padding: const EdgeInsets.all(6),
                borderRadius: 10,
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                borderColor: Colors.white.withValues(alpha: 0.16),
                onTap: () {
                  if (t > 0.05) {
                    _animateToCollapsed();
                  } else {
                    _animateToExpanded();
                  }
                },
                child: Icon(
                  t > 0.5 ? CupertinoIcons.chevron_down : CupertinoIcons.chevron_up,
                  size: 15,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(width: 6),
            ],

            // Close button: collapses if expanded, dismisses with smooth exit animation if collapsed
            CupertinoCrystalPill(
              padding: const EdgeInsets.all(6),
              borderRadius: 10,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
              borderColor: Colors.white.withValues(alpha: 0.16),
              onTap: () {
                if (t > 0.05) {
                  _animateToCollapsed();
                } else {
                  _dismissSheet();
                }
              },
              child: const Icon(
                CupertinoIcons.xmark,
                size: 15,
                color: Colors.white70,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSummaryRow(PointPrecipitationState state) {
    final totalMm = (state.result!.totalMm as num).toDouble();
    final hasRain = totalMm > 0.05;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              totalMm.toStringAsFixed(1),
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: Color(0xFF00D4FF),
              ),
            ),
            const SizedBox(width: 3),
            const Text(
              'mm',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.white70,
              ),
            ),
          ],
        ),
        const SizedBox(width: 8),

        // Live Weather Intensity Badge
        Flexible(
          child: CupertinoCrystalPill(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
            backgroundColor: hasRain
                ? const Color(0xFF007AFF).withValues(alpha: 0.22)
                : Colors.white.withValues(alpha: 0.08),
            borderColor: hasRain
                ? const Color(0xFF007AFF).withValues(alpha: 0.6)
                : Colors.white.withValues(alpha: 0.14),
            glowColor: hasRain ? const Color(0xFF007AFF) : null,
            borderRadius: 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  hasRain
                      ? CupertinoIcons.drop_fill
                      : CupertinoIcons.cloud_sun_fill,
                  size: 12,
                  color: hasRain
                      ? const Color(0xFF60A5FA)
                      : Colors.white60,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    formatPrecipIntensity(totalMm),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: hasRain
                          ? const Color(0xFF90CAF9)
                          : Colors.white70,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

