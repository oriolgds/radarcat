import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../core/theme/app_glass_theme.dart';

/// Apple Liquid Glass standard continuous translucent card gradient
const kAppleCardBackgroundGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0x351E2E42), Color(0x1F121C29)],
);

/// Directional specular rim gradient (bright topLeft 0.32 to subtle bottomRight 0.05)
const kAppleCardBorderGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [
    Color(0x52FFFFFF), // Colors.white.withValues(alpha: 0.32)
    Color(0x0DFFFFFF), // Colors.white.withValues(alpha: 0.05)
  ],
);

/// Crystal capsule styling for every Material [Tooltip] on map chrome —
/// translucent tint + specular rim instead of the default opaque grey box.
const kCrystalTooltipDecoration = BoxDecoration(
  color: Color(0xCC182430),
  borderRadius: BorderRadius.all(Radius.circular(10)),
  border: Border.fromBorderSide(
    BorderSide(color: Color(0x59FFFFFF), width: 0.8),
  ),
);

const kCrystalTooltipTextStyle = TextStyle(
  color: Colors.white,
  fontSize: 12,
  fontWeight: FontWeight.w600,
  decoration: TextDecoration.none,
);


/// Interactive tactile pressable wrapper with Apple spring physics scale.
///
/// Press-in compresses with `easeOutCubic`; release returns through the house
/// spring with a subtle jelly overshoot past the rest position. Haptics are
/// built in (light impact on activation, medium on long-press) so call sites
/// must NOT fire their own tap haptics — pass [enableHaptic] = false to opt
/// out and fire a custom one.
class BouncyPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scaleDown;
  final Duration duration;
  final HitTestBehavior behavior;

  /// Fire the built-in haptic language on activation (light impact) and
  /// long-press (medium impact). Disable when the call site needs a custom
  /// haptic pattern (e.g. selectionClick for segmented snapping).
  final bool enableHaptic;

  /// Disabled state: dims to 40% and ignores pointers.
  final bool enabled;

  const BouncyPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scaleDown = 0.96,
    this.duration = AppGlassTheme.durPress,
    this.behavior = HitTestBehavior.translucent,
    this.enableHaptic = true,
    this.enabled = true,
  });

  @override
  State<BouncyPressable> createState() => _BouncyPressableState();
}

class _BouncyPressableState extends State<BouncyPressable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _tapped = false;
  bool _isReleasing = false;
  double _releaseFrom = 0.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      // Jelly return: slower than the compress, with overshoot phase.
      reverseDuration: const Duration(milliseconds: 280),
      lowerBound: 0.0,
      upperBound: 1.0,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Press phase: 1.0 → scaleDown on easeOutCubic.
  /// Release phase (t falling 1→0): scaleDown → slight overshoot → 1.0,
  /// the Apple jelly settle.
  double _scaleFor(double t) {
    if (!_isReleasing) {
      return lerpDouble(1.0, widget.scaleDown, Curves.easeOutCubic.transform(t))!;
    }
    final r = 1.0 - t;
    const overshoot = 1.018;
    if (r < 0.65) {
      final p = Curves.easeOut.transform(r / 0.65);
      return lerpDouble(_releaseFrom, overshoot, p)!;
    }
    final p = Curves.easeOutCubic.transform((r - 0.65) / 0.35);
    return lerpDouble(overshoot, 1.0, p)!;
  }

  void _beginRelease() {
    _releaseFrom =
        lerpDouble(1.0, widget.scaleDown, Curves.easeOutCubic.transform(_controller.value))!;
    _isReleasing = true;
    _controller.reverse();
  }

  void _onTapDown(TapDownDetails details) {
    _tapped = false;
    _isReleasing = false;
    if (widget.enabled && (widget.onTap != null || widget.onLongPress != null)) {
      _controller.forward();
    }
  }

  void _onTapUp(TapUpDetails details) {
    _handleTap();
  }

  void _onTap() {
    _handleTap();
  }

  void _handleTap() {
    if (_tapped) return;
    _tapped = true;
    if (widget.enabled && widget.onTap != null) {
      if (widget.enableHaptic) AppGlassTheme.hapticTap();
      _beginRelease();
      widget.onTap!();
    }
  }

  void _onTapCancel() {
    if (widget.enabled && (widget.onTap != null || widget.onLongPress != null)) {
      if (_controller.value > 0.02) {
        _beginRelease();
      } else {
        _isReleasing = true;
        _controller.value = 0.0;
      }
    }
  }

  void _onLongPress() {
    if (widget.enabled && widget.onLongPress != null) {
      if (widget.enableHaptic) AppGlassTheme.hapticImpact();
      _beginRelease();
      widget.onLongPress!();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return IgnorePointer(
        child: Opacity(opacity: 0.4, child: widget.child),
      );
    }

    return Semantics(
      button: widget.onTap != null,
      enabled: true,
      child: MouseRegion(
        cursor: widget.onTap != null
            ? SystemMouseCursors.click
            : MouseCursor.defer,
        child: GestureDetector(
          behavior: widget.behavior,
          onTap: widget.onTap != null ? _onTap : null,
          onTapDown: _onTapDown,
          onTapUp: _onTapUp,
          onTapCancel: _onTapCancel,
          onLongPress: widget.onLongPress != null ? _onLongPress : null,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) => Transform.scale(
              scale: _scaleFor(_controller.value),
              child: child,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Directional specular highlight rim painter simulating Apple's physical top-left light incidence.
class SpecularBorderPainter extends CustomPainter {
  final double borderRadius;
  final BorderRadius? customBorderRadius;
  final double borderWidth;
  final Gradient gradient;
  final bool hideTopBorder;
  final bool hideBottomBorder;

  const SpecularBorderPainter({
    required this.borderRadius,
    this.customBorderRadius,
    required this.borderWidth,
    required this.gradient,
    this.hideTopBorder = false,
    this.hideBottomBorder = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || borderWidth <= 0) return;
    final rect = Offset.zero & size;
    final rrect = customBorderRadius != null
        ? customBorderRadius!.toRRect(rect.deflate(borderWidth / 2))
        : RRect.fromRectAndRadius(
            rect.deflate(borderWidth / 2),
            Radius.circular(borderRadius),
          );

    canvas.save();
    if (hideTopBorder) {
      canvas.clipRect(
        Rect.fromLTRB(-1, borderWidth, size.width + 1, size.height + 1),
      );
    }
    if (hideBottomBorder) {
      canvas.clipRect(
        Rect.fromLTRB(-1, -1, size.width + 1, size.height - borderWidth),
      );
    }

    final paint = Paint()
      ..shader = gradient.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = borderWidth;
    canvas.drawRRect(rrect, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SpecularBorderPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.customBorderRadius != customBorderRadius ||
        oldDelegate.borderWidth != borderWidth ||
        oldDelegate.gradient != gradient ||
        oldDelegate.hideTopBorder != hideTopBorder ||
        oldDelegate.hideBottomBorder != hideBottomBorder;
  }
}

typedef _SpecularBorderPainter = SpecularBorderPainter;

/// Standard Cupertino Glass Container featuring authentic Apple Liquid Glass rendering,
/// directional specular highlight gradient border, realistic refraction, and smooth continuous squircle corners.
class CupertinoGlassContainer extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final BorderRadius? customBorderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? width;
  final double? height;
  final BoxConstraints? constraints;
  final Color? backgroundColor;
  final Gradient? backgroundGradient;
  final Color? borderColor;
  final double borderWidth;
  final double blurSigma;
  final bool enableBlur;
  final List<BoxShadow>? boxShadow;
  final Gradient? borderGradient;
  final GlassQuality quality;
  final bool hideTopBorder;
  final bool hideBottomBorder;

  /// Set on glass floating directly over the live map PlatformView so the
  /// live tiles show through (BackdropFilter path) instead of a captured
  /// texture slab.
  final bool platformViewBackdrop;

  final Clip clipBehavior;

  const CupertinoGlassContainer({
    super.key,
    required this.child,
    this.borderRadius = 22.0,
    this.customBorderRadius,
    this.padding,
    this.margin,
    this.width,
    this.height,
    this.constraints,
    this.backgroundColor,
    this.backgroundGradient,
    this.borderColor,
    this.borderWidth = 1.0,
    this.blurSigma = 22.0,
    this.enableBlur = true,
    this.boxShadow,
    this.borderGradient,
    this.quality = GlassQuality.standard,
    this.hideTopBorder = false,
    this.hideBottomBorder = false,
    this.platformViewBackdrop = false,
    this.clipBehavior = Clip.antiAlias,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveBorderRadius =
        customBorderRadius ?? BorderRadius.circular(borderRadius);
    final effectiveBg = backgroundColor ?? const Color(0x38162232);
    final effectiveGradient =
        borderGradient ??
        LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            borderColor ?? Colors.white.withValues(alpha: 0.32),
            Colors.white.withValues(alpha: 0.05),
          ],
        );
    final effectiveShadow =
        boxShadow ??
        [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ];

    Widget content = Container(
      width: width,
      height: height,
      constraints: constraints,
      decoration: BoxDecoration(
        borderRadius: effectiveBorderRadius,
        boxShadow: effectiveShadow,
      ),
      child: ClipRRect(
        borderRadius: effectiveBorderRadius,
        clipBehavior: clipBehavior,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            // Layer 0: GPU-isolated liquid glass backdrop with authentic iOS 27
            // luminous optics (refraction, frost cloud, rim lighting) via
            // AdaptiveGlass; falls back automatically on Skia/Web/desktop.
            Positioned.fill(
              child: RepaintBoundary(
                child: (enableBlur && blurSigma > 0)
                    ? AdaptiveGlass(
                        shape: LiquidRoundedSuperellipse(
                          borderRadius: borderRadius,
                        ),
                        settings: AppGlassTheme.luminousSurface(
                          blur: blurSigma.clamp(0.0, 24.0),
                          tint: effectiveBg,
                        ),
                        quality: quality,
                        platformViewBackdrop: platformViewBackdrop,
                        allowElevation: false,
                        child: backgroundGradient != null
                            ? DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: backgroundGradient,
                                ),
                              )
                            : const SizedBox.expand(),
                      )
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          color: backgroundGradient == null
                              ? effectiveBg
                              : null,
                          gradient: backgroundGradient,
                          borderRadius: effectiveBorderRadius,
                        ),
                      ),
              ),
            ),

            // Layer 1: Directional specular highlight border overlay
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _SpecularBorderPainter(
                    borderRadius: borderRadius,
                    customBorderRadius: customBorderRadius,
                    borderWidth: borderWidth,
                    gradient: effectiveGradient,
                    hideTopBorder: hideTopBorder,
                    hideBottomBorder: hideBottomBorder,
                  ),
                ),
              ),
            ),

            // Layer 2: Isolated child content on its own GPU compositor layer
            RepaintBoundary(
              child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
            ),
          ],
        ),
      ),
    );

    if (margin != null) {
      content = Padding(padding: margin!, child: content);
    }

    return content;
  }
}

/// Inset Grouped card container (iOS Settings / Apple Maps style) with liquid crystal depth
class CupertinoInsetGroup extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final Color? backgroundColor;

  const CupertinoInsetGroup({
    super.key,
    required this.children,
    this.padding,
    this.margin,
    this.borderRadius = 18.0,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveBg = backgroundColor ?? const Color(0x28182436);
    final content = AnimatedContainer(
      duration: AppGlassTheme.durSwap,
      curve: AppGlassTheme.spring,
      decoration: BoxDecoration(
        color: effectiveBg,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _SpecularBorderPainter(
                    borderRadius: borderRadius,
                    borderWidth: 0.8,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: 0.36),
                        Colors.white.withValues(alpha: 0.05),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(borderRadius),
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ],
      ),
    );

    if (margin != null) {
      return Padding(padding: margin!, child: content);
    }
    return content;
  }
}

/// Hairline separator for inset grouped lists
class CupertinoHairlineDivider extends StatelessWidget {
  final double indent;
  final double endIndent;

  const CupertinoHairlineDivider({
    super.key,
    this.indent = 16.0,
    this.endIndent = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    // Gradient hairline: fades out at the edges like iOS 26 separators
    // instead of a hard flat line.
    return Container(
      margin: EdgeInsets.only(left: indent, right: endIndent),
      height: 0.6,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Colors.transparent,
            Colors.white.withValues(alpha: 0.14),
            Colors.white.withValues(alpha: 0.14),
            Colors.transparent,
          ],
          stops: const [0.0, 0.08, 0.92, 1.0],
        ),
      ),
    );
  }
}

/// Apple-style sliding segmented control pill with authentic Liquid Crystal styling,
/// organic jelly stretch dynamics, and dynamic specular refraction glint.
class CupertinoSlidingPillControl<T> extends StatefulWidget {
  final T selectedValue;
  final ValueChanged<T> onValueChanged;
  final List<CupertinoPillOption<T>> options;

  const CupertinoSlidingPillControl({
    super.key,
    required this.selectedValue,
    required this.onValueChanged,
    required this.options,
  });

  @override
  State<CupertinoSlidingPillControl<T>> createState() =>
      _CupertinoSlidingPillControlState<T>();
}

class _CupertinoSlidingPillControlState<T>
    extends State<CupertinoSlidingPillControl<T>>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slideController;
  late final Animation<double> _slideAnimation;
  int _previousIndex = 0;
  int _targetIndex = 0;

  @override
  void initState() {
    super.initState();
    _targetIndex = widget.options.indexWhere(
      (o) => o.value == widget.selectedValue,
    );
    if (_targetIndex < 0) _targetIndex = 0;
    _previousIndex = _targetIndex;

    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _slideAnimation = CurvedAnimation(
      parent: _slideController,
      curve: AppGlassTheme.spring,
    );
    _slideController.value = 1.0;
  }

  @override
  void didUpdateWidget(covariant CupertinoSlidingPillControl<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedValue != widget.selectedValue ||
        oldWidget.options.length != widget.options.length) {
      final newIndex = widget.options.indexWhere(
        (o) => o.value == widget.selectedValue,
      );
      if (newIndex >= 0) {
        _previousIndex = _targetIndex.clamp(0, widget.options.length - 1);
        _targetIndex = newIndex;
        _slideController.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _slideController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppGlassTheme.pillTint,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Directional specular border for the track well
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _SpecularBorderPainter(
                  borderRadius: 16,
                  borderWidth: 0.8,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withValues(alpha: 0.28),
                      Colors.white.withValues(alpha: 0.05),
                    ],
                  ),
                ),
              ),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final count = widget.options.length;
              final itemWidth =
                  (constraints.maxWidth - (count - 1) * 4) / count;

              return AnimatedBuilder(
                animation: _slideAnimation,
                builder: (context, _) {
                  final progress = _slideAnimation.value;
                  final startX = _previousIndex * (itemWidth + 4);
                  final endX = _targetIndex * (itemWidth + 4);
                  final isMovingRight = endX > startX;
                  final hasMovement = (endX - startX).abs() > 0.1;

                  // Organic liquid crystal jelly stretch dynamics
                  final rawStretch = hasMovement
                      ? math.sin(progress * math.pi)
                      : 0.0;
                  final stretch = rawStretch * 10.0;

                  final double currentLeft;
                  if (hasMovement) {
                    final baseLeft = lerpDouble(startX, endX, progress)!;
                    currentLeft = isMovingRight
                        ? baseLeft - (rawStretch * 2.0)
                        : baseLeft - (rawStretch * 8.0);
                  } else {
                    currentLeft = endX;
                  }
                  final currentWidth = itemWidth + stretch;

                  // Specular glint sweep across the glass surface during motion
                  final glintSweepX = isMovingRight
                      ? lerpDouble(-1.2, 1.4, progress)!
                      : lerpDouble(1.4, -1.2, progress)!;

                  return Stack(
                    children: [
                      // Liquid Crystal Sliding Pill
                      Positioned(
                        left: currentLeft,
                        top: 0,
                        bottom: 0,
                        width: currentWidth,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            // Liquid Crystal Gradient: Deep sapphire to luminous cyan-tinted core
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
                              // Outer liquid bloom glow
                              BoxShadow(
                                color: const Color(0xFF007AFF)
                                    .withValues(alpha: 0.55),
                                blurRadius: 16,
                                spreadRadius: 1,
                                offset: const Offset(0, 2),
                              ),
                              // Core electric cyan reflection
                              BoxShadow(
                                color: const Color(0xFF00D4FF)
                                    .withValues(alpha: 0.35),
                                blurRadius: 8,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Stack(
                              children: [
                                // Layer 1: Top Bevel Specular Sheen (authentic Apple curved glass reflection)
                                Positioned(
                                  top: 0,
                                  left: 0,
                                  right: 0,
                                  height: 20,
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

                                // Layer 2: Moving Specular Glint Sweep (refracts across crystal as it slides).
                                // Alpha rides the jelly stretch so the glint is
                                // born and dies with zero discontinuity.
                                if (rawStretch > 0.01)
                                  Positioned.fill(
                                    child: Opacity(
                                      opacity: rawStretch.clamp(0.0, 1.0),
                                      child: Transform.translate(
                                        offset: Offset(
                                          glintSweepX * itemWidth,
                                          0,
                                        ),
                                        child: Transform.rotate(
                                          angle: 0.45,
                                          child: Container(
                                            width: 30,
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [
                                                  Colors.transparent,
                                                  Colors.white.withValues(
                                                    alpha: 0.40,
                                                  ),
                                                  Colors.transparent,
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                                // Layer 3: Physical Specular Gradient Border
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: CustomPaint(
                                      painter: _SpecularBorderPainter(
                                        borderRadius: 12,
                                        borderWidth: 1.2,
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            Colors.white.withValues(
                                              alpha: 0.90,
                                            ),
                                            const Color(0xFF60A5FA)
                                                .withValues(alpha: 0.60),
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
                      ),

                      // Interactive Labels / Icons Row
                      Row(
                        children: widget.options.asMap().entries.map((entry) {
                          final option = entry.value;
                          final isSelected =
                              option.value == widget.selectedValue;

                          return Expanded(
                            child: BouncyPressable(
                              scaleDown: 0.94,
                              // Segmented snapping speaks selectionClick, not
                              // the generic tap impact.
                              enableHaptic: false,
                              onTap: () {
                                if (!isSelected) {
                                  AppGlassTheme.hapticSelect();
                                  widget.onValueChanged(option.value);
                                }
                              },
                              child: Center(
                                child: AnimatedScale(
                                  scale: isSelected ? 1.02 : 0.98,
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeOutCubic,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (option.icon != null) ...[
                                        Icon(
                                          option.icon,
                                          size: option.iconSize,
                                          color: isSelected
                                              ? Colors.white
                                              : Colors.white60,
                                        ),
                                        const SizedBox(width: 7),
                                      ],
                                      Flexible(
                                        child: AnimatedDefaultTextStyle(
                                          duration: AppGlassTheme.durSwap,
                                          curve: AppGlassTheme.spring,
                                          style: TextStyle(
                                            color: isSelected
                                                ? Colors.white
                                                : Colors.white70,
                                            fontSize: widget.options.length > 2
                                                ? 12.5
                                                : 14,
                                            fontWeight: isSelected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            letterSpacing: -0.2,
                                            shadows: isSelected
                                                ? [
                                                    Shadow(
                                                      color: const Color(
                                                        0xFF007AFF,
                                                      ).withValues(alpha: 0.60),
                                                      blurRadius: 6,
                                                    ),
                                                  ]
                                                : const <Shadow>[],
                                          ),
                                          child: Text(
                                            option.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class CupertinoPillOption<T> {
  final T value;
  final String label;
  final IconData? icon;
  final double iconSize;

  const CupertinoPillOption({
    required this.value,
    required this.label,
    this.icon,
    this.iconSize = 15.0,
  });
}

/// Cupertino-styled Switch Row with a package-native [GlassSwitch] (recessed
/// crystal well, jelly toggle jump), generous touch target, and full-row tap
/// support with spring physics.
class CupertinoGlassSwitchRow extends StatelessWidget {
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final IconData? icon;
  final Color? activeColor;

  const CupertinoGlassSwitchRow({
    super.key,
    required this.label,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.icon,
    this.activeColor,
  });

  @override
  Widget build(BuildContext context) {
    return BouncyPressable(
      scaleDown: 0.985,
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            children: [
              if (icon != null) ...[
                AnimatedContainer(
                  width: 32,
                  height: 32,
                  duration: AppGlassTheme.controlSpring,
                  curve: AppGlassTheme.spring,
                  decoration: BoxDecoration(
                    color: value
                        ? (activeColor ?? AppGlassTheme.accentBlue)
                              .withValues(alpha: 0.20)
                        : Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: value
                          ? (activeColor ?? AppGlassTheme.accentBlueSoft)
                                .withValues(alpha: 0.5)
                          : Colors.white.withValues(alpha: 0.14),
                      width: 0.8,
                    ),
                  ),
                  child: Center(
                    child: AnimatedScale(
                      scale: value ? 1.06 : 1.0,
                      duration: AppGlassTheme.controlSpring,
                      curve: AppGlassTheme.spring,
                      child: Icon(
                        icon,
                        size: 17,
                        color: value
                            ? (activeColor ?? AppGlassTheme.accentBlueSoft)
                            : Colors.white60,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedDefaultTextStyle(
                      duration: AppGlassTheme.durSwap,
                      curve: AppGlassTheme.spring,
                      style: TextStyle(
                        color: value ? Colors.white : Colors.white70,
                        fontSize: 15,
                        fontWeight: value ? FontWeight.w600 : FontWeight.w400,
                        letterSpacing: -0.2,
                      ),
                      child: Text(label),
                    ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: const TextStyle(
                            color: Colors.white38,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                GlassSwitch(
                  value: value,
                  onChanged: onChanged,
                  activeColor: activeColor ?? AppGlassTheme.accentBlue,
                  settings: AppGlassTheme.crystalControlInline(),
                  quality: AppGlassTheme.platformDefaultQuality,
                  useOwnLayer: false,
                  enableHaptics: true,
                  semanticLabel: label,
                ),
              ],
            ),
          ),
        ),
    );
  }
}

/// Apple-style Liquid Crystal Slider with translucent conduit track,
/// radiant gradient liquid active fill, and organic jelly thumb.
/// Manages isolated local dragging state to guarantee locked 120 FPS interaction.
class CupertinoLiquidSlider extends StatefulWidget {
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;
  final double? defaultValue;
  final String? label;
  final String? displayValue;
  final String Function(double value)? displayValueFormatter;
  final VoidCallback? onReset;
  final Color? activeColor;

  /// Optional detent count. When set, dragging clicks ([hapticSelect]) each
  /// time the thumb crosses a detent and snaps to it on release — the Apple
  /// opacity-control pattern.
  final int? divisions;

  const CupertinoLiquidSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
    this.defaultValue,
    this.label,
    this.displayValue,
    this.displayValueFormatter,
    this.onReset,
    this.activeColor,
    this.divisions,
  });

  @override
  State<CupertinoLiquidSlider> createState() => _CupertinoLiquidSliderState();
}

class _CupertinoLiquidSliderState extends State<CupertinoLiquidSlider> {
  late double _dragValue;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _dragValue = widget.value;
  }

  @override
  void didUpdateWidget(covariant CupertinoLiquidSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging && oldWidget.value != widget.value) {
      _dragValue = widget.value;
    }
  }

  void _handleDrag(double v) {
    setState(() => _dragValue = v);
    widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final effectiveValue = _isDragging ? _dragValue : widget.value;
    final showReset =
        widget.onReset != null &&
        widget.defaultValue != null &&
        (effectiveValue - widget.defaultValue!).abs() > 0.005;

    final String? currentDisplay = widget.displayValueFormatter != null
        ? widget.displayValueFormatter!(effectiveValue)
        : widget.displayValue;

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.label != null || currentDisplay != null)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (widget.label != null)
                    Text(
                      widget.label!,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        letterSpacing: -0.2,
                      ),
                    ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (currentDisplay != null)
                        AnimatedSwitcher(
                          duration: AppGlassTheme.durMicro,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position: Tween<Offset>(
                                    begin: const Offset(0, 0.35),
                                    end: Offset.zero,
                                  ).animate(animation),
                                  child: child,
                                ),
                              ),
                          child: Text(
                            currentDisplay,
                            key: ValueKey<String>(currentDisplay),
                            style: TextStyle(
                              color: AppGlassTheme.accentBlueSoft,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      if (showReset) ...[
                        const SizedBox(width: 8),
                        AnimatedSwitcher(
                          duration: AppGlassTheme.durMicro,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: ScaleTransition(
                                  scale: Tween<double>(
                                    begin: 0.6,
                                    end: 1.0,
                                  ).animate(
                                    CurvedAnimation(
                                      parent: animation,
                                      curve: AppGlassTheme.spring,
                                    ),
                                  ),
                                  child: child,
                                ),
                              ),
                          child: BouncyPressable(
                            key: const ValueKey('slider-reset'),
                            scaleDown: 0.88,
                            onTap: () {
                              AppGlassTheme.hapticImpact();
                              setState(() {
                                _dragValue = widget.defaultValue!;
                              });
                              widget.onReset!();
                            },
                            child: Tooltip(
                              message: 'Restablir valor',
                              decoration: kCrystalTooltipDecoration,
                              textStyle: kCrystalTooltipTextStyle,
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.1),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.22),
                                    width: 0.8,
                                  ),
                                ),
                                child: const Icon(
                                  CupertinoIcons.arrow_counterclockwise,
                                  size: 12,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            const SizedBox(height: 6),
            // Package-native Liquid Glass slider: luminous active glow,
            // crystal thumb with squash-and-stretch press physics, inline
            // crystal optics (no nested backdrop sampling inside the sheet).
            SizedBox(
              height: 36,
              width: double.infinity,
              child: GlassSlider(
                value: effectiveValue.clamp(0.0, 1.0),
                onChanged: _handleDrag,
                onChangeStart: (v) {
                  setState(() {
                    _isDragging = true;
                    _dragValue = v;
                  });
                },
                onChangeEnd: (v) {
                  setState(() {
                    _isDragging = false;
                    _dragValue = v;
                  });
                  // Division-less sliders are silent during the drag; give the
                  // release a selection tick. Detented sliders already tick
                  // inside the package on each detent.
                  if (widget.divisions == null) {
                    AppGlassTheme.hapticSelect();
                  }
                  widget.onChangeEnd?.call(v);
                },
                divisions: widget.divisions,
                activeColor: widget.activeColor ?? AppGlassTheme.accentBlue,
                thumbColor: Colors.white,
                trackHeight: 6,
                thumbRadius: 11.5,
                settings: AppGlassTheme.crystalControlInline(),
                quality: AppGlassTheme.platformDefaultQuality,
                useOwnLayer: false,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Cupertino Glass Icon Button: authentic Apple Liquid Crystal refraction
/// (iOS 26 tactile optics) via AdaptiveGlass with live map backdrop sampling,
/// specular rim highlights, and spring press physics.
class CupertinoGlassIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final double size;
  final double iconSize;
  final Color? iconColor;
  final Color? backgroundColor;
  final bool isActive;

  const CupertinoGlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 50.0,
    this.iconSize = 24.0,
    this.iconColor,
    this.backgroundColor,
    this.isActive = false,
  });

  @override
  Widget build(BuildContext context) {
    // One animated value drives the whole active-state transition (shadow,
    // gradient, rim, sheen, icon glow) so nothing pops.
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: isActive ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 260),
      curve: AppGlassTheme.spring,
      builder: (context, t, child) {
        final shadowColor = Color.lerp(
          Colors.black.withValues(alpha: 0.28),
          AppGlassTheme.accentBlue.withValues(alpha: 0.40),
          t,
        )!;
        final shadowBlur = lerpDouble(8, 14, t)!;
        final rimTop = lerpDouble(0.28, 0.45, t)!;
        final sheenTop = lerpDouble(0.18, 0.35, t)!;

        return BouncyPressable(
          scaleDown: 0.94,
          onTap: onPressed,
          child: Tooltip(
            message: tooltip,
            decoration: kCrystalTooltipDecoration,
            textStyle: kCrystalTooltipTextStyle,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppGlassTheme.radiusControl),
                boxShadow: [
                  BoxShadow(
                    color: shadowColor,
                    blurRadius: shadowBlur,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppGlassTheme.radiusControl),
                child: Stack(
                  children: [
                    // Layer 0: Real refractive crystal glass (iOS 26 tactile optics),
                    // sampling the live map behind it.
                    Positioned.fill(
                      child: AdaptiveGlass(
                        shape: LiquidRoundedSuperellipse(
                          borderRadius: AppGlassTheme.radiusControl,
                        ),
                        settings: AppGlassTheme.crystalInteractive(),
                        quality: AppGlassTheme.platformDefaultQuality,
                        platformViewBackdrop: true,
                        allowElevation: true,
                        child: Opacity(
                          opacity: t,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  AppGlassTheme.accentBlue,
                                  const Color(0xFF0055B3),
                                ],
                              ),
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                    ),
                    // Layer 1: Directional specular bevel
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: SpecularBorderPainter(
                            borderRadius: AppGlassTheme.radiusControl,
                            borderWidth: 1.0,
                            gradient: AppGlassTheme.specularRim(
                              topAlpha: rimTop,
                              bottomAlpha: 0.05,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Layer 2: Specular top sheen simulating physical rim light
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: size * 0.45,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(AppGlassTheme.radiusControl),
                            ),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withValues(alpha: sheenTop),
                                Colors.white.withValues(alpha: 0.02),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: AnimatedScale(
                        scale: 1.0 + 0.05 * t,
                        duration: const Duration(milliseconds: 200),
                        curve: AppGlassTheme.spring,
                        child: Icon(
                          icon,
                          size: iconSize,
                          color: iconColor ?? Colors.white,
                          shadows: isActive
                              ? [
                                  BoxShadow(
                                    color: AppGlassTheme.accentBlue.withValues(
                                      alpha: 0.35,
                                    ),
                                    blurRadius: 8,
                                  ),
                                ]
                              : const <Shadow>[],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Liquid crystal pill badge for tags, status indicators, and quick action chips
/// featuring Apple-style specular border, optional real backdrop blur, optional glow, and spring press physics.
class CupertinoCrystalPill extends StatelessWidget {
  final Widget child;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? glowColor;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final VoidCallback? onTap;
  final bool enableBlur;
  final bool enabled;

  const CupertinoCrystalPill({
    super.key,
    required this.child,
    this.backgroundColor,
    this.borderColor,
    this.glowColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    this.borderRadius = 14.0,
    this.onTap,
    this.enableBlur = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveBg = backgroundColor ?? Colors.white.withValues(alpha: 0.10);
    final effectiveBorder = borderColor ?? Colors.white.withValues(alpha: 0.22);

    // Directional specular rim (AGENTS.md §2.2): never a solid single-color
    // border stroke.
    final rimGradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        effectiveBorder,
        effectiveBorder.withValues(alpha: 0.05),
      ],
    );

    final content = enableBlur
        ? AdaptiveGlass(
            shape: LiquidRoundedSuperellipse(borderRadius: borderRadius),
            settings: AppGlassTheme.luminousSurface(
              blur: 22,
              tint: effectiveBg,
            ),
            quality: GlassQuality.minimal,
            child: Padding(padding: padding, child: child),
          )
        : Container(
            padding: padding,
            decoration: BoxDecoration(
              color: effectiveBg,
              borderRadius: BorderRadius.circular(borderRadius),
            ),
            child: child,
          );

    Widget pill = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: glowColor != null
            ? [
                BoxShadow(
                  color: glowColor!.withValues(alpha: 0.40),
                  blurRadius: 10,
                  spreadRadius: 1,
                  offset: const Offset(0, 1),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Stack(
          children: [
            content,
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: SpecularBorderPainter(
                    borderRadius: borderRadius,
                    borderWidth: 0.8,
                    gradient: rimGradient,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (onTap != null) {
      pill = BouncyPressable(
        scaleDown: 0.92,
        enabled: enabled,
        onTap: onTap,
        child: pill,
      );
    } else if (!enabled) {
      pill = IgnorePointer(child: Opacity(opacity: 0.4, child: pill));
    }

    return pill;
  }
}

/// Foreground dim used by route exit choreography (page covered by a push
/// dims slightly, reading as depth).
class DimOverlay extends StatelessWidget {
  final double dim;
  final Widget child;

  const DimOverlay({super.key, required this.dim, required this.child});

  @override
  Widget build(BuildContext context) {
    if (dim <= 0.0) return child;
    return Container(
      foregroundDecoration: BoxDecoration(
        color: Colors.black.withValues(alpha: dim),
      ),
      child: child,
    );
  }
}

/// Apple Liquid UI fluid page route transition with spring physics,
/// continuous depth scaling, sliding transition, and frosted defogging.
class LiquidPageRoute<T> extends PageRouteBuilder<T> {
  final WidgetBuilder builder;
  final AxisDirection direction;

  LiquidPageRoute({
    required this.builder,
    this.direction = AxisDirection.left,
    super.settings,
    super.fullscreenDialog = false,
  }) : super(
         pageBuilder: (context, animation, secondaryAnimation) {
           FocusManager.instance.primaryFocus?.unfocus();
           SystemChannels.textInput.invokeMethod('TextInput.hide');
           return builder(context);
         },
         transitionDuration: const Duration(milliseconds: 440),
         reverseTransitionDuration: const Duration(milliseconds: 440),
         opaque: true,
         barrierColor: const Color(0x66000000),
         transitionsBuilder: (context, animation, secondaryAnimation, child) {
           final isReducedMotion =
               MediaQuery.maybeOf(context)?.disableAnimations ?? false;
           if (isReducedMotion) {
             return FadeTransition(opacity: animation, child: child);
           }

           final forwardCurve = CurvedAnimation(
             parent: animation,
             curve: const Cubic(0.16, 1.0, 0.3, 1.0),
             reverseCurve: const Cubic(0.16, 1.0, 0.3, 1.0).flipped,
           );

           final Offset beginOffset;
           switch (direction) {
             case AxisDirection.left:
               // Pushes in from right to left
               beginOffset = const Offset(1.0, 0.0);
               break;
             case AxisDirection.right:
               // Slides from left to right
               beginOffset = const Offset(-1.0, 0.0);
               break;
             case AxisDirection.up:
               beginOffset = const Offset(0.0, 1.0);
               break;
             case AxisDirection.down:
               beginOffset = const Offset(0.0, -1.0);
               break;
           }

           final slideAnimation = Tween<Offset>(
             begin: beginOffset,
             end: Offset.zero,
           ).animate(forwardCurve);

           final scaleAnimation = Tween<double>(
             begin: 0.985,
             end: 1.0,
           ).animate(forwardCurve);

           // Outgoing choreography: when THIS page is covered by the next
           // push, it parallax-slides aside with a depth scale and dim —
           // the iOS push hierarchy.
           final exitCurve = CurvedAnimation(
             parent: secondaryAnimation,
             curve: AppGlassTheme.spring,
             reverseCurve: AppGlassTheme.spring.flipped,
           );

           return SlideTransition(
             position: slideAnimation,
             child: ScaleTransition(
               scale: scaleAnimation,
               child: AnimatedBuilder(
                 animation: exitCurve,
                 builder: (context, child) {
                   final exit = exitCurve.value;
                   if (exit == 0.0) return child!;
                   return FractionalTranslation(
                     translation: Offset(-0.25 * exit, 0.0),
                     child: Transform.scale(
                       scale: 1.0 - (0.04 * exit),
                       child: DimOverlay(dim: 0.20 * exit, child: child!),
                     ),
                   );
                 },
                 child: child,
               ),
             ),
           );
         },
       );
}

/// [PageTransitionsBuilder] that applies the LiquidPageRoute incoming
/// slide+scale and outgoing parallax choreography to every MaterialPageRoute
/// via ThemeData.pageTransitionsTheme.
class LiquidPageTransitionsBuilder extends PageTransitionsBuilder {
  const LiquidPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final isReducedMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (isReducedMotion) {
      return FadeTransition(opacity: animation, child: child);
    }

    final forwardCurve = CurvedAnimation(
      parent: animation,
      curve: const Cubic(0.16, 1.0, 0.3, 1.0),
      reverseCurve: const Cubic(0.16, 1.0, 0.3, 1.0).flipped,
    );

    final slideAnimation = Tween<Offset>(
      begin: const Offset(1.0, 0.0),
      end: Offset.zero,
    ).animate(forwardCurve);

    final scaleAnimation = Tween<double>(
      begin: 0.985,
      end: 1.0,
    ).animate(forwardCurve);

    final exitCurve = CurvedAnimation(
      parent: secondaryAnimation,
      curve: AppGlassTheme.spring,
      reverseCurve: AppGlassTheme.spring.flipped,
    );

    return SlideTransition(
      position: slideAnimation,
      child: ScaleTransition(
        scale: scaleAnimation,
        child: AnimatedBuilder(
          animation: exitCurve,
          builder: (context, child) {
            final exit = exitCurve.value;
            if (exit == 0.0) return child!;
            return FractionalTranslation(
              translation: Offset(-0.25 * exit, 0.0),
              child: Transform.scale(
                scale: 1.0 - (0.04 * exit),
                child: DimOverlay(dim: 0.20 * exit, child: child!),
              ),
            );
          },
          child: child,
        ),
      ),
    );
  }
}

/// Apple Liquid Crystal Morph Page Route that expands smoothly from a bottom modal
/// [sourceRect] into a full-screen view with fluid spring deceleration.
/// Supports interactive scroll-driven expansion via [isInteractive] and [controller].
class LiquidMorphPageRoute<T> extends PageRoute<T> {
  final WidgetBuilder builder;
  final Rect? sourceRect;
  final bool isInteractive;
  AnimationController? _controller;

  LiquidMorphPageRoute({
    required this.builder,
    this.sourceRect,
    this.isInteractive = false,
    super.settings,
    super.fullscreenDialog = true,
  });

  @override
  AnimationController? get controller => _controller;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 380);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 300);

  @override
  bool get opaque => false;

  @override
  Color? get barrierColor => const Color(0x66000000);

  @override
  String? get barrierLabel => 'Tancar';

  @override
  bool get barrierDismissible => true;

  @override
  bool get maintainState => true;

  @override
  AnimationController createAnimationController() {
    assert(_controller == null);
    _controller = AnimationController(
      vsync: navigator!,
      duration: transitionDuration,
      reverseDuration: reverseTransitionDuration,
    );
    return _controller!;
  }

  @override
  TickerFuture didPush() {
    if (isInteractive && _controller != null) {
      return TickerFuture.complete();
    }
    return super.didPush();
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return builder(context);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final screenSize = MediaQuery.sizeOf(context);
    final targetRect = Rect.fromLTWH(0, 0, screenSize.width, screenSize.height);
    final startRect =
        sourceRect ??
        Rect.fromLTWH(16, screenSize.height - 300, screenSize.width - 32, 280);

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final val = animation.value.clamp(0.0, 1.0);
        final t = (isInteractive && (_controller?.isAnimating != true))
            ? val
            : const Cubic(0.16, 1.0, 0.3, 1.0).transform(val);
        final currentRect = Rect.lerp(startRect, targetRect, t)!;
        final currentRadius = lerpDouble(24.0, 0.0, t) ?? 0.0;
        // Smooth ramp across the whole spring — a hard clamp at t≈0.29 pops
        // the page content in mid-morph.
        final fade = Curves.easeOut.transform((t * 2.2).clamp(0.0, 1.0));
        // Zoom-from-card: the content itself grows from the source rect.
        final contentScale = lerpDouble(0.6, 1.0, t) ?? 1.0;

        return Stack(
          children: [
            Positioned.fromRect(
              rect: currentRect,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(currentRadius),
                child: SizedBox(
                  width: currentRect.width,
                  height: currentRect.height,
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minWidth: screenSize.width,
                    maxWidth: screenSize.width,
                    minHeight: screenSize.height,
                    maxHeight: screenSize.height,
                    child: Opacity(
                      opacity: fade,
                      child: Transform.scale(
                        scale: contentScale,
                        alignment: Alignment.topCenter,
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
