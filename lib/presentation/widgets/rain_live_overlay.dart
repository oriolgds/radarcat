/// In-app Liquid Crystal Live Update (LIVE_UPDATE_PLAN.md §3): appears with a
/// spring slide + scale below the status bar, expands to reveal an animated
/// rain icon and a ticking countdown, and auto-dismisses after ~8 s. Tapping
/// dismisses. Liquid Crystal rules honored: a single blur pass (no nested
/// backdrops), and the two dynamic layers — rain animation and countdown —
/// each live in their own RepaintBoundary so they never re-blur the glass.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/rain_alert/rain_live_update_state.dart';
import 'cupertino_glass.dart';

/// Root navigator key: lets the controller insert the overlay above every
/// screen without carrying a BuildContext through the core layer. Pass it to
/// the app's `MaterialApp.navigatorKey`.
final GlobalKey<NavigatorState> rainLiveNavigatorKey =
    GlobalKey<NavigatorState>();

/// Phase accent shared by the gem tint and the title color.
Color _accentFor(RainLivePhase phase) => switch (phase) {
  RainLivePhase.watching => const Color(0xFF32ADE6),
  RainLivePhase.imminent => const Color(0xFF0A84FF),
  RainLivePhase.ongoing => const Color(0xFF0A84FF),
  RainLivePhase.closed => const Color(0xFF32ADE6),
};

/// Controller between the core dispatcher and the overlay UI. Holds the
/// current state and the entry; the card animates in on [show] and out on
/// [dismiss].
class RainLiveOverlayController {
  RainLiveOverlayController._();

  static final RainLiveOverlayController instance =
      RainLiveOverlayController._();

  /// Non-null while the overlay is visible.
  final ValueNotifier<RainLiveUpdateState?> current = ValueNotifier(null);

  OverlayEntry? _entry;
  VoidCallback? _onDismissRequested;

  /// Presents [state]. Returns false when no root navigator is attached yet
  /// (e.g. a gate check that races app startup) so the dispatcher can fall
  /// back to the system notification.
  bool show(RainLiveUpdateState state) {
    final navigator = rainLiveNavigatorKey.currentState;
    final overlay = navigator?.overlay;
    if (overlay == null) return false;
    if (_entry == null) {
      _entry = OverlayEntry(builder: (_) => const _RainLiveOverlayCard());
      overlay.insert(_entry!);
    }
    current.value = state;
    return true;
  }

  void dismiss() {
    debugPrint('RainLiveOverlay.dismiss called, entry=${_entry != null}');
    if (_entry == null) return;
    _onDismissRequested?.call();
  }

  void _removeEntry() {
    _entry?.remove();
    _entry = null;
    current.value = null;
  }
}

class _RainLiveOverlayCard extends StatefulWidget {
  const _RainLiveOverlayCard();

  @override
  State<_RainLiveOverlayCard> createState() => _RainLiveOverlayCardState();
}

class _RainLiveOverlayCardState extends State<_RainLiveOverlayCard>
    with SingleTickerProviderStateMixin {
  // Apple spring deceleration curve (AGENTS.md §2.4).
  static const Curve _spring = Cubic(0.16, 1.0, 0.3, 1.0);
  static const Duration _autoDismissAfter = Duration(seconds: 8);

  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    reverseDuration: const Duration(milliseconds: 260),
  );

  late final Animation<double> _slide = CurvedAnimation(
    parent: _motion,
    curve: _spring,
    reverseCurve: Curves.easeIn,
  );

  Timer? _autoDismiss;
  Timer? _minuteTick;
  RainLiveUpdateState? _state;
  bool _dismissPending = false;

  @override
  void initState() {
    super.initState();
    RainLiveOverlayController.instance._onDismissRequested = _dismiss;
    RainLiveOverlayController.instance.current.addListener(_onStateChanged);
    // Once the exit animation settles, take the entry out of the overlay
    // after the frame completes (removing it mid-frame is unsafe).
    _motion.addStatusListener((status) {
      if (status != AnimationStatus.dismissed || !_dismissPending) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_dismissPending) {
          RainLiveOverlayController.instance._removeEntry();
        }
      });
    });
    _onStateChanged();
  }

  @override
  void dispose() {
    RainLiveOverlayController.instance.current.removeListener(_onStateChanged);
    _autoDismiss?.cancel();
    _minuteTick?.cancel();
    _motion.dispose();
    super.dispose();
  }

  void _onStateChanged() {
    final state = RainLiveOverlayController.instance.current.value;
    if (state == null || state == _state) return;
    if (!mounted) return;
    setState(() => _state = state);
    _dismissPending = false;
    _autoDismiss?.cancel();
    _minuteTick?.cancel();
    // Countdown ticks every minute; each tick repaints only the text
    // RepaintBoundary, never the glass container.
    _minuteTick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
    _autoDismiss = Timer(_autoDismissAfter, _dismiss);
    HapticFeedback.lightImpact();
    _motion.forward(from: _motion.value < 1 ? _motion.value : 0);
  }

  void _dismiss() {
    if (_dismissPending || !mounted) return;
    _dismissPending = true;
    _autoDismiss?.cancel();
    _minuteTick?.cancel();
    _motion.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    return AnimatedBuilder(
      animation: _motion,
      builder: (context, child) {
        // Park fully off-screen while the entry exists but nothing is shown.
        if (state == null) return const SizedBox.shrink();
        return Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.only(top: 10, left: 16, right: 16),
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, -1.4),
                    end: Offset.zero,
                  ).animate(_slide),
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.92, end: 1).animate(_slide),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: _buildCard(state),
    );
  }

  Widget _buildCard(RainLiveUpdateState? state) {
    if (state == null) return const SizedBox.shrink();
    final accent = _accentFor(state.phase);
    final title = switch (state.phase) {
      RainLivePhase.watching => 'Vigilància de pluja',
      RainLivePhase.imminent => 'Pluja a ${state.locationName}',
      RainLivePhase.ongoing => 'Pluja en curs',
      RainLivePhase.closed => '',
    };
    return FadeTransition(
      opacity: _slide,
      child: GestureDetector(
        onTap: _dismiss,
        child: CupertinoGlassContainer(
          borderRadius: 24,
          blurSigma: 24,
          backgroundColor: const Color(0x30182438),
          borderColor: Colors.white.withValues(alpha: 0.20),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(child: _RainGem(accent: accent)),
              const SizedBox(width: 12),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  // Dynamic value isolated from the glass surface
                  // (AGENTS.md §4.2): ticks never re-blur the container.
                  RepaintBoundary(
                    child: Text(
                      rainLiveCountdownText(
                        _state!,
                        nowUtc: DateTime.now().toUtc(),
                      ),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.55),
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Animated rain gem: phase-tinted crystal circle with falling drops drawn by
/// a lightweight CustomPainter (no Lottie asset needed) in its own
/// RepaintBoundary.
class _RainGem extends StatefulWidget {
  final Color accent;

  const _RainGem({required this.accent});

  @override
  State<_RainGem> createState() => _RainGemState();
}

class _RainGemState extends State<_RainGem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fall = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _fall.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _fall,
      builder: (context, _) => Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.accent.withValues(alpha: 0.18),
          border: Border.all(
            color: widget.accent.withValues(alpha: 0.55),
            width: 1,
          ),
        ),
        child: CustomPaint(
          painter: _RainDropsPainter(
            progress: _fall.value,
            color: widget.accent,
          ),
        ),
      ),
    );
  }
}

class _RainDropsPainter extends CustomPainter {
  final double progress;
  final Color color;

  static const int _dropCount = 7;

  _RainDropsPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.85)
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < _dropCount; i++) {
      // Golden-ratio-ish horizontal spread so the drops never align.
      final x = ((i * 0.618034) % 1) * size.width;
      final phase = (progress + i / _dropCount) % 1;
      final y = phase * size.height;
      final fade = (1 - phase) * (phase * 4).clamp(0.0, 1.0);
      paint.color = color.withValues(alpha: 0.15 + 0.7 * fade);
      canvas.drawLine(
        Offset(x, y),
        Offset(x, math.min(y + 5, size.height)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RainDropsPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
