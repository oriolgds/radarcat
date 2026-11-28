import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../core/theme/app_glass_theme.dart';
import '../../data/models/radar_frame.dart';
import '../providers/favorites_providers.dart';
import '../providers/location_providers.dart';
import '../providers/precipitation_providers.dart';
import '../providers/radar_providers.dart';
import '../providers/search_providers.dart';
import '../screens/municipal_forecast_screen.dart';
import '../screens/station_detail_screen.dart';
import 'cupertino_glass.dart';
import 'precip_bottom_sheet.dart';

/// Chrono-Scrubber track painter that renders a precision meteorological
/// rule of rounded vertical ticks, contrasting past observations with future nowcasting.
class _RadarChronoTrackPainter extends CustomPainter {
  final List<RadarFrame> frames;
  final int currentIndex;
  final int lastObservationIndex;

  _RadarChronoTrackPainter({
    required this.frames,
    required this.currentIndex,
    required this.lastObservationIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const horizontalPadding = 14.0;
    final usableWidth = size.width - 2 * horizontalPadding;
    if (usableWidth <= 0) return;

    if (frames.isEmpty) {
      // Subtle conduit groove placeholder while loading
      final groovePaint = Paint()..color = Colors.white.withValues(alpha: 0.08);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(horizontalPadding, size.height / 2 - 2, usableWidth, 4),
          const Radius.circular(2),
        ),
        groovePaint,
      );
      return;
    }

    final n = frames.length;
    final spacing = n > 1 ? usableWidth / (n - 1) : 0.0;
    const yCenter = 21.0;

    for (int i = 0; i < n; i++) {
      final tickX = horizontalPadding + i * spacing;
      final isObs = lastObservationIndex == -1 || i <= lastObservationIndex;
      final isNowFrame = i == lastObservationIndex;
      final isActive = i <= currentIndex;

      if (isNowFrame) {
        // "ARA" Boundary Tick: Taller separator
        const tickWidth = 3.0;
        const tickHeight = 22.0;
        final tickRect = Rect.fromCenter(
          center: Offset(tickX, yCenter),
          width: tickWidth,
          height: tickHeight,
        );
        final paint = Paint();
        if (isActive) {
          paint.shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF38BDF8), Color(0xFF0284C7)],
          ).createShader(tickRect);
        } else {
          paint.color = Colors.white.withValues(alpha: 0.45);
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(tickRect, const Radius.circular(2.0)),
          paint,
        );

        // Micro-label "ARA" above the separator
        final araTp = TextPainter(
          text: TextSpan(
            text: 'ARA',
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
              color: isActive ? const Color(0xFF38BDF8) : Colors.white70,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        araTp.paint(canvas, Offset(tickX - araTp.width / 2, 0.0));
      } else if (isObs) {
        // Observation ticks (past): rounded solid bars
        const tickWidth = 2.5;
        const tickHeight = 15.0;
        final tickRect = Rect.fromCenter(
          center: Offset(tickX, yCenter),
          width: tickWidth,
          height: tickHeight,
        );
        final paint = Paint();
        if (isActive) {
          paint.shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF38BDF8), Color(0xFF0284C7)],
          ).createShader(tickRect);
        } else {
          paint.color = Colors.white.withValues(alpha: 0.25);
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(tickRect, const Radius.circular(2.0)),
          paint,
        );
      } else {
        // Prediction ticks (+1h): Two-segment vertical bars
        const tickWidth = 2.5;
        const segHeight = 6.0;
        const gap = 3.0;
        final topRect = Rect.fromLTWH(
          tickX - tickWidth / 2,
          yCenter - segHeight - gap / 2,
          tickWidth,
          segHeight,
        );
        final bottomRect = Rect.fromLTWH(
          tickX - tickWidth / 2,
          yCenter + gap / 2,
          tickWidth,
          segHeight,
        );
        final paint = Paint();
        if (isActive) {
          paint.shader =
              const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFC084FC), Color(0xFFA855F7)],
              ).createShader(
                Rect.fromLTRB(
                  topRect.left,
                  topRect.top,
                  topRect.right,
                  bottomRect.bottom,
                ),
              );
        } else {
          paint.color = const Color(0xFFA855F7).withValues(alpha: 0.30);
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(topRect, const Radius.circular(1.5)),
          paint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(bottomRect, const Radius.circular(1.5)),
          paint,
        );
      }

      // Time marks every 5 frames (30 min)
      if (i % 5 == 0) {
        final local = frames[i].dateUtc.toLocal();
        final timeStr =
            '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
        final tp = TextPainter(
          text: TextSpan(
            text: timeStr,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.50),
              fontSize: 9.5,
              fontWeight: FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        final xPos = (tickX - tp.width / 2).clamp(
          2.0,
          size.width - tp.width - 2.0,
        );
        tp.paint(canvas, Offset(xPos, 34.0));
      }
    }

    // Playhead Cursor (Lens Pill)
    if (currentIndex >= 0 && currentIndex < n) {
      final playheadX = (horizontalPadding + currentIndex * spacing).clamp(
        horizontalPadding,
        size.width - horizontalPadding,
      );
      final isPrediction =
          lastObservationIndex != -1 && currentIndex > lastObservationIndex;
      final lensColor = isPrediction
          ? const Color(0xFFA855F7)
          : const Color(0xFF38BDF8);

      const lensWidth = 6.0;
      const lensHeight = 24.0;
      final lensRect = Rect.fromCenter(
        center: Offset(playheadX, yCenter),
        width: lensWidth,
        height: lensHeight,
      );

      // Ambient glow shadow
      final glowPaint = Paint()
        ..color = lensColor.withValues(alpha: 0.80)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          lensRect.inflate(1.5),
          const Radius.circular(4.0),
        ),
        glowPaint,
      );

      // Pure white lens body
      final bodyPaint = Paint()..color = Colors.white;
      canvas.drawRRect(
        RRect.fromRectAndRadius(lensRect, const Radius.circular(3.0)),
        bodyPaint,
      );

      // Specular rim
      final rimPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.95)
        ..strokeWidth = 0.8
        ..style = PaintingStyle.stroke;
      canvas.drawRRect(
        RRect.fromRectAndRadius(lensRect, const Radius.circular(3.0)),
        rimPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RadarChronoTrackPainter oldDelegate) {
    return oldDelegate.currentIndex != currentIndex ||
        oldDelegate.lastObservationIndex != lastObservationIndex ||
        oldDelegate.frames.length != frames.length ||
        oldDelegate.frames != frames;
  }
}

/// Meteorological Chrono-Scrubber widget with touch and drag interactions.
class RadarChronoScrubber extends ConsumerStatefulWidget {
  final double height;
  final bool isLandscape;

  const RadarChronoScrubber({
    super.key,
    this.height = 46.0,
    this.isLandscape = false,
  });

  @override
  ConsumerState<RadarChronoScrubber> createState() =>
      _RadarChronoScrubberState();
}

class _RadarChronoScrubberState extends ConsumerState<RadarChronoScrubber> {
  int? _lastHapticIndex;

  void _handleScrub(
    double localX,
    double totalWidth,
    int frameCount,
    int currentIndex,
  ) {
    if (frameCount <= 1) return;
    const horizontalPadding = 14.0;
    final usableWidth = totalWidth - 2 * horizontalPadding;
    if (usableWidth <= 0) return;

    final fraction = ((localX - horizontalPadding) / usableWidth).clamp(
      0.0,
      1.0,
    );
    final newIndex = (fraction * (frameCount - 1)).round().clamp(
      0,
      frameCount - 1,
    );

    if (newIndex != currentIndex) {
      if (_lastHapticIndex != newIndex) {
        _lastHapticIndex = newIndex;
        HapticFeedback.selectionClick();
      }
      final notifier = ref.read(timelineProvider.notifier);
      final isPlaying = ref.read(timelineProvider).isPlaying;
      if (isPlaying) {
        notifier.togglePlay(false);
      }
      notifier.setIndex(newIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    final timelineState = ref.watch(timelineProvider);
    final frames = timelineState.frames;
    final currentIndex = timelineState.currentIndex;
    final lastObsIdx = timelineState.lastObservationIndex;

    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (details) {
            _handleScrub(
              details.localPosition.dx,
              constraints.maxWidth,
              frames.length,
              currentIndex,
            );
          },
          onHorizontalDragUpdate: (details) {
            _handleScrub(
              details.localPosition.dx,
              constraints.maxWidth,
              frames.length,
              currentIndex,
            );
          },
          onTapDown: (details) {
            _handleScrub(
              details.localPosition.dx,
              constraints.maxWidth,
              frames.length,
              currentIndex,
            );
          },
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size(constraints.maxWidth, widget.height),
              painter: _RadarChronoTrackPainter(
                frames: frames,
                currentIndex: currentIndex,
                lastObservationIndex: lastObsIdx,
              ),
            ),
          ),
        );
      },
    );
  }
}

class TimelinePlayerControls extends ConsumerWidget {
  final bool isLandscape;

  const TimelinePlayerControls({super.key, this.isLandscape = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(timelineProvider);
    final notifier = ref.read(timelineProvider.notifier);

    final hasFrames = state.frames.isNotEmpty;
    final currentFrame = state.currentFrame;
    final isPrediction = currentFrame?.isPrediction ?? false;
    final lastObsIdx = state.lastObservationIndex;
    final isAtNow =
        hasFrames && lastObsIdx != -1 && state.currentIndex == lastObsIdx;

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

    final predictionOffsetMinutes =
        currentFrame?.predictionOffsetMinutes ??
        ((isPrediction && lastObsFrame != null && currentFrame != null)
            ? currentFrame.dateUtc.difference(lastObsFrame.dateUtc).inMinutes
            : null);

    // Time display: if from today, show only HH:mm. Else dd/MM HH:mm
    final String timeText;
    if (currentFrame != null) {
      final local = currentFrame.dateUtc.toLocal();
      final now = DateTime.now();
      final isToday =
          local.year == now.year &&
          local.month == now.month &&
          local.day == now.day;
      final hhmm =
          '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
      timeText = isToday
          ? hhmm
          : '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')} $hhmm';
    } else {
      timeText = state.isLoading
          ? 'Cercant dades...'
          : (state.errorMessage ?? 'Sense dades');
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Row 1: Smart Header (Play/Pause, Tabular Time & Context, Jump to Now)
        Row(
          children: [
            // Liquid crystal circular Play/Pause gem (38x38): deep refraction
            // index, tight specular and chromatic dispersion at the bevel.
            BouncyPressable(
              scaleDown: 0.90,
              onTap: hasFrames ? () => notifier.togglePlay() : null,
              child: Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(shape: BoxShape.circle),
                child: ClipOval(
                  child: AdaptiveGlass(
                    shape: const LiquidOval(),
                    settings: AppGlassTheme.crystalGem(),
                    quality: AppGlassTheme.platformDefaultQuality,
                    platformViewBackdrop: true,
                    allowElevation: true,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: state.isPlaying
                            ? const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0xFF2997FF), Color(0xFF0071E3)],
                              )
                            : LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Colors.white.withValues(alpha: 0.10),
                                  Colors.white.withValues(alpha: 0.02),
                                ],
                              ),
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
                          : Center(
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 200),
                                transitionBuilder: (child, anim) =>
                                    ScaleTransition(scale: anim, child: child),
                                child: Icon(
                                  state.isPlaying
                                      ? CupertinoIcons.pause_fill
                                      : CupertinoIcons.play_fill,
                                  key: ValueKey(state.isPlaying),
                                  color: hasFrames
                                      ? Colors.white
                                      : Colors.white30,
                                  size: 18,
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),

            // Time & Dynamic Context / Offset
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    timeText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 1),
                  if (state.isWaitingToPlay)
                    Text(
                      'CARREGANT ${(state.preloadProgress * 100).round()}%',
                      style: const TextStyle(
                        color: Color(0xFF90CAF9),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                    )
                  else if (isAtNow)
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _PulsingLiveDot(),
                        SizedBox(width: 5),
                        Text(
                          'EN DIRECTE',
                          style: TextStyle(
                            color: Color(0xFF90CAF9),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    )
                  else if (isPrediction)
                    Text(
                      'En +${predictionOffsetMinutes ?? 0} min · Previsió',
                      style: const TextStyle(
                        color: Color(0xFFD8B4FE),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  else
                    Text(
                      'Fa ${pastOffsetMinutes ?? 0} min · Observació',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.60),
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
            ),

            // Right side: Compact "Tornar a Ara" jump button when moved to past/future
            if (hasFrames && !isAtNow && lastObsIdx != -1)
              BouncyPressable(
                scaleDown: 0.94,
                onTap: () {
                  if (state.isPlaying) notifier.togglePlay(false);
                  notifier.setIndex(lastObsIdx);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: const Color(0xFF007AFF).withValues(alpha: 0.20),
                    border: Border.all(
                      color: const Color(0xFF007AFF).withValues(alpha: 0.65),
                      width: 0.8,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF007AFF).withValues(alpha: 0.35),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.arrow_counterclockwise,
                        size: 12,
                        color: Color(0xFF60A5FA),
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Tornar a Ara',
                        style: TextStyle(
                          color: Color(0xFF90CAF9),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),

        const SizedBox(height: 10),

        // Row 2: Precision Chrono-Scrubber Track
        RadarChronoScrubber(
          height: isLandscape ? 40.0 : 46.0,
          isLandscape: isLandscape,
        ),
      ],
    );
  }
}

/// Standalone Liquid Crystal Mode Switcher Island (Radar | Predicció)
/// Features a single continuous animated blue liquid crystal capsule that physically slides
/// with organic spring physics, squash-and-stretch deformation, travelling specular sheen,
/// and smooth label/icon interpolation.
class RadarPredictionSwitcher extends ConsumerStatefulWidget {
  final Animation<double>? externalAnimation;
  final bool isPredictionActive;
  final VoidCallback? onTapRadar;
  final VoidCallback? onTapPrediction;

  const RadarPredictionSwitcher({
    super.key,
    this.externalAnimation,
    this.isPredictionActive = false,
    this.onTapRadar,
    this.onTapPrediction,
  });

  @override
  ConsumerState<RadarPredictionSwitcher> createState() =>
      _RadarPredictionSwitcherState();
}

class _RadarPredictionSwitcherState
    extends ConsumerState<RadarPredictionSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slideController;
  late final Animation<double> _slideAnimation;
  bool _isNavigating = false;

  final GlobalKey _radarKey = GlobalKey();
  final GlobalKey _predictionKey = GlobalKey();

  double _radarX = 0.0;
  double _radarWidth = 86.0;
  double _predX = 88.0;
  double _predWidth = 104.0;
  bool _measured = false;

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      vsync: this,
      value: widget.isPredictionActive ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 380),
    );
    _slideAnimation = CurvedAnimation(
      parent: _slideController,
      curve: const Cubic(0.16, 1.0, 0.3, 1.0),
      reverseCurve: Curves.easeInCubic,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) => _measureSegments());
  }

  @override
  void dispose() {
    _slideController.dispose();
    super.dispose();
  }

  void _measureSegments() {
    if (!mounted) return;
    final radarBox = _radarKey.currentContext?.findRenderObject() as RenderBox?;
    final predBox =
        _predictionKey.currentContext?.findRenderObject() as RenderBox?;
    final stackBox = context.findRenderObject() as RenderBox?;

    if (radarBox != null && predBox != null && stackBox != null) {
      final radarOrigin = radarBox.localToGlobal(
        Offset.zero,
        ancestor: stackBox,
      );
      final predOrigin = predBox.localToGlobal(Offset.zero, ancestor: stackBox);

      setState(() {
        _radarX = radarOrigin.dx;
        _radarWidth = radarBox.size.width;
        _predX = predOrigin.dx;
        _predWidth = predBox.size.width;
        _measured = true;
      });
    }
  }

  void _onTapRadar() {
    if (widget.onTapRadar != null) {
      HapticFeedback.lightImpact();
      widget.onTapRadar!();
      return;
    }
    if (_slideController.value > 0.0 && !_isNavigating) {
      HapticFeedback.selectionClick();
      _slideController.reverse();
    }
  }

  void _onTapPrediction() {
    if (widget.onTapPrediction != null) {
      HapticFeedback.lightImpact();
      widget.onTapPrediction!();
      return;
    }
    if (_isNavigating) return;
    _isNavigating = true;

    HapticFeedback.lightImpact();
    FocusScope.of(context).unfocus();

    final precip = ref.read(pointPrecipitationProvider);
    final userPos = ref.read(userPositionStreamProvider).value;
    final targetLat = precip.tappedPoint?.latitude ?? userPos?.latitude;
    final targetLon = precip.tappedPoint?.longitude ?? userPos?.longitude;
    final targetName = precip.tappedPoint != null ? precip.locationName : null;

    // Navigate immediately so the pill and page transition share the exact
    // same route animation timeline.
    setState(() {
      _isNavigating = true;
    });

    Navigator.of(context)
        .push(
          LiquidPageRoute(
            direction: AxisDirection.left,
            builder: (_) => MunicipalForecastScreen(
              lat: targetLat,
              lon: targetLon,
              municipalityName: targetName,
            ),
          ),
        )
        .then((_) {
          if (mounted) {
            setState(() {
              _isNavigating = false;
            });
          }
        });
  }

  @override
  Widget build(BuildContext context) {
    const trackRadius = 24.0;
    const innerRadius = 20.0;
    const trackHeight = 48.0;
    const paddingVal = 4.0;
    const iconSize = 13.0;
    const fontSize = 12.5;

    final content = RepaintBoundary(
      child: Container(
        height: trackHeight,
        padding: const EdgeInsets.all(paddingVal),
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
          alignment: Alignment.centerLeft,
          clipBehavior: Clip.none,
          children: [
            // Layer 1: Directional specular border for the track well
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: SpecularBorderPainter(
                    borderRadius: trackRadius,
                    borderWidth: 0.8,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: 0.32),
                        Colors.white.withValues(alpha: 0.05),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Layer 2: Single Animated Active Liquid Blue Pill
            AnimatedBuilder(
              animation: widget.externalAnimation ?? _slideAnimation,
              builder: (context, _) {
                final extAnim = widget.externalAnimation;
                final isReducedMotion =
                    MediaQuery.maybeOf(context)?.disableAnimations ?? false;
                final double progress;
                if (extAnim != null) {
                  if (isReducedMotion) {
                    progress = extAnim.value >= 0.5 ? 1.0 : 0.0;
                  } else {
                    progress = extAnim.status == AnimationStatus.reverse
                        ? const Cubic(
                            0.16,
                            1.0,
                            0.3,
                            1.0,
                          ).flipped.transform(extAnim.value)
                        : const Cubic(
                            0.16,
                            1.0,
                            0.3,
                            1.0,
                          ).transform(extAnim.value);
                  }
                } else {
                  progress = _slideAnimation.value;
                }
                final startX = _measured ? _radarX : 0.0;
                final endX = _measured ? _predX : 90.0;
                final startW = _measured ? _radarWidth : 86.0;
                final endW = _measured ? _predWidth : 104.0;

                // Subtle organic liquid crystal squash-and-stretch
                final rawStretch = math.sin(progress * math.pi);
                final stretchWidth = rawStretch * 7.0;

                final isMovingRight = endX >= startX;
                final baseLeft = lerpDouble(startX, endX, progress)!;
                final currentLeft = isMovingRight
                    ? baseLeft - (rawStretch * 1.5)
                    : baseLeft - (rawStretch * 5.5);

                final baseWidth = lerpDouble(startW, endW, progress)!;
                final currentWidth = baseWidth + stretchWidth;

                final movingGlintX = lerpDouble(-1.2, 1.4, progress)!;

                return Positioned(
                  left: currentLeft,
                  top: 0,
                  bottom: 0,
                  width: currentWidth,
                  child: Container(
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
                          color: const Color(0xFF007AFF)
                              .withValues(alpha: 0.55 + 0.10 * rawStretch),
                          blurRadius: 14 + 4 * rawStretch,
                          spreadRadius: 1,
                          offset: const Offset(0, 2),
                        ),
                        BoxShadow(
                          color: const Color(0xFF00D4FF)
                              .withValues(alpha: 0.35 + 0.15 * rawStretch),
                          blurRadius: 8 + 3 * rawStretch,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(innerRadius),
                      child: Stack(
                        children: [
                          // Top Bevel Specular Sheen (Apple curved glass highlight)
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            height: 14,
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.white.withValues(
                                      alpha: 0.50 + 0.12 * rawStretch,
                                    ),
                                    Colors.white.withValues(alpha: 0.05),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          // Travelling Specular Glint Sweep during transition
                          if (_slideController.isAnimating)
                            Positioned.fill(
                              child: Transform.translate(
                                offset: Offset(movingGlintX * currentWidth, 0),
                                child: Transform.rotate(
                                  angle: 0.45,
                                  child: Container(
                                    width: 26,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          Colors.transparent,
                                          Colors.white.withValues(alpha: 0.35),
                                          Colors.transparent,
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),

                          // Specular Rim Border around the active liquid pill
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: SpecularBorderPainter(
                                  borderRadius: innerRadius,
                                  borderWidth: 1.0,
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Colors.white.withValues(alpha: 0.85),
                                      const Color(0xFF60A5FA)
                                          .withValues(alpha: 0.55),
                                      const Color(0xFF003882)
                                          .withValues(alpha: 0.30),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),

            // Layer 3: Interactive Options Row with smooth text/icon color interpolation
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. Radar
                BouncyPressable(
                  key: _radarKey,
                  scaleDown: 0.94,
                  onTap: _onTapRadar,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(innerRadius),
                      color: Colors.transparent,
                    ),
                    child: AnimatedBuilder(
                      animation: _slideAnimation,
                      builder: (context, _) {
                        final t = _slideAnimation.value;
                        final iconColor = Color.lerp(
                          Colors.white,
                          Colors.white.withValues(alpha: 0.70),
                          t,
                        )!;
                        final textColor = Color.lerp(
                          Colors.white,
                          Colors.white.withValues(alpha: 0.75),
                          t,
                        )!;

                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              CupertinoIcons.dot_radiowaves_left_right,
                              size: iconSize,
                              color: iconColor,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Radar',
                              style: TextStyle(
                                color: textColor,
                                fontSize: fontSize,
                                fontWeight: t < 0.5
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 2),

                // 2. Predicció
                BouncyPressable(
                  key: _predictionKey,
                  scaleDown: 0.94,
                  onTap: _onTapPrediction,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(innerRadius),
                      color: Colors.transparent,
                    ),
                    child: AnimatedBuilder(
                      animation: _slideAnimation,
                      builder: (context, _) {
                        final t = _slideAnimation.value;
                        final iconColor = Color.lerp(
                          Colors.white.withValues(alpha: 0.70),
                          Colors.white,
                          t,
                        )!;
                        final textColor = Color.lerp(
                          Colors.white.withValues(alpha: 0.75),
                          Colors.white,
                          t,
                        )!;

                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              CupertinoIcons.cloud_sun_fill,
                              size: iconSize,
                              color: iconColor,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Predicció',
                              style: TextStyle(
                                color: textColor,
                                fontSize: fontSize,
                                fontWeight: t > 0.5
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (widget.externalAnimation != null) {
      return content;
    }

    return Hero(
      tag: 'radar_prediction_switcher',
      flightShuttleBuilder:
          (
            flightContext,
            animation,
            flightDirection,
            fromHeroContext,
            toHeroContext,
          ) {
            return Material(
              type: MaterialType.transparency,
              child: RadarPredictionSwitcher(externalAnimation: animation),
            );
          },
      child: Material(type: MaterialType.transparency, child: content),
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

    _measuredTimelineDockHeight = widget.useLateralLayout ? 78.0 : 118.0;
    _measuredHasPredictionFrames = null;

    // Preserve open state if mounted with active precipitation point
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _updateTimelineDockHeight();
      final initialPrecip = ref.read(pointPrecipitationProvider);
      final hasInitial =
          initialPrecip.isLoading ||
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
      final hasPred = ref
          .read(timelineProvider)
          .frames
          .any((f) => f.isPrediction);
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
                                        color: Colors.white.withValues(
                                          alpha: 0.55,
                                        ),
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
    final hasActivePrecip =
        precipState.isLoading ||
        precipState.result != null ||
        precipState.errorMessage != null;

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

    ref.listen<PointPrecipitationState>(pointPrecipitationProvider, (
      prev,
      next,
    ) {
      final hadPrecip =
          prev != null &&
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
        } else if (prev.result != null &&
            next.result == null &&
            next.isLoading) {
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
    final collapsedMarginBottom = widget.useLateralLayout
        ? (8.0 + mq.padding.bottom)
        : (12.0 + 48.0 + 10.0 + mq.padding.bottom);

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
            final entranceT = const Cubic(
              0.16,
              1.0,
              0.3,
              1.0,
            ).transform(_entranceController.value);
            final entranceOpacity = entranceT.clamp(0.0, 1.0);

            final hasChart =
                effectiveState.result != null &&
                effectiveState.result!.series.isNotEmpty;
            final targetLoadedHeight = widget.useLateralLayout
                ? (hasChart ? 165.0 : 110.0)
                : (hasChart ? 215.0 : 135.0);
            final loadingHeight = widget.useLateralLayout ? 85.0 : 120.0;

            final heightT = const Cubic(
              0.16,
              1.0,
              0.3,
              1.0,
            ).transform(_heightController.value);
            final targetHeight = lerpDouble(
              loadingHeight,
              targetLoadedHeight,
              heightT,
            )!;
            final modalHeight = isModalVisible
                ? lerpDouble(0.0, targetHeight, entranceT)!
                : 0.0;

            final defaultDockHeight = widget.useLateralLayout ? 78.0 : 118.0;
            final minValidHeight = widget.useLateralLayout ? 50.0 : 80.0;
            final dockHeight = (_measuredTimelineDockHeight > minValidHeight)
                ? _measuredTimelineDockHeight
                : defaultDockHeight;
            final combinedHeight = dockHeight + modalHeight;

            final collapsedTop =
                (totalHeight - collapsedMarginBottom - combinedHeight).clamp(
                  0.0,
                  totalHeight,
                );
            final travelDistance =
                (totalHeight -
                        targetHeight -
                        collapsedMarginBottom -
                        dockHeight)
                    .clamp(0.0, totalHeight);

            final currentTop = lerpDouble(collapsedTop, 0.0, t)!;
            final currentLeft = lerpDouble(collapsedMarginLeft, 0.0, t)!;
            final currentRight = lerpDouble(collapsedMarginRight, 0.0, t)!;
            final currentBottom = lerpDouble(collapsedMarginBottom, 0.0, t)!;
            final currentTopRadius = lerpDouble(26.0, 0.0, t)!;
            final currentBottomRadius = lerpDouble(26.0, 0.0, t)!;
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
                        borderRadius: 26,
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
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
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
                                                      margin:
                                                          const EdgeInsets.only(
                                                            bottom: 6,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: Colors.white
                                                            .withValues(
                                                              alpha: 0.28,
                                                            ),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              2.0,
                                                            ),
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
                                        onVerticalDragStart: t < 0.99
                                            ? _onDragStart
                                            : null,
                                        onVerticalDragUpdate: t < 0.99
                                            ? (d) => _onDragUpdate(
                                                d,
                                                travelDistance,
                                              )
                                            : null,
                                        onVerticalDragEnd: t < 0.99
                                            ? _onDragEnd
                                            : null,
                                        onVerticalDragCancel: t < 0.99
                                            ? _onDragCancel
                                            : null,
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
                                                    child:
                                                        _buildCompactCardBody(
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
                                                effectiveState.nearestStation !=
                                                    null)
                                              Positioned.fill(
                                                child: Opacity(
                                                  opacity: ((t - 0.15) / 0.85)
                                                      .clamp(0.0, 1.0),
                                                  child: IgnorePointer(
                                                    ignoring: t < 0.99,
                                                    child: NotificationListener<ScrollNotification>(
                                                      onNotification: (notification) {
                                                        // Prevent multi-firing / vibration storm
                                                        if (_isCollapsing ||
                                                            _expandController
                                                                    .status ==
                                                                AnimationStatus
                                                                    .reverse ||
                                                            _expandController
                                                                    .value <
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
                                                                    .metrics
                                                                    .pixels <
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

                // 3. Floating Independent Mode Switcher Island (Radar | Predicció)
                if (!widget.useLateralLayout)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 12.0 + mq.padding.bottom,
                    child: Opacity(
                      opacity: (1.0 - t * 3.0).clamp(0.0, 1.0),
                      child: IgnorePointer(
                        ignoring: t > 0.05,
                        child: const Center(child: RadarPredictionSwitcher()),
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
    final isFavorite =
        point != null &&
        favoritesAsync.value?.any(
              (f) =>
                  (f.latitude - point.latitude).abs() < 0.005 &&
                  (f.longitude - point.longitude).abs() < 0.005,
            ) ==
            true;

    final locationName =
        (state.locationName != null && state.locationName!.isNotEmpty)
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
            border: Border.all(color: const Color(0x8060A5FA), width: 0.8),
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
                  if (state.locationName != null &&
                      state.locationName!.isNotEmpty) {
                    name = state.locationName!;
                    displayName = state.locationName!;
                  } else {
                    final searchUseCase = ref.read(
                      searchLocationUseCaseProvider,
                    );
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
                  t > 0.5
                      ? CupertinoIcons.chevron_down
                      : CupertinoIcons.chevron_up,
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
                  color: hasRain ? const Color(0xFF60A5FA) : Colors.white60,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    formatPrecipIntensity(totalMm),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: hasRain ? const Color(0xFF90CAF9) : Colors.white70,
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
