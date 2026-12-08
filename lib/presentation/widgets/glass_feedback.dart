import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/app_glass_theme.dart';
import 'cupertino_glass.dart';

/// Shared feedback components for the Apple Liquid Crystal language:
/// [GlassToast] (replaces every Material SnackBar), [LiquidProgressRing]
/// (replaces every CircularProgressIndicator), [CameraFlyTo] (animated map
/// flights), and [GlassDragHandle] (the one standardized sheet handle).

// ─────────────────────────────────────────────────────────────────────────────
// GlassToast
// ─────────────────────────────────────────────────────────────────────────────

enum GlassToastVariant { info, success, warning, error }

/// Translucent crystal toast presented via the root overlay.
///
/// Replaces Material SnackBars: entrance is a spring scale 0.94→1.0 with a
/// 10 px rise, hold, then fade-out. Haptics by variant: success →
/// [AppGlassTheme.hapticSuccess], warning → [AppGlassTheme.hapticImpact],
/// error → [AppGlassTheme.hapticError], info → silent.
abstract final class GlassToast {
  static OverlayEntry? _current;

  static void show(
    BuildContext context, {
    required String message,
    GlassToastVariant variant = GlassToastVariant.info,
    IconData? icon,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 3),
    double bottomOffset = 120,
  }) {
    _current?.remove();
    _current = null;

    switch (variant) {
      case GlassToastVariant.success:
        AppGlassTheme.hapticSuccess().ignore();
      case GlassToastVariant.warning:
        AppGlassTheme.hapticImpact();
      case GlassToastVariant.error:
        AppGlassTheme.hapticError();
      case GlassToastVariant.info:
        break;
    }

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    final entry = OverlayEntry(
      builder: (context) => _GlassToastView(
        message: message,
        variant: variant,
        icon: icon,
        actionLabel: actionLabel,
        onAction: onAction,
        holdDuration: duration,
        bottomOffset: bottomOffset,
        onDismissed: () {
          _current?.remove();
          _current = null;
        },
      ),
    );
    _current = entry;
    overlay.insert(entry);
  }
}

class _GlassToastView extends StatefulWidget {
  final String message;
  final GlassToastVariant variant;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration holdDuration;
  final double bottomOffset;
  final VoidCallback onDismissed;

  const _GlassToastView({
    required this.message,
    required this.variant,
    required this.icon,
    required this.actionLabel,
    required this.onAction,
    required this.holdDuration,
    required this.bottomOffset,
    required this.onDismissed,
  });

  @override
  State<_GlassToastView> createState() => _GlassToastViewState();
}

class _GlassToastViewState extends State<_GlassToastView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _holdTimer;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
      reverseDuration: const Duration(milliseconds: 220),
    );
    final reduced = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (reduced) {
      _controller.value = 1.0;
    } else {
      _controller.forward();
    }
    _holdTimer = Timer(widget.holdDuration, _dismiss);
  }

  void _dismiss() {
    if (_dismissed || !mounted) return;
    _dismissed = true;
    _holdTimer?.cancel();
    final reduced = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (reduced) {
      widget.onDismissed();
      return;
    }
    _controller.reverse().whenComplete(widget.onDismissed);
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  (IconData, Color) get _visuals => switch (widget.variant) {
    GlassToastVariant.info => (
      CupertinoIcons.info_circle_fill,
      const Color(0xFF60A5FA),
    ),
    GlassToastVariant.success => (
      CupertinoIcons.checkmark_circle_fill,
      const Color(0xFF34C759),
    ),
    GlassToastVariant.warning => (
      CupertinoIcons.exclamationmark_triangle_fill,
      const Color(0xFFFFB020),
    ),
    GlassToastVariant.error => (
      CupertinoIcons.exclamationmark_circle_fill,
      const Color(0xFFFF453A),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final (iconData, iconColor) = _visuals;

    return Positioned(
      left: 20,
      right: 20,
      bottom: widget.bottomOffset,
      child: SafeArea(
        child: Center(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final t = AppGlassTheme.spring.transform(_controller.value);
              return Opacity(
                opacity: t.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, 10 * (1 - t)),
                  child: Transform.scale(
                    scale: lerpDouble(0.94, 1.0, t),
                    child: child,
                  ),
                ),
              );
            },
            child: Material(
              // The toast lives in the root overlay, outside any Material
              // ancestor: without this, text inherits the framework's
              // yellow-underline "missing Material" default style.
              type: MaterialType.transparency,
              child: CupertinoGlassContainer(
                borderRadius: 16,
                // Transient toast over an animating map: solid crystal scrim
                // instead of a live backdrop blur (no per-frame re-blur).
                enableBlur: false,
                blurFallbackColor: const Color(0xCC182430),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(iconData, size: 18, color: iconColor),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        widget.message,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (widget.actionLabel != null) ...[
                      const SizedBox(width: 10),
                      CupertinoCrystalPill(
                        backgroundColor: Colors.white.withValues(alpha: 0.12),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        onTap: () {
                          widget.onAction?.call();
                          _dismiss();
                        },
                        child: Text(
                          widget.actionLabel!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// LiquidProgressRing
// ─────────────────────────────────────────────────────────────────────────────

/// Crystal progress ring. Indeterminate: 270° arc rotating at 900 ms/turn.
/// Determinate: arc fraction = [progress]. Replaces Material
/// [CircularProgressIndicator] everywhere in the crystal UI.
class LiquidProgressRing extends StatefulWidget {
  final double size;
  final double strokeWidth;
  final Color color;

  /// Null → indeterminate spin; 0.0–1.0 → determinate arc.
  final double? progress;

  const LiquidProgressRing({
    super.key,
    this.size = 24,
    this.strokeWidth = 2.2,
    this.color = const Color(0xFF60A5FA),
    this.progress,
  });

  @override
  State<LiquidProgressRing> createState() => _LiquidProgressRingState();
}

class _LiquidProgressRingState extends State<LiquidProgressRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.progress == null) {
      final reduced = WidgetsBinding
          .instance
          .platformDispatcher
          .accessibilityFeatures
          .disableAnimations;
      if (!reduced) _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sweep = widget.progress != null
        ? (widget.progress!.clamp(0.0, 1.0) * 2 * 3.141592653589793)
        : 1.5 * 3.141592653589793;

    return AnimatedBuilder(
      animation: _spin,
      builder: (context, _) => CustomPaint(
        size: Size.square(widget.size),
        painter: _RingPainter(
          sweep: sweep,
          startAngle:
              -0.5 * 3.141592653589793 + _spin.value * 2 * 3.141592653589793,
          strokeWidth: widget.strokeWidth,
          color: widget.color,
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double sweep;
  final double startAngle;
  final double strokeWidth;
  final Color color;

  const _RingPainter({
    required this.sweep,
    required this.startAngle,
    required this.strokeWidth,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweep,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.sweep != sweep ||
      old.startAngle != startAngle ||
      old.strokeWidth != strokeWidth ||
      old.color != color;
}

// ─────────────────────────────────────────────────────────────────────────────
// CameraFlyTo
// ─────────────────────────────────────────────────────────────────────────────

/// Animated map camera flight. flutter_map's `move` is a teleport; this
/// tweens center + zoom over ~520 ms on the house flight curve, cancelling
/// any previous flight. Call [cancel] when the user grabs the map.
abstract final class CameraFlyTo {
  static Ticker? _active;

  /// Should be invoked from the map's event stream when the user initiates a
  /// gesture (event source != MapEventSource.mapController).
  static void cancel() {
    _active?.stop();
    _active = null;
  }

  static bool get isFlying => _active != null;

  static void animate({
    required MapController mapController,
    required LatLng target,
    required double zoom,
    Duration duration = const Duration(milliseconds: 520),
    Curve curve = const Cubic(0.22, 1.0, 0.36, 1.0),
    VoidCallback? onArrive,
  }) {
    _start(
      mapController: mapController,
      duration: duration,
      curve: curve,
      onArrive: onArrive,
      project: (v) => (
        LatLng(
          lerpDouble(mapController.camera.center.latitude, target.latitude, v)!,
          lerpDouble(
            mapController.camera.center.longitude,
            target.longitude,
            v,
          )!,
        ),
        lerpDouble(mapController.camera.zoom, zoom, v)!,
      ),
    );
  }

  /// Flight to fit [bounds] (search-result selection pattern).
  static void animateToBounds({
    required MapController mapController,
    required LatLngBounds bounds,
    double maxZoom = 17.0,
    EdgeInsets padding = EdgeInsets.zero,
    Duration duration = const Duration(milliseconds: 550),
    Curve curve = const Cubic(0.22, 1.0, 0.36, 1.0),
    VoidCallback? onArrive,
  }) {
    final fitted = CameraFit.bounds(
      bounds: bounds,
      maxZoom: maxZoom,
      padding: padding,
    ).fit(mapController.camera);
    _start(
      mapController: mapController,
      duration: duration,
      curve: curve,
      onArrive: onArrive,
      project: (v) => (
        LatLng(
          lerpDouble(
            mapController.camera.center.latitude,
            fitted.center.latitude,
            v,
          )!,
          lerpDouble(
            mapController.camera.center.longitude,
            fitted.center.longitude,
            v,
          )!,
        ),
        lerpDouble(mapController.camera.zoom, fitted.zoom, v)!,
      ),
    );
  }

  static void _start({
    required MapController mapController,
    required Duration duration,
    required Curve curve,
    required VoidCallback? onArrive,
    required (LatLng, double) Function(double v) project,
  }) {
    cancel();
    final ticker = Ticker((elapsed) {
      final t = (elapsed.inMicroseconds / duration.inMicroseconds).clamp(
        0.0,
        1.0,
      );
      final v = curve.transform(t);
      final (center, zoom) = project(v);
      try {
        mapController.move(center, zoom);
      } catch (_) {
        // Map disposed mid-flight.
        _active?.stop();
        _active = null;
        return;
      }
      if (t >= 1.0) {
        _active?.stop();
        _active = null;
        onArrive?.call();
      }
    });
    _active = ticker;
    ticker.start();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// GlassDragHandle
// ─────────────────────────────────────────────────────────────────────────────

/// The one standardized sheet drag handle: 40×5 crystal capsule that widens
/// and brightens while grabbed. [onToggle] implements tap-to-toggle (iOS
/// handle behavior); the parent drag surface fires the grab haptic.
class GlassDragHandle extends StatelessWidget {
  final bool isGrabbed;
  final VoidCallback? onToggle;

  const GlassDragHandle({super.key, this.isGrabbed = false, this.onToggle});

  @override
  Widget build(BuildContext context) {
    final handle = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      curve: AppGlassTheme.spring,
      width: isGrabbed ? 48 : 40,
      height: 5,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: isGrabbed ? 0.45 : 0.32),
        borderRadius: BorderRadius.circular(3),
      ),
    );

    if (onToggle == null) return handle;
    return GestureDetector(onTap: onToggle, child: handle);
  }
}
