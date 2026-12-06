import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' hide GlassToast;

import '../../core/theme/app_glass_theme.dart';
import '../../data/models/radar_frame.dart';
import '../providers/favorites_providers.dart';
import '../providers/precipitation_providers.dart';
import '../providers/radar_providers.dart';
import '../providers/search_providers.dart';
import '../screens/station_detail_screen.dart';
import 'cupertino_glass.dart';
import 'glass_feedback.dart';
import 'precip_line_chart.dart';

/// Chrono-Scrubber track painter that renders a precision meteorological
/// rule of rounded vertical ticks, contrasting past observations with future nowcasting.
class _RadarChronoTrackPainter extends CustomPainter {
  final List<RadarFrame> frames;
  final int currentIndex;
  final int lastObservationIndex;

  /// Lerped playhead position (140 ms spring) for the liquid lens sweep.
  final double animatedIndex;

  /// Lens grabbed by the finger: grows 24→30 px and its glow 7→11.
  final bool isPlayheadGrabbed;

  /// Rubber-band offset (±24 px) when scrubbing past the track ends.
  final double playheadOvershoot;

  _RadarChronoTrackPainter({
    required this.frames,
    required this.currentIndex,
    required this.lastObservationIndex,
    required this.animatedIndex,
    this.isPlayheadGrabbed = false,
    this.playheadOvershoot = 0.0,
  });

  /// Laid-out label cache (plan §4.2): [paint] runs every animation frame
  /// (lerped playhead sweep), and shaping up to 7 TextPainters per pass
  /// spiked the raster thread. Label layout is content-stable across frames,
  /// so painters are cached statically and reused.
  static final Map<String, TextPainter> _labelCache = {};

  static TextPainter _cachedLabel(String key, TextSpan span) {
    final cached = _labelCache[key];
    if (cached != null) return cached;
    final tp = TextPainter(text: span, textDirection: TextDirection.ltr)
      ..layout();
    if (_labelCache.length > 96) _labelCache.clear();
    _labelCache[key] = tp;
    return tp;
  }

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

        // Micro-label "ARA" above the separator (layout cached — see
        // [_cachedLabel]; color variants cached separately since only the
        // layout is reused, not the span).
        final araTp = _cachedLabel(
          isActive ? 'ARA-active' : 'ARA-idle',
          TextSpan(
            text: 'ARA',
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
              color: isActive ? const Color(0xFF38BDF8) : Colors.white70,
            ),
          ),
        );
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
        final tp = _cachedLabel(
          'time-$timeStr',
          TextSpan(
            text: timeStr,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.50),
              fontSize: 9.5,
              fontWeight: FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        );

        final xPos = (tickX - tp.width / 2).clamp(
          2.0,
          size.width - tp.width - 2.0,
        );
        // Anchored to the bottom edge so landscape (40 px) never clips.
        tp.paint(canvas, Offset(xPos, size.height - 12.0));
      }
    }

    // Playhead Cursor (Lens Pill) — sweeps on the lerped animatedIndex and
    // rubber-bands (alpha 0.5) when scrubbed past the track ends.
    if (currentIndex >= 0 && currentIndex < n) {
      final animatedX =
          horizontalPadding +
          animatedIndex.clamp(0.0, (n - 1).toDouble()) * spacing;
      final playheadX = (animatedX + playheadOvershoot).clamp(
        horizontalPadding - 24.0,
        size.width - horizontalPadding + 24.0,
      );
      final isPrediction =
          lastObservationIndex != -1 && currentIndex > lastObservationIndex;
      final lensColor = isPrediction
          ? const Color(0xFFA855F7)
          : const Color(0xFF38BDF8);
      final bandAlpha = playheadOvershoot == 0.0 ? 1.0 : 0.5;
      final lensHeight = isPlayheadGrabbed ? 30.0 : 24.0;
      final lensRect = Rect.fromCenter(
        center: Offset(playheadX, yCenter),
        width: 6.0,
        height: lensHeight,
      );

      // Ambient glow shadow
      final glowPaint = Paint()
        ..color = lensColor.withValues(alpha: 0.80 * bandAlpha)
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          isPlayheadGrabbed ? 11.0 : 7.0,
        );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          lensRect.inflate(1.5),
          const Radius.circular(4.0),
        ),
        glowPaint,
      );

      // Pure white lens body
      final bodyPaint = Paint()
        ..color = Colors.white.withValues(alpha: bandAlpha);
      canvas.drawRRect(
        RRect.fromRectAndRadius(lensRect, const Radius.circular(3.0)),
        bodyPaint,
      );

      // Specular rim
      final rimPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.95 * bandAlpha)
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
        oldDelegate.frames != frames ||
        oldDelegate.animatedIndex != animatedIndex ||
        oldDelegate.isPlayheadGrabbed != isPlayheadGrabbed ||
        oldDelegate.playheadOvershoot != playheadOvershoot;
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

class _RadarChronoScrubberState extends ConsumerState<RadarChronoScrubber>
    with SingleTickerProviderStateMixin {
  late final AnimationController _lensLerp;
  late final CurvedAnimation _lensCurved;
  Tween<double>? _lensTween;
  double _displayIndex = 0.0;
  bool _isPlayheadGrabbed = false;
  double _playheadOvershoot = 0.0;

  /// Long-press fine-scrub: haptic detents at half-frame resolution.
  bool _isFineScrub = false;
  double _lastHapticPos = -99.0;

  /// Fling decimation: never more than one scrub tick every 40 ms.
  final Stopwatch _scrubHapticClock = Stopwatch();

  @override
  void initState() {
    super.initState();
    final reduced = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    _lensLerp = AnimationController(
      vsync: this,
      duration: reduced ? Duration.zero : const Duration(milliseconds: 140),
    );
    _lensCurved = CurvedAnimation(
      parent: _lensLerp,
      curve: AppGlassTheme.spring,
    );
  }

  @override
  void dispose() {
    _lensLerp.dispose();
    super.dispose();
  }

  bool _scrubHapticAllowed() {
    if (_scrubHapticClock.isRunning &&
        _scrubHapticClock.elapsedMilliseconds < 40) {
      return false;
    }
    _scrubHapticClock
      ..reset()
      ..start();
    return true;
  }

  void _setPlayheadGrabbed(bool grabbed) {
    if (_isPlayheadGrabbed == grabbed) return;
    setState(() => _isPlayheadGrabbed = grabbed);
    if (grabbed) AppGlassTheme.hapticTap();
    // Update provider so _PlayGem can gate its breathe animation (plan §4.2)
    ref.read(timelineProvider.notifier).updateIsPlayheadGrabbed(grabbed);
  }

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

    // Rubber-band overshoot past the track ends (clamped to ±24 px).
    double overshoot = 0.0;
    if (localX < horizontalPadding) {
      overshoot = (localX - horizontalPadding).clamp(-24.0, 0.0);
    } else if (localX > totalWidth - horizontalPadding) {
      overshoot = (localX - (totalWidth - horizontalPadding)).clamp(0.0, 24.0);
    }
    if (overshoot != _playheadOvershoot) {
      setState(() => _playheadOvershoot = overshoot);
    }

    final fraction = ((localX - horizontalPadding) / usableWidth).clamp(
      0.0,
      1.0,
    );
    final targetPos = fraction * (frameCount - 1);

    // Detent haptics: one tick per frame crossed (half-frame in fine-scrub),
    // decimated to >= 40 ms so fast flings never become a buzz-storm.
    final detentStep = _isFineScrub ? 0.5 : 1.0;
    if ((targetPos - _lastHapticPos).abs() >= detentStep &&
        _scrubHapticAllowed()) {
      _lastHapticPos = targetPos;
      AppGlassTheme.hapticSelect();
    }

    final newIndex = targetPos.round().clamp(0, frameCount - 1);
    if (newIndex != currentIndex) {
      final notifier = ref.read(timelineProvider.notifier);
      final isPlaying = ref.read(timelineProvider).isPlaying;
      if (isPlaying) {
        notifier.togglePlay(false);
      }
      notifier.setIndex(newIndex);
    }
  }

  void _jumpToNow() {
    final state = ref.read(timelineProvider);
    if (state.frames.isEmpty || state.lastObservationIndex < 0) return;
    AppGlassTheme.hapticImpact();
    final notifier = ref.read(timelineProvider.notifier);
    if (state.isPlaying) {
      notifier.togglePlay(false);
    }
    notifier.setIndex(state.lastObservationIndex);
  }

  @override
  Widget build(BuildContext context) {
    // Selects (plan §4.2): scrubbing writes isPlayheadGrabbed to the provider
    // every gesture frame — watching the full state here would rebuild the
    // track on each of those frames.
    final frames = ref.watch(timelineProvider.select((s) => s.frames));
    final currentIndex = ref.watch(
      timelineProvider.select((s) => s.currentIndex),
    );
    final lastObsIdx = frames.lastIndexWhere((f) => !f.isPrediction);

    // Liquid lens sweep: tween the painted playhead position toward the new
    // index on the house spring whenever the timeline index changes.
    ref.listen<TimelineState>(timelineProvider, (prev, next) {
      if (prev == null) return;
      if (prev.currentIndex == next.currentIndex &&
          prev.frames.length == next.frames.length) {
        return;
      }
      final target = next.frames.isEmpty ? 0.0 : next.currentIndex.toDouble();
      _lensTween = Tween<double>(begin: _displayIndex, end: target);
      _lensLerp.forward(from: 0.0);
    });

    final currentFrame =
        (frames.isNotEmpty && currentIndex >= 0 && currentIndex < frames.length)
        ? frames[currentIndex]
        : null;
    String valueLabel = 'Sense dades';
    if (currentFrame != null) {
      final local = currentFrame.dateUtc.toLocal();
      valueLabel =
          '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    }

    return Semantics(
      slider: true,
      label: 'Línia de temps del radar',
      value: valueLabel,
      increasedValue: 'Endavant un fotograma',
      decreasedValue: 'Enrere un fotograma',
      onIncrease: frames.isEmpty
          ? null
          : () => ref
                .read(timelineProvider.notifier)
                .setIndex((currentIndex + 1).clamp(0, frames.length - 1)),
      onDecrease: frames.isEmpty
          ? null
          : () => ref
                .read(timelineProvider.notifier)
                .setIndex((currentIndex - 1).clamp(0, frames.length - 1)),
      child: AnimatedBuilder(
        animation: _lensCurved,
        builder: (context, _) {
          if (_lensTween != null) {
            _displayIndex = _lensTween!.transform(_lensCurved.value);
          }
          final animatedIndex = _lensLerp.isAnimating && _lensTween != null
              ? _displayIndex
              : (frames.isEmpty ? 0.0 : currentIndex.toDouble());

          return LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (details) {
                  _setPlayheadGrabbed(true);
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
                onHorizontalDragEnd: (_) => _setPlayheadGrabbed(false),
                onHorizontalDragCancel: () => _setPlayheadGrabbed(false),
                onTapDown: (details) {
                  _handleScrub(
                    details.localPosition.dx,
                    constraints.maxWidth,
                    frames.length,
                    currentIndex,
                  );
                },
                // Long-press fine-scrub: 2x detent resolution after the
                // medium-impact mode-shift engage.
                onLongPressStart: (details) {
                  _isFineScrub = true;
                  _setPlayheadGrabbed(true);
                  AppGlassTheme.hapticImpact();
                  _handleScrub(
                    details.localPosition.dx,
                    constraints.maxWidth,
                    frames.length,
                    currentIndex,
                  );
                },
                onLongPressMoveUpdate: (details) {
                  _handleScrub(
                    details.localPosition.dx,
                    constraints.maxWidth,
                    frames.length,
                    currentIndex,
                  );
                },
                onLongPressEnd: (_) {
                  _isFineScrub = false;
                  _setPlayheadGrabbed(false);
                },
                onLongPressCancel: () {
                  _isFineScrub = false;
                  _setPlayheadGrabbed(false);
                },
                // Double-tap jumps back to now (last observation frame).
                onDoubleTap: (frames.isNotEmpty && lastObsIdx >= 0)
                    ? _jumpToNow
                    : null,
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: Size(constraints.maxWidth, widget.height),
                    painter: _RadarChronoTrackPainter(
                      frames: frames,
                      currentIndex: currentIndex,
                      lastObservationIndex: lastObsIdx,
                      animatedIndex: animatedIndex,
                      isPlayheadGrabbed: _isPlayheadGrabbed,
                      playheadOvershoot: _playheadOvershoot,
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class TimelinePlayerControls extends ConsumerWidget {
  final bool isLandscape;

  const TimelinePlayerControls({super.key, this.isLandscape = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Fine-grained selects (plan §4.2): the scrubber writes
    // isPlayheadGrabbed on every gesture frame and satellite preload ticks
    // progress continuously — neither may rebuild this whole controls column.
    final frames = ref.watch(timelineProvider.select((s) => s.frames));
    final currentIndex = ref.watch(
      timelineProvider.select((s) => s.currentIndex),
    );
    final isPlaying = ref.watch(timelineProvider.select((s) => s.isPlaying));
    final isWaitingToPlay = ref.watch(
      timelineProvider.select((s) => s.isWaitingToPlay),
    );
    final preloadProgress = ref.watch(
      timelineProvider.select((s) => s.preloadProgress),
    );
    final isLoading = ref.watch(timelineProvider.select((s) => s.isLoading));
    final errorMessage = ref.watch(
      timelineProvider.select((s) => s.errorMessage),
    );
    final notifier = ref.read(timelineProvider.notifier);

    final hasFrames = frames.isNotEmpty;
    final currentFrame =
        (hasFrames && currentIndex >= 0 && currentIndex < frames.length)
        ? frames[currentIndex]
        : null;
    final isPrediction = currentFrame?.isPrediction ?? false;
    final lastObsIdx = frames.lastIndexWhere((f) => !f.isPrediction);
    final isAtNow =
        hasFrames && lastObsIdx != -1 && currentIndex == lastObsIdx;

    final lastObsFrame =
        (hasFrames && lastObsIdx >= 0 && lastObsIdx < frames.length)
        ? frames[lastObsIdx]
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
      timeText = isLoading
          ? 'Cercant dades...'
          : (errorMessage ?? 'Sense dades');
    }

    // Context row: one liquid swap for the four states (CARREGANT /
    // EN DIRECTE / Previsió / Observació) instead of four hard swaps.
    final Widget contextChild;
    if (isWaitingToPlay) {
      contextChild = Text(
        'CARREGANT ${(preloadProgress * 100).round()}%',
        style: const TextStyle(
          color: Color(0xFF90CAF9),
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      );
    } else if (isAtNow) {
      contextChild = const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PulsingLiveDot(animate: true),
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
      );
    } else if (isPrediction) {
      contextChild = Text(
        'En +${predictionOffsetMinutes ?? 0} min · Previsió',
        style: const TextStyle(
          color: Color(0xFFD8B4FE),
          fontSize: 11,
          fontWeight: FontWeight.w600,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      );
    } else {
      contextChild = Text(
        'Fa ${pastOffsetMinutes ?? 0} min · Observació',
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.60),
          fontSize: 11,
          fontWeight: FontWeight.w500,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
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
            // Play speaks with mediumImpact, pause with a light tap — the
            // built-in BouncyPressable haptic is opted out to avoid doubles.
            _PlayGem(
              hasFrames: hasFrames,
              isPlaying: isPlaying,
              isWaitingToPlay: isWaitingToPlay,
              preloadProgress: preloadProgress,
              onToggle: hasFrames
                  ? () {
                      if (isPlaying) {
                        AppGlassTheme.hapticTap();
                      } else {
                        AppGlassTheme.hapticImpact();
                      }
                      notifier.togglePlay();
                    }
                  : null,
              // Performance: gate breathe animation when user is scrubbing (plan §4.2)
              isPlayheadGrabbed: ref.watch(
                timelineProvider.select((s) => s.isPlayheadGrabbed),
              ),
            ),
            const SizedBox(width: 10),

            // Time & Dynamic Context / Offset
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Timestamp: 180 ms clock-roll (new digits rise from below,
                  // old exit upward), isolated repaints, live for a11y.
                  RepaintBoundary(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      transitionBuilder: (child, animation) {
                        final slide = Tween<Offset>(
                          begin: animation.status == AnimationStatus.reverse
                              ? const Offset(0, -0.25)
                              : const Offset(0, 0.25),
                          end: Offset.zero,
                        ).animate(animation);
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(position: slide, child: child),
                        );
                      },
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          timeText,
                          key: ValueKey<String>(timeText),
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
                      ),
                    ),
                  ),
                  const SizedBox(height: 1),
                  // Context row: single 200 ms fade + 0.2 slide swap.
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.2),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: KeyedSubtree(
                      key: ValueKey<String>(
                        isWaitingToPlay
                            ? 'waiting'
                            : (isAtNow
                                  ? 'live'
                                  : (isPrediction
                                        ? 'prediction'
                                        : 'observation')),
                      ),
                      child: contextChild,
                    ),
                  ),
                ],
              ),
            ),

            // Right side: fixed-width "Tornar a Ara" slot so mounting the
            // jump pill never reflows the timestamp (180/120 ms liquid swap).
            if (hasFrames && lastObsIdx != -1)
              SizedBox(
                width: 112,
                height: 26,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  reverseDuration: const Duration(milliseconds: 120),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(scale: animation, child: child),
                  ),
                  child: isAtNow
                      ? const SizedBox.shrink(key: ValueKey('jump-empty'))
                      : KeyedSubtree(
                          key: const ValueKey('jump-pill'),
                          child: BouncyPressable(
                            scaleDown: 0.94,
                            // Jump-to-now speaks with mediumImpact (plan §5);
                            // the built-in press haptic is opted out.
                            enableHaptic: false,
                            onTap: () {
                              AppGlassTheme.hapticImpact();
                              if (isPlaying) notifier.togglePlay(false);
                              notifier.setIndex(lastObsIdx);
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF007AFF)
                                        .withValues(alpha: 0.35),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: Stack(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Color(0x47007AFF),
                                            Color(0x2E007AFF),
                                          ],
                                        ),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            CupertinoIcons
                                                .arrow_counterclockwise,
                                            size: 12,
                                            color: Color(0xFF60A5FA),
                                          ),
                                          SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              'Tornar a Ara',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: Color(0xFF90CAF9),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: 0.2,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    // Specular gradient rim (AGENTS.md §2.2)
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        child: CustomPaint(
                                          painter: SpecularBorderPainter(
                                            borderRadius: 14,
                                            borderWidth: 1.0,
                                            gradient: AppGlassTheme.specularRim(
                                              topAlpha: 0.45,
                                              bottomAlpha: 0.12,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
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

/// The timeline play/pause gem: one crystal button unifying the idle /
/// playing / waiting states behind a single AnimatedSwitcher (LiquidProgressRing
/// shows the live preload progress while frames buffer). The playing gradient
/// morphs on the 220 ms house spring and a 0x732997FF glow breathes at the
/// 1,400 ms live rhythm while playing — isolated in its own RepaintBoundary
/// so the glass core never re-renders per glow frame. Gated on
/// disableAnimations (reduced motion gets a static glow).
/// 
/// Performance: breathe animation is gated by [isPlayheadGrabbed] — when the
/// user is scrubbing, the glow stops to save GPU cycles (plan §4.2).
class _PlayGem extends StatefulWidget {
  final bool hasFrames;
  final bool isPlaying;
  final bool isWaitingToPlay;
  final double preloadProgress;
  final VoidCallback? onToggle;
  final bool isPlayheadGrabbed;

  const _PlayGem({
    required this.hasFrames,
    required this.isPlaying,
    required this.isWaitingToPlay,
    required this.preloadProgress,
    this.onToggle,
    this.isPlayheadGrabbed = false,
  });

  @override
  State<_PlayGem> createState() => _PlayGemState();
}

class _PlayGemState extends State<_PlayGem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breathe;

  bool get _reducedMotion => WidgetsBinding
      .instance
      .platformDispatcher
      .accessibilityFeatures
      .disableAnimations;

  @override
  void initState() {
    super.initState();
    _breathe = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
      value: 0.5,
    );
    _updateBreathe();
  }

  @override
  void didUpdateWidget(_PlayGem oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateBreathe();
  }

  void _updateBreathe() {
    // Performance: Only breathe when playing AND not scrubbing (plan §4.2)
    if (widget.isPlaying && !widget.isPlayheadGrabbed && !_reducedMotion) {
      _breathe.repeat(reverse: true);
    } else {
      _breathe.stop();
    }
  }

  @override
  void dispose() {
    _breathe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gemCore = AnimatedContainer(
      duration: AppGlassTheme.durSwap,
      curve: AppGlassTheme.spring,
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: widget.isPlaying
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
      child: DecoratedBox(
        // Inline crystal treatment (AGENTS.md §3.4): the gem lives inside the
        // already-blurred timeline dock, so it must not run its own
        // BackdropFilter. A static specular highlight + rim keeps the liquid
        // crystal look without a nested blur pass.
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.22),
            width: 0.8,
          ),
          gradient: RadialGradient(
            center: const Alignment(-0.35, -0.55),
            radius: 1.3,
            colors: [
              Colors.white.withValues(alpha: 0.16),
              Colors.white.withValues(alpha: 0.03),
            ],
          ),
        ),
        child: Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (child, anim) =>
                ScaleTransition(scale: anim, child: child),
            child: widget.isWaitingToPlay
                ? LiquidProgressRing(
                    key: const ValueKey('gem-waiting'),
                    size: 16,
                    strokeWidth: 2.0,
                    progress: widget.preloadProgress.clamp(0.0, 1.0),
                  )
                : Icon(
                    widget.isPlaying
                        ? CupertinoIcons.pause_fill
                        : CupertinoIcons.play_fill,
                    key: ValueKey<bool>(widget.isPlaying),
                    color: widget.hasFrames ? Colors.white : Colors.white30,
                    size: 18,
                  ),
          ),
        ),
      ),
    );

    return BouncyPressable(
      scaleDown: 0.90,
      enableHaptic: false,
      onTap: widget.onToggle,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _breathe,
          builder: (context, child) {
            // 0..1 breathing amplitude; frozen at rest when paused, scrubbing,
            // or when the platform disables animations.
            final breathe = (widget.isPlaying &&
                    !widget.isPlayheadGrabbed &&
                    !_reducedMotion)
                ? math.sin(_breathe.value * math.pi)
                : 0.0;
            return DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0x732997FF)
                        .withValues(alpha: 0.20 + 0.25 * breathe),
                    blurRadius: 12 + 8 * breathe,
                    spreadRadius: 1 + 1.5 * breathe,
                  ),
                ],
              ),
              child: child,
            );
          },
          child: gemCore,
        ),
      ),
    );
  }
}

/// Standalone Liquid Crystal Mode Switcher Island (Radar | Predicció)
/// Features a single continuous animated blue liquid crystal capsule that physically slides
/// with organic spring physics, squash-and-stretch deformation, travelling specular sheen,
/// and smooth label/icon interpolation.
class RadarPredictionSwitcher extends ConsumerStatefulWidget {
  final bool isPredictionActive;
  final VoidCallback? onTapRadar;
  final VoidCallback? onTapPrediction;

  const RadarPredictionSwitcher({
    super.key,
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
  void didUpdateWidget(covariant RadarPredictionSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPredictionActive != oldWidget.isPredictionActive) {
      if (widget.isPredictionActive) {
        _slideController.forward();
      } else {
        _slideController.reverse();
      }
    }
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
    }
  }

  void _onTapPrediction() {
    if (widget.onTapPrediction != null) {
      HapticFeedback.lightImpact();
      widget.onTapPrediction!();
    }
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
              animation: _slideAnimation,
              builder: (context, _) {
                final progress = _slideAnimation.value;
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

    // The pill is fixed on each screen — the route transition moves the
    // pages, never the switcher (no Hero flight: flying the pill while the
    // outgoing screen parallaxes slides it sideways and the mid-flight
    // constraints overflow its label row).
    return Material(type: MaterialType.transparency, child: content);
  }
}

/// Breathing live indicator dot: math.sin half-sine breathe at the 1,400 ms
/// live rhythm, isolated in its own RepaintBoundary (the header row must not
/// repaint at 60 fps), gated on disableAnimations, with an injectable
/// [animate] flag for tests.
class _PulsingLiveDot extends StatefulWidget {
  final bool animate;

  const _PulsingLiveDot({this.animate = true});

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
    final reduced = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (widget.animate && !reduced) {
      _anim.repeat(reverse: true);
    } else {
      _anim.value = 0.5;
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _anim,
        builder: (context, _) {
          final breathe = math.sin(_anim.value * math.pi);
          return Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF007AFF),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF007AFF)
                      .withValues(alpha: 0.4 + breathe * 0.5),
                  blurRadius: 3 + breathe * 5,
                  spreadRadius: breathe * 1.5,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Crystal error card for the timeline preview: shakes ±8 px twice over
/// 320 ms on appearance (skipped when animations are disabled), speaks a
/// heavy hapticError, and offers a "Reintenta" pill when a retry is possible.
class _ErrorShakeCard extends StatefulWidget {
  final String message;
  final VoidCallback? onRetry;

  const _ErrorShakeCard({required this.message, this.onRetry});

  @override
  State<_ErrorShakeCard> createState() => _ErrorShakeCardState();
}

class _ErrorShakeCardState extends State<_ErrorShakeCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shake;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    AppGlassTheme.hapticError();
    final reduced = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (reduced) {
      _shake.value = 1.0;
    } else {
      _shake.forward();
    }
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: AnimatedBuilder(
        animation: _shake,
        builder: (context, child) {
          // ±8 px, two decayed oscillations across the 320 ms window.
          final t = _shake.value;
          final dx = math.sin(t * 2 * math.pi * 2) * 8 * (1 - t);
          return Transform.translate(offset: Offset(dx, 0), child: child);
        },
        child: Container(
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
                  widget.message,
                  style: const TextStyle(
                    color: Color(0xFFFFB4AB),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (widget.onRetry != null) ...[
                const SizedBox(width: 8),
                CupertinoCrystalPill(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  borderRadius: 9,
                  backgroundColor: const Color(0xFFFF453A)
                      .withValues(alpha: 0.16),
                  borderColor: const Color(0xFFFF453A).withValues(alpha: 0.45),
                  onTap: widget.onRetry,
                  child: const Text(
                    'Reintenta',
                    style: TextStyle(
                      color: Color(0xFFFFB4AB),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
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
  double _dragStartValue = 0.0;
  double _dragStartEntrance = 1.0;
  double _dragNetDelta = 0.0;
  bool _isDragging = false;
  bool _detentSpoken = false;
  bool _isCollapsing = false;
  double _modalTargetHeight = 135.0;

  // Favorite pill: optimistic toggle with an in-flight guard.
  bool _favoriteInFlight = false;
  bool? _optimisticFavorite;

  final GlobalKey _timelineDockKey = GlobalKey();
  double _measuredTimelineDockHeight = 138.0;
  bool? _measuredHasPredictionFrames;

  /// Whether the morph is complete enough (t >= 0.99) for the detail view to
  /// scroll. Tracked via a listener that rebuilds once on the boundary so
  /// StationDetailView's scroll physics don't force a rebuild every morph
  /// tick (plan §4.2 morph decoupling).
  bool _detailInteractive = false;

  void _onExpandChanged() {
    final interactive = _expandController.value >= 0.99;
    if (interactive != _detailInteractive && mounted) {
      setState(() => _detailInteractive = interactive);
    }
  }

  @override
  void initState() {
    super.initState();
    _expandController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _detailInteractive = false;
    _expandController.addListener(_onExpandChanged);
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
    _expandController.removeListener(_onExpandChanged);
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

  /// Optimistic favorite toggle with an in-flight guard. Haptics per plan §5:
  /// add = mediumImpact + hapticSuccess (the success toast speaks the
  /// pattern); remove = the light tap already spoken by BouncyPressable at
  /// press-down.
  Future<void> _toggleFavorite(PointPrecipitationState state) async {
    final point = state.tappedPoint;
    if (point == null || _favoriteInFlight) return;
    final favoritesAsync = ref.read(favoritesStreamProvider);
    final wasFavorite =
        _optimisticFavorite ??
        favoritesAsync.value?.any(
              (f) =>
                  (f.latitude - point.latitude).abs() < 0.005 &&
                  (f.longitude - point.longitude).abs() < 0.005,
            ) ==
            true;

    _favoriteInFlight = true;
    setState(() => _optimisticFavorite = !wasFavorite);
    try {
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
      final added = await ref
          .read(favoritesControllerProvider)
          .toggleFavorite(
            name: name,
            displayName: displayName,
            latitude: point.latitude,
            longitude: point.longitude,
          );
      if (!mounted) return;
      setState(() => _optimisticFavorite = null);
      if (added) {
        AppGlassTheme.hapticImpact();
        GlassToast.show(
          context,
          message: 'Afegit "$name" als preferits',
          variant: GlassToastVariant.success,
        );
      } else {
        GlassToast.show(
          context,
          message: 'Eliminat "$name" dels preferits',
          variant: GlassToastVariant.info,
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _optimisticFavorite = null);
      GlassToast.show(
        context,
        message: "No s'ha pogut actualitzar els preferits",
        variant: GlassToastVariant.error,
      );
    } finally {
      _favoriteInFlight = false;
    }
  }

  void _animateToExpanded({bool force = false}) {
    if (!force &&
        (_isCollapsing ||
            _expandController.value >= 0.99 ||
            _expandController.status == AnimationStatus.forward)) {
      return;
    }
    _expandController.animateTo(
      1.0,
      duration: const Duration(milliseconds: 320),
      curve: const Cubic(0.16, 1.0, 0.3, 1.0),
    );
  }

  void _animateToCollapsed({bool force = false}) {
    if (!force &&
        (_isCollapsing ||
            _expandController.value <= 0.01 ||
            _expandController.status == AnimationStatus.reverse)) {
      return;
    }
    _isCollapsing = true;
    _expandController.animateTo(
      0.0,
      duration: const Duration(milliseconds: 280),
      curve: const Cubic(0.16, 1.0, 0.3, 1.0),
    );
  }

  void _onDragStart(DragStartDetails details) {
    _dragStartY = details.globalPosition.dy;
    _dragStartValue = _expandController.value;
    _dragStartEntrance = _entranceController.value;
    _dragNetDelta = 0.0;
    _detentSpoken = false;
    _isCollapsing = false;
    _isDragging = true;
  }

  void _onDragUpdate(DragUpdateDetails details, double travelDistance) {
    if (!_isDragging || _isClosing) return;
    final dy = details.globalPosition.dy - _dragStartY; // + = downward
    _dragNetDelta += details.delta.dy;

    if (_dragStartValue <= 0.20 && dy > 0 && _expandController.value <= 0.001) {
      // 1:1 dismiss tracking: the collapsed preview shrinks under the
      // finger (the entrance controller drives the same envelope the
      // dismissal animation uses).
      final travel = _modalTargetHeight > 0 ? _modalTargetHeight : 1.0;
      _entranceController.value = (_dragStartEntrance - dy / travel).clamp(
        0.0,
        1.0,
      );
    } else if (dy < 0) {
      // Trigger-driven expansion: an upward swipe plays the full spring
      // expansion instead of tracking the finger 1:1 — a short or interrupted
      // swipe can never leave the sheet stuck half way.
      _isDragging = false;
      _animateToExpanded(force: true);
      if (!_detentSpoken) {
        _detentSpoken = true;
        AppGlassTheme.hapticSelect();
      }
      return;
    } else {
      // 1:1 collapse tracking: the envelope follows the finger downward.
      _expandController.value = (_dragStartValue - dy / travelDistance).clamp(
        0.0,
        1.0,
      );
    }

    // Detent haptic: one selectionClick when the drag crosses the 50%
    // expand boundary (plan §5 "sheet dock").
    if (!_detentSpoken) {
      final wasAbove = _dragStartValue >= 0.5;
      final isAbove = _expandController.value >= 0.5;
      if (wasAbove != isAbove) {
        _detentSpoken = true;
        AppGlassTheme.hapticSelect();
      }
    }
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    _isDragging = false;
    final velocity = details.primaryVelocity ?? 0.0; // + = downward

    if (_dragStartValue <= 0.20 &&
        _dragNetDelta > 0 &&
        _expandController.value <= 0.001) {
      // Downward gesture from the collapsed preview: dismiss or snap back.
      final entrance = _entranceController.value;
      if (velocity > 500 || entrance <= 0.35 || _dragNetDelta >= 80) {
        _dismissSheet(); // the dismissal speaks its own haptic
      } else {
        AppGlassTheme.hapticSelect(); // cancel outcome speaks
        _entranceController.animateTo(
          1.0,
          duration: const Duration(milliseconds: 280),
          curve: AppGlassTheme.spring,
        );
      }
      return;
    }

    // Settle: a velocity fling above 500 px/s wins over position; otherwise
    // the net displacement direction decides; micro-drags take the nearest
    // detent.
    bool expand;
    if (velocity.abs() > 500) {
      expand = velocity < 0;
    } else if (_dragNetDelta.abs() >= 24) {
      expand = _dragNetDelta < 0;
    } else {
      expand = _expandController.value >= 0.5;
    }

    if (expand) {
      _animateToExpanded(force: true);
    } else {
      _animateToCollapsed(force: true);
    }
    if (!_detentSpoken) {
      _detentSpoken = true;
      AppGlassTheme.hapticSelect(); // commit outcome speaks
    }
  }

  void _onDragCancel() {
    if (!_isDragging) return;
    _isDragging = false;
    AppGlassTheme.hapticSelect(); // cancel outcome speaks (was silent)
    if (_dragStartValue <= 0.20 &&
        _dragNetDelta > 0 &&
        _entranceController.value < _dragStartEntrance) {
      _entranceController.animateTo(
        1.0,
        duration: const Duration(milliseconds: 280),
        curve: AppGlassTheme.spring,
      );
    } else if (_expandController.value >= 0.5) {
      _animateToExpanded(force: true);
    } else {
      _animateToCollapsed(force: true);
    }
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
          LiquidProgressRing(
            size: 14,
            strokeWidth: 2.2,
            color: Color(0xFF00D4FF),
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

  Widget _buildErrorIndicator(String message, {VoidCallback? onRetry}) {
    return _ErrorShakeCard(message: message, onRetry: onRetry);
  }

  /// Static compact card body — constructed once per provider-driven build
  /// and captured by the morph builder; the entrance reveal (height + fade)
  /// wrappers are applied by the caller so animation ticks never rebuild
  /// this subtree (plan §4.2 morph decoupling).
  Widget _buildCompactCardBody(
    BuildContext context,
    PointPrecipitationState state,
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
          Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isLoading && !hasResult)
                      _buildLoadingIndicator()
                    else if (hasError && !hasResult)
                      _buildErrorIndicator(
                        state.errorMessage!,
                        onRetry: state.tappedPoint != null
                            ? () => ref
                                  .read(pointPrecipitationProvider.notifier)
                                  .calculateForPoint(
                                    state.tappedPoint!,
                                    locationName: state.locationName,
                                  )
                            : null,
                      )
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
      // A different tapped point invalidates the optimistic favorite flip.
      if (prev != null && prev.tappedPoint != next.tappedPoint) {
        _optimisticFavorite = null;
        _favoriteInFlight = false;
      }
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

    // Heavy subtrees constructed once per provider-driven build and captured
    // by the morph builder below: animation ticks (60-120 fps during the
    // expand morph and drag) then only rebuild the lightweight Opacity,
    // IgnorePointer and height wrappers around them — TimelinePlayerControls,
    // PrecipLineChart and StationDetailView never rebuild per tick
    // (plan §4.2 morph decoupling).
    final Widget dockControls = Container(
      key: _timelineDockKey,
      padding: EdgeInsets.fromLTRB(
        14,
        widget.useLateralLayout ? 6 : 12,
        14,
        widget.useLateralLayout ? 6 : 10,
      ),
      child: TimelinePlayerControls(isLandscape: widget.useLateralLayout),
    );
    final Widget compactBody = _buildCompactCardBody(context, effectiveState);
    final Widget? detailView = effectiveState.nearestStation != null
        ? StationDetailView(
            station: effectiveState.nearestStation!,
            distanceKm: effectiveState.stationDistanceKm,
            initialDetails: effectiveState.stationDetails,
            showHeader: false,
            scrollController: _detailScrollController,
            physics: _detailInteractive
                ? const BouncingScrollPhysics()
                : const NeverScrollableScrollPhysics(),
            onClose: _animateToCollapsed,
          )
        : null;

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
            // Captured for the 1:1 dismiss tracking in _onDragUpdate.
            _modalTargetHeight = targetHeight;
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
                    child: Semantics(
                      label: 'Tanca els detalls',
                      button: true,
                      excludeSemantics: true,
                      onTap: _animateToCollapsed,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          AppGlassTheme.hapticSelect();
                          _animateToCollapsed();
                        },
                        child: Container(
                          color: Colors.black.withValues(alpha: 0.45 * t),
                        ),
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
                        // Quantized morph-envelope blur (plan §6.3): never
                        // lerp LiquidGlassSettings.blur per frame — step it
                        // σ12 → σ6 → 0.
                        blurSigma: t < 0.4 ? 12.0 : (t < 0.8 ? 6.0 : 0.0),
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
                                  // Dead zone tightened to t > 0.12 so the
                                  // dock stays live while still mostly visible.
                                  ignoring: t > 0.12,
                                  child: dockControls,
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
                                                    // Entrance reveal wrappers
                                                    // (height + fade) applied
                                                    // here over the hoisted
                                                    // [compactBody].
                                                    child: ClipRect(
                                                      child: Align(
                                                        alignment: Alignment
                                                            .bottomCenter,
                                                        heightFactor:
                                                            entranceT,
                                                        child: Opacity(
                                                          opacity:
                                                              entranceOpacity,
                                                          child: compactBody,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),

                                            // 2. Full Station Detail View
                                            if (t >= 0.15 && detailView != null)
                                              Positioned.fill(
                                                child: Opacity(
                                                  opacity: ((t - 0.15) / 0.85)
                                                      .clamp(0.0, 1.0),
                                                  child: IgnorePointer(
                                                    ignoring: !_detailInteractive,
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
                                                          HapticFeedback.lightImpact();
                                                          _animateToCollapsed();
                                                        } else if (notification
                                                                is ScrollUpdateNotification &&
                                                            notification
                                                                    .metrics
                                                                    .pixels <
                                                                -70) {
                                                          HapticFeedback.lightImpact();
                                                          _animateToCollapsed();
                                                        }
                                                        return false;
                                                      },
                                                      child: detailView,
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

    final point = state.tappedPoint;
    final isFavorite =
        point != null &&
        favoritesAsync.value?.any(
              (f) =>
                  (f.latitude - point.latitude).abs() < 0.005 &&
                  (f.longitude - point.longitude).abs() < 0.005,
            ) ==
            true;
    // Optimistic flip while the toggle is in flight.
    final effectiveFavorite = _optimisticFavorite ?? isFavorite;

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
                HapticFeedback.lightImpact();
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
                backgroundColor: effectiveFavorite
                    ? const Color(0xFFF5A623).withValues(alpha: 0.22)
                    : Colors.white.withValues(alpha: 0.08),
                borderColor: effectiveFavorite
                    ? const Color(0xFFF5A623).withValues(alpha: 0.5)
                    : Colors.white.withValues(alpha: 0.16),
                glowColor: effectiveFavorite ? const Color(0xFFF5A623) : null,
                // In-flight guard: taps during the toggle are ignored; the
                // star flips optimistically. No tap-down haptic here — the
                // built-in BouncyPressable one already speaks.
                onTap: () => _toggleFavorite(state),
                child: Semantics(
                  label: effectiveFavorite
                      ? 'Elimina dels preferits'
                      : 'Afegeix als preferits',
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    transitionBuilder: (child, animation) => ScaleTransition(
                      scale: CurvedAnimation(
                        parent: animation,
                        curve: AppGlassTheme.spring,
                      ),
                      child: child,
                    ),
                    child: Icon(
                      effectiveFavorite
                          ? CupertinoIcons.star_fill
                          : CupertinoIcons.star,
                      key: ValueKey<bool>(effectiveFavorite),
                      size: 15,
                      color: effectiveFavorite
                          ? const Color(0xFFF5A623)
                          : Colors.white70,
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 6),

            // Chevron Button: expands if collapsed, collapses if expanded —
            // a single chevron rotating on the house spring.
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
                child: Semantics(
                  label: t > 0.5 ? 'Redueix els detalls' : 'Amplia els detalls',
                  child: AnimatedRotation(
                    turns: t > 0.5 ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 260),
                    curve: AppGlassTheme.spring,
                    child: const Icon(
                      CupertinoIcons.chevron_up,
                      size: 15,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],

            // Close button: always dismisses the modal completely (only the
            // timeline dock remains); collapsing back to the preview is the
            // chevron's job.
            CupertinoCrystalPill(
              padding: const EdgeInsets.all(6),
              borderRadius: 10,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
              borderColor: Colors.white.withValues(alpha: 0.16),
              onTap: _dismissSheet,
              child: Semantics(
                label: 'Tanca',
                child: const Icon(
                  CupertinoIcons.xmark,
                  size: 15,
                  color: Colors.white70,
                ),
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
            // mm readout: 220 ms fade + rise on reload, isolated repaints.
            RepaintBoundary(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.2),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: Text(
                  totalMm.toStringAsFixed(1),
                  key: ValueKey<String>(totalMm.toStringAsFixed(1)),
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    color: Color(0xFF00D4FF),
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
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
