import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Apple Liquid Glass standard continuous translucent card gradient
const kAppleCardBackgroundGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [
    Color(0x351E2E42),
    Color(0x1F121C29),
  ],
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

/// Interactive tactile pressable wrapper with Apple spring physics scale.
class BouncyPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scaleDown;
  final Duration duration;
  final HitTestBehavior behavior;

  const BouncyPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scaleDown = 0.96,
    this.duration = const Duration(milliseconds: 100),
    this.behavior = HitTestBehavior.translucent,
  });

  @override
  State<BouncyPressable> createState() => _BouncyPressableState();
}

class _BouncyPressableState extends State<BouncyPressable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      reverseDuration: widget.duration,
      lowerBound: 0.0,
      upperBound: 1.0,
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: widget.scaleDown,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _tapped = false;

  void _onTapDown(TapDownDetails details) {
    _tapped = false;
    if (widget.onTap != null || widget.onLongPress != null) _controller.forward();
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
    if (widget.onTap != null) {
      _controller.reverse();
      widget.onTap!();
    }
  }

  void _onTapCancel() {
    if (widget.onTap != null || widget.onLongPress != null) {
      if (_controller.value < 0.25) {
        _controller.reset();
      } else {
        _controller.reverse();
      }
    }
  }

  void _onLongPress() {
    if (widget.onLongPress != null) {
      _controller.reverse();
      widget.onLongPress!();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: widget.behavior,
      onTap: widget.onTap != null ? _onTap : null,
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      onLongPress: widget.onLongPress != null ? _onLongPress : null,
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) =>
            Transform.scale(scale: _scaleAnimation.value, child: child),
        child: widget.child,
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
      canvas.clipRect(Rect.fromLTRB(-1, borderWidth, size.width + 1, size.height + 1));
    }
    if (hideBottomBorder) {
      canvas.clipRect(Rect.fromLTRB(-1, -1, size.width + 1, size.height - borderWidth));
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
    this.clipBehavior = Clip.antiAlias,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveBorderRadius =
        customBorderRadius ?? BorderRadius.circular(borderRadius);
    final effectiveBg = backgroundColor ?? const Color(0x38162232);
    final effectiveGradient = borderGradient ??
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
            // Layer 0: High-performance GPU-isolated glass backdrop
            Positioned.fill(
              child: RepaintBoundary(
                child: (enableBlur && blurSigma > 0)
                    ? ClipRRect(
                        borderRadius: effectiveBorderRadius,
                        clipBehavior: clipBehavior,
                        child: BackdropFilter(
                          filter: ImageFilter.blur(
                            sigmaX: blurSigma.clamp(0.0, 16.0),
                            sigmaY: blurSigma.clamp(0.0, 16.0),
                          ),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: backgroundGradient == null ? effectiveBg : null,
                              gradient: backgroundGradient,
                              borderRadius: effectiveBorderRadius,
                            ),
                          ),
                        ),
                      )
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          color: backgroundGradient == null ? effectiveBg : null,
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
    final content = Container(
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
              child: CustomPaint(
                painter: _SpecularBorderPainter(
                  borderRadius: borderRadius,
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
    return Divider(
      height: 1,
      thickness: 0.6,
      indent: indent,
      endIndent: endIndent,
      color: Colors.white.withValues(alpha: 0.1),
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
      curve: const Cubic(0.16, 1.0, 0.3, 1.0),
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
        color: const Color(0x35141E2B),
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
                  final rawStretch =
                      hasMovement ? math.sin(progress * math.pi) : 0.0;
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

                                // Layer 2: Moving Specular Glint Sweep (refracts across crystal as it slides)
                                if (_slideController.isAnimating)
                                  Positioned.fill(
                                    child: Transform.translate(
                                      offset: Offset(glintSweepX * itemWidth, 0),
                                      child: Transform.rotate(
                                        angle: 0.45,
                                        child: Container(
                                          width: 30,
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: [
                                                Colors.transparent,
                                                Colors.white
                                                    .withValues(alpha: 0.40),
                                                Colors.transparent,
                                              ],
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
                                            Colors.white.withValues(alpha: 0.90),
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
                              onTap: () {
                                if (!isSelected) {
                                  HapticFeedback.lightImpact();
                                }
                                widget.onValueChanged(option.value);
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
                                        child: Text(
                                          option.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: isSelected
                                                ? Colors.white
                                                : Colors.white70,
                                            fontSize: widget.options.length > 2 ? 12.5 : 14,
                                            fontWeight: isSelected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            letterSpacing: -0.2,
                                            shadows: isSelected
                                                ? [
                                                    Shadow(
                                                      color:
                                                          const Color(0xFF007AFF)
                                                              .withValues(
                                                                alpha: 0.60,
                                                              ),
                                                      blurRadius: 6,
                                                    ),
                                                  ]
                                                : null,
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

/// Authentic Apple Liquid Crystal Switch featuring recessed crystal track,
/// organic jelly toggle jump (squash-and-stretch thumb deformation),
/// specular rim lighting, radiant liquid active glow, and light haptics.
class CupertinoLiquidSwitch extends StatefulWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? activeColor;
  final Color? inactiveTrackColor;
  final double width;
  final double height;
  final double thumbSize;
  final bool enableHaptics;

  const CupertinoLiquidSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.activeColor,
    this.inactiveTrackColor,
    this.width = 54.0,
    this.height = 32.0,
    this.thumbSize = 26.0,
    this.enableHaptics = true,
  });

  @override
  State<CupertinoLiquidSwitch> createState() => _CupertinoLiquidSwitchState();
}

class _CupertinoLiquidSwitchState extends State<CupertinoLiquidSwitch>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;
  bool _isDragging = false;
  double _dragPosition = 0.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      value: widget.value ? 1.0 : 0.0,
    );
    _animation = CurvedAnimation(
      parent: _controller,
      curve: const Cubic(0.16, 1.0, 0.3, 1.0),
      reverseCurve: Curves.easeInCubic,
    );
  }

  @override
  void didUpdateWidget(covariant CupertinoLiquidSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      if (widget.value) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (widget.onChanged == null) return;
    if (widget.enableHaptics) {
      HapticFeedback.lightImpact();
    }
    widget.onChanged!(!widget.value);
  }

  void _handleDragStart(DragStartDetails details) {
    if (widget.onChanged == null) return;
    setState(() {
      _isDragging = true;
      _dragPosition = _controller.value;
    });
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (!_isDragging || widget.onChanged == null) return;
    final maxTravel = widget.width - widget.thumbSize - 6;
    final delta = details.primaryDelta! / maxTravel;
    setState(() {
      _dragPosition = (_dragPosition + delta).clamp(0.0, 1.0);
      _controller.value = _dragPosition;
    });
  }

  void _handleDragEnd(DragEndDetails details) {
    if (!_isDragging || widget.onChanged == null) return;
    setState(() => _isDragging = false);
    final target = _controller.value >= 0.5;
    if (target != widget.value) {
      if (widget.enableHaptics) HapticFeedback.lightImpact();
      widget.onChanged!(target);
    } else {
      if (target) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeColor = widget.activeColor ?? const Color(0xFF007AFF);
    final inactiveColor =
        widget.inactiveTrackColor ?? const Color(0x35141E2B);
    final maxTravel = widget.width - widget.thumbSize - 6;

    return GestureDetector(
      onTap: _handleTap,
      onHorizontalDragStart: _handleDragStart,
      onHorizontalDragUpdate: _handleDragUpdate,
      onHorizontalDragEnd: _handleDragEnd,
      behavior: HitTestBehavior.opaque,
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, _) {
          final progress = _animation.value;

          // Organic jelly squash-and-stretch: when jumping, thumb elongates horizontally
          final isMoving = _controller.isAnimating || _isDragging;
          final rawJelly = isMoving ? math.sin(progress * math.pi) : 0.0;
          final jellyStretch = rawJelly * 6.0;

          final double currentLeft;
          if (_isDragging) {
            currentLeft = 3.0 + (_dragPosition * maxTravel);
          } else {
            final isMovingRight = widget.value;
            final baseLeft = 3.0 + (progress * maxTravel);
            currentLeft = isMovingRight
                ? baseLeft - (rawJelly * 2.0)
                : baseLeft - (rawJelly * 4.0);
          }
          final currentThumbWidth = widget.thumbSize + jellyStretch;

          return SizedBox(
            width: widget.width,
            height: widget.height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // 1. Recessed crystal track background
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(widget.height / 2),
                      color: inactiveColor,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),

                // 2. Active radiant liquid crystal fill (Smoothly fades in & expands)
                Positioned.fill(
                  child: Opacity(
                    opacity: progress.clamp(0.0, 1.0),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius:
                            BorderRadius.circular(widget.height / 2),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            activeColor,
                            const Color(0xFF00C7FF),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: activeColor.withValues(alpha: 0.55),
                            blurRadius: 14,
                            spreadRadius: 1,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // 3. Specular rim highlight border on track
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _SpecularBorderPainter(
                        borderRadius: widget.height / 2,
                        borderWidth: 0.9,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Colors.white.withValues(alpha: 0.45),
                            Colors.white.withValues(alpha: 0.08),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // 4. Liquid crystal thumb with specular highlight & ambient shadow
                Positioned(
                  left: currentLeft.clamp(3.0, widget.width - widget.thumbSize - 3.0),
                  top: (widget.height - widget.thumbSize) / 2,
                  width: currentThumbWidth,
                  height: widget.thumbSize,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius:
                          BorderRadius.circular(widget.thumbSize / 2),
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.35),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                        if (progress > 0.1)
                          BoxShadow(
                            color: activeColor.withValues(
                              alpha: 0.35 * progress,
                            ),
                            blurRadius: 8,
                            spreadRadius: 1,
                          ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        // Specular top highlight sheen on thumb
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: widget.thumbSize * 0.48,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(widget.thumbSize / 2),
                              ),
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.white,
                                  Colors.white.withValues(alpha: 0.1),
                                ],
                              ),
                            ),
                          ),
                        ),
                        // Directional specular border on thumb
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _SpecularBorderPainter(
                                borderRadius: widget.thumbSize / 2,
                                borderWidth: 0.8,
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Colors.white,
                                    Colors.white.withValues(alpha: 0.4),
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
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Cupertino-styled Switch Row with authentic CupertinoLiquidSwitch, generous touch target,
/// and full-row tap support with spring physics.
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
      scaleDown: 0.98,
      onTap: () {
        HapticFeedback.lightImpact();
        onChanged(!value);
      },
      child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Row(
              children: [
                if (icon != null) ...[
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: value
                          ? (activeColor ?? const Color(0xFF007AFF))
                              .withValues(alpha: 0.20)
                          : Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: value
                            ? (activeColor ?? const Color(0xFF60A5FA))
                                .withValues(alpha: 0.5)
                            : Colors.white.withValues(alpha: 0.14),
                        width: 0.8,
                      ),
                    ),
                    child: Center(
                      child: Icon(
                        icon,
                        size: 17,
                        color: value
                            ? (activeColor ?? const Color(0xFF60A5FA))
                            : Colors.white60,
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
                      Text(
                        label,
                        style: TextStyle(
                          color: value ? Colors.white : Colors.white70,
                          fontSize: 15,
                          fontWeight: value ? FontWeight.w600 : FontWeight.w400,
                          letterSpacing: -0.2,
                        ),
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
                CupertinoLiquidSwitch(
                  value: value,
                  onChanged: onChanged,
                  activeColor: activeColor ?? const Color(0xFF007AFF),
                  width: 54,
                  height: 32,
                  thumbSize: 26,
                  enableHaptics: true,
                ),
              ],
            ),
          ),
        ),
      );
    }
}

/// Custom slider track shape rendering a liquid crystal conduit with radiant active glow
class LiquidCrystalSliderTrackShape extends RoundedRectSliderTrackShape {
  final Color activeColorStart;
  final Color activeColorEnd;
  final Color inactiveColor;

  const LiquidCrystalSliderTrackShape({
    this.activeColorStart = const Color(0xFF007AFF),
    this.activeColorEnd = const Color(0xFF00C7FF),
    this.inactiveColor = const Color(0x28FFFFFF),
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
    if (sliderTheme.trackHeight == null || sliderTheme.trackHeight! <= 0) return;

    final Rect trackRect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );

    final canvas = context.canvas;
    final trackRadius = Radius.circular(trackRect.height / 2);
    final rrect = RRect.fromRectAndRadius(trackRect, trackRadius);

    canvas.save();
    canvas.clipRRect(rrect);

    // 1. Inactive conduit background
    final inactivePaint = Paint()..color = inactiveColor;
    canvas.drawRect(trackRect, inactivePaint);

    // 2. Active liquid reservoir (up to thumbX)
    final thumbX = thumbCenter.dx.clamp(trackRect.left, trackRect.right);
    if (thumbX > trackRect.left) {
      final activeRect = Rect.fromLTRB(trackRect.left, trackRect.top, thumbX, trackRect.bottom);
      final activePaint = Paint()
        ..shader = LinearGradient(
          colors: [activeColorStart, activeColorEnd],
        ).createShader(activeRect);
      canvas.drawRect(activeRect, activePaint);

      // Specular highlight line along top edge of active liquid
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

    canvas.restore();

    // 3. Specular rim outline around the conduit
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
    canvas.drawRRect(rrect, borderPaint);
  }
}

/// Custom slider thumb shape with liquid crystal depth, specular highlight, and soft shadow
class LiquidCrystalThumbShape extends SliderComponentShape {
  final double enabledThumbRadius;
  final Color thumbColor;

  const LiquidCrystalThumbShape({
    this.enabledThumbRadius = 11.5,
    this.thumbColor = Colors.white,
  });

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) {
    return Size.fromRadius(enabledThumbRadius);
  }

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    final radius = enabledThumbRadius;

    // Ambient drop shadow
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawCircle(center.translate(0, 2), radius, shadowPaint);

    // Glowing rim
    final glowPaint = Paint()
      ..color = const Color(0xFF007AFF).withValues(alpha: 0.25)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawCircle(center, radius + 1.5, glowPaint);

    // Core liquid crystal thumb
    final thumbPaint = Paint()..color = thumbColor;
    canvas.drawCircle(center, radius, thumbPaint);

    // Specular top highlight ring
    final highlightPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white,
          Colors.white.withValues(alpha: 0.4),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, highlightPaint);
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
                        Text(
                          currentDisplay,
                          style: const TextStyle(
                            color: Color(0xFF60A5FA),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      if (showReset) ...[
                        const SizedBox(width: 8),
                        BouncyPressable(
                          scaleDown: 0.88,
                          onTap: () {
                            setState(() {
                              _dragValue = widget.defaultValue!;
                            });
                            widget.onReset!();
                          },
                          child: Tooltip(
                            message: 'Restablir valor',
                            child: Container(
                              padding: const EdgeInsets.all(4),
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
                      ],
                    ],
                  ),
                ],
              ),
            const SizedBox(height: 6),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 6,
                trackShape: LiquidCrystalSliderTrackShape(
                  activeColorStart: widget.activeColor ?? const Color(0xFF007AFF),
                  activeColorEnd: widget.activeColor != null
                      ? widget.activeColor!.withValues(alpha: 0.8)
                      : const Color(0xFF00C7FF),
                  inactiveColor: Colors.white.withValues(alpha: 0.14),
                ),
                thumbShape: const LiquidCrystalThumbShape(),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
                activeTrackColor: widget.activeColor ?? const Color(0xFF007AFF),
                inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
                thumbColor: Colors.white,
              ),
              child: Slider(
                value: effectiveValue.clamp(0.0, 1.0),
                allowedInteraction: SliderInteraction.slideThumb,
                onChangeStart: (v) {
                  setState(() {
                    _isDragging = true;
                    _dragValue = v;
                  });
                },
                onChanged: (v) {
                  setState(() {
                    _dragValue = v;
                  });
                  widget.onChanged(v);
                },
                onChangeEnd: (v) {
                  setState(() {
                    _isDragging = false;
                    _dragValue = v;
                  });
                  widget.onChangeEnd?.call(v);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// Cupertino Glass Icon Button with authentic Apple Liquid Glass refraction,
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
    final effectiveBorder = isActive
        ? const Color(0xFF93C5FD)
        : Colors.white.withValues(alpha: 0.22);

    return BouncyPressable(
      scaleDown: 0.94,
      onTap: onPressed,
      child: Tooltip(
        message: tooltip,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isActive
                  ? [
                      const Color(0xFF007AFF),
                      const Color(0xFF0055B3),
                    ]
                  : [
                      const Color(0x60223042),
                      const Color(0x4016202C),
                    ],
            ),
            border: Border.all(color: effectiveBorder, width: 1.0),
            boxShadow: [
              BoxShadow(
                color: isActive
                    ? const Color(0xFF007AFF).withValues(alpha: 0.40)
                    : Colors.black.withValues(alpha: 0.28),
                blurRadius: isActive ? 14 : 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Stack(
            children: [
              // Specular top highlight sheen simulating Apple physical rim light
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: size * 0.45,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(16),
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withValues(alpha: isActive ? 0.35 : 0.18),
                        Colors.white.withValues(alpha: 0.02),
                      ],
                    ),
                  ),
                ),
              ),
              Center(
                child: Icon(
                  icon,
                  size: iconSize,
                  color: iconColor ??
                      (isActive ? Colors.white : Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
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
  });

  @override
  Widget build(BuildContext context) {
    final effectiveBg = backgroundColor ?? Colors.white.withValues(alpha: 0.10);
    final effectiveBorder = borderColor ?? Colors.white.withValues(alpha: 0.22);

    final boxDecoration = BoxDecoration(
      color: effectiveBg,
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: effectiveBorder, width: 0.8),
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
    );

    Widget pill = enableBlur
        ? ClipRRect(
            borderRadius: BorderRadius.circular(borderRadius),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Container(
                padding: padding,
                decoration: boxDecoration,
                child: child,
              ),
            ),
          )
        : Container(
            padding: padding,
            decoration: boxDecoration,
            child: child,
          );

    if (onTap != null) {
      pill = BouncyPressable(scaleDown: 0.92, onTap: onTap, child: pill);
    }

    return pill;
  }
}

/// Apple Liquid UI fluid page route transition with spring physics,
/// continuous depth scaling, subtle vertical glide, and frosted defogging.
class LiquidPageRoute<T> extends PageRouteBuilder<T> {
  final WidgetBuilder builder;

  LiquidPageRoute({
    required this.builder,
    super.settings,
    super.fullscreenDialog = false,
  }) : super(
         pageBuilder: (context, animation, secondaryAnimation) {
           FocusManager.instance.primaryFocus?.unfocus();
           SystemChannels.textInput.invokeMethod('TextInput.hide');
           return builder(context);
         },
         transitionDuration: const Duration(milliseconds: 260),
         reverseTransitionDuration: const Duration(milliseconds: 220),
         opaque: true,
         barrierColor: const Color(0x66000000),
         transitionsBuilder: (context, animation, secondaryAnimation, child) {
           final forwardCurve = CurvedAnimation(
             parent: animation,
             curve: const Cubic(0.16, 1.0, 0.3, 1.0),
             reverseCurve: Curves.easeInCubic,
           );

           final slideAnimation = Tween<Offset>(
             begin: const Offset(0.0, 0.04),
             end: Offset.zero,
           ).animate(forwardCurve);

           final fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
             CurvedAnimation(
               parent: animation,
               curve: const Interval(0.0, 0.75, curve: Curves.easeOut),
               reverseCurve: const Interval(0.25, 1.0, curve: Curves.easeIn),
             ),
           );

           return SlideTransition(
             position: slideAnimation,
             child: FadeTransition(
               opacity: fadeAnimation,
               child: child,
             ),
           );
         },
       );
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
    final startRect = sourceRect ??
        Rect.fromLTWH(
          16,
          screenSize.height - 300,
          screenSize.width - 32,
          280,
        );

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final val = animation.value.clamp(0.0, 1.0);
        final t = (isInteractive && (_controller?.isAnimating != true))
            ? val
            : const Cubic(0.16, 1.0, 0.3, 1.0).transform(val);
        final currentRect = Rect.lerp(startRect, targetRect, t)!;
        final currentRadius = lerpDouble(24.0, 0.0, t) ?? 0.0;
        final fade = (t * 3.5).clamp(0.25, 1.0);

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
                      child: child,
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

/// Displays an authentic Apple Liquid Glass SnackBar with specular rim and translucent backdrop.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showGlassSnackBar(
  BuildContext context,
  String message, {
  IconData? icon,
  Color? iconColor,
  EdgeInsetsGeometry? margin,
  Duration duration = const Duration(seconds: 3),
  SnackBarAction? action,
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();

  final isLandscape =
      MediaQuery.maybeOf(context)?.orientation == Orientation.landscape;
  final isWide = (MediaQuery.maybeOf(context)?.size.width ?? 0) >= 720;
  final useLateralLayout = isLandscape || isWide;

  final effectiveMargin = margin ??
      EdgeInsets.only(
        bottom: useLateralLayout ? 94.0 : 185.0,
        left: useLateralLayout ? 80.0 : 20.0,
        right: 20.0,
      );

  return messenger.showSnackBar(
    SnackBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      behavior: SnackBarBehavior.floating,
      margin: effectiveMargin,
      duration: duration,
      action: action,
      content: Center(
        child: CupertinoGlassContainer(
          borderRadius: 20,
          blurSigma: 20,
          backgroundGradient: kAppleCardBackgroundGradient,
          borderGradient: kAppleCardBorderGradient,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 18,
                  color: iconColor ?? const Color(0xFF60A5FA),
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

extension GlassSnackBarExtension on BuildContext {
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showCrystalSnackBar(
    String message, {
    IconData? icon,
    Color? iconColor,
    EdgeInsetsGeometry? margin,
    Duration duration = const Duration(seconds: 3),
    SnackBarAction? action,
  }) {
    return showGlassSnackBar(
      this,
      message,
      icon: icon,
      iconColor: iconColor,
      margin: margin,
      duration: duration,
      action: action,
    );
  }
}
