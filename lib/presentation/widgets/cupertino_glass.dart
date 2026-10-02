import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Interactive tactile pressable wrapper with Apple spring physics scale.
class BouncyPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scaleDown;
  final Duration duration;
  final HitTestBehavior behavior;

  const BouncyPressable({
    super.key,
    required this.child,
    this.onTap,
    this.scaleDown = 0.94,
    this.duration = const Duration(milliseconds: 140),
    this.behavior = HitTestBehavior.opaque,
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

  void _onTapDown(TapDownDetails details) {
    if (widget.onTap != null) _controller.forward();
  }

  void _onTapUp(TapUpDetails details) {
    if (widget.onTap != null) {
      _controller.reverse();
      widget.onTap!();
    }
  }

  void _onTapCancel() {
    if (widget.onTap != null) {
      if (_controller.value < 0.25) {
        _controller.reset();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: widget.behavior,
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) =>
            Transform.scale(scale: _scaleAnimation.value, child: child),
        child: widget.child,
      ),
    );
  }
}

/// Standard Cupertino Glass Container featuring authentic Apple Liquid Glass rendering,
/// specular highlight gradient border, realistic refraction, and smooth continuous squircle corners.
class CupertinoGlassContainer extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? width;
  final double? height;
  final BoxConstraints? constraints;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderWidth;
  final double blurSigma;
  final List<BoxShadow>? boxShadow;
  final Gradient? borderGradient;
  final GlassQuality quality;

  final Clip clipBehavior;

  const CupertinoGlassContainer({
    super.key,
    required this.child,
    this.borderRadius = 22.0,
    this.padding,
    this.margin,
    this.width,
    this.height,
    this.constraints,
    this.backgroundColor,
    this.borderColor,
    this.borderWidth = 1.0,
    this.blurSigma = 22.0,
    this.boxShadow,
    this.borderGradient,
    this.quality = GlassQuality.standard,
    this.clipBehavior = Clip.antiAlias,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveBg = backgroundColor ?? const Color(0x8C161E28);
    final effectiveBorder = borderColor ?? Colors.white.withValues(alpha: 0.18);
    final effectiveShadow =
        boxShadow ??
        [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ];

    final glassShape = LiquidRoundedSuperellipse(borderRadius: borderRadius);
    final glassSettings = LiquidGlassSettings(
      blur: blurSigma,
      thickness: 24,
      glassColor: effectiveBg,
      chromaticAberration: 0.015,
      refractiveIndex: 1.24,
      specularSharpness: GlassSpecularSharpness.sharp,
      lightIntensity: 0.62,
      glowIntensity: 0.12,
    );

    Widget content = Container(
      width: width,
      height: height,
      constraints: constraints,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: effectiveShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        clipBehavior: clipBehavior,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            // Layer 0: Isolated glass backdrop on its own GPU compositor layer
            // When blurSigma > 0, renders AdaptiveGlass. When blurSigma <= 0, renders a high-performance solid/tinted container with zero GPU blur passes.
            Positioned.fill(
              child: RepaintBoundary(
                child: blurSigma > 0
                    ? AdaptiveGlass(
                        shape: glassShape,
                        settings: glassSettings,
                        quality: quality,
                        useOwnLayer: true,
                        clipBehavior: clipBehavior,
                        child: const SizedBox.expand(),
                      )
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          color: effectiveBg,
                          borderRadius: BorderRadius.circular(borderRadius),
                        ),
                      ),
              ),
            ),

            // Layer 1: Specular highlight border overlay
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(borderRadius),
                    border: borderGradient != null
                        ? null
                        : Border.all(
                            color: effectiveBorder,
                            width: borderWidth,
                          ),
                    gradient: borderGradient,
                  ),
                ),
              ),
            ),

            // Layer 2: Isolated child content on its own GPU compositor layer
            // Scrolling or interacting inside child never invalidates the glass backdrop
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

/// Inset Grouped card container (iOS Settings / Apple Maps style)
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
    this.borderRadius = 16.0,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final content = Container(
      decoration: BoxDecoration(
        color: backgroundColor ?? Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 0.8,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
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

/// Apple-style sliding segmented control pill with physics animation
class CupertinoSlidingPillControl<T> extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 0.8,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final count = options.length;
          final itemWidth = (constraints.maxWidth - (count - 1) * 4) / count;
          final selectedIndex = options.indexWhere(
            (o) => o.value == selectedValue,
          );

          return Stack(
            children: [
              // Animated sliding glass pill background
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                left:
                    (selectedIndex >= 0 ? selectedIndex : 0) * (itemWidth + 4),
                top: 0,
                bottom: 0,
                width: itemWidth,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF007AFF),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF007AFF).withValues(alpha: 0.45),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),

              // Labels / Icons
              Row(
                children: options.map((option) {
                  final isSelected = option.value == selectedValue;
                  return Expanded(
                    child: BouncyPressable(
                      scaleDown: 0.96,
                      onTap: () => onValueChanged(option.value),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (option.icon != null) ...[
                              Icon(
                                option.icon,
                                size: 18,
                                color: isSelected
                                    ? Colors.white
                                    : Colors.white60,
                              ),
                              const SizedBox(width: 8),
                            ],
                            Text(
                              option.label,
                              style: TextStyle(
                                color: isSelected
                                    ? Colors.white
                                    : Colors.white70,
                                fontSize: 14.5,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          );
        },
      ),
    );
  }
}

class CupertinoPillOption<T> {
  final T value;
  final String label;
  final IconData? icon;

  const CupertinoPillOption({
    required this.value,
    required this.label,
    this.icon,
  });
}

/// Cupertino-styled Switch Row with generous touch target (min 50px)
/// and full-row tap support.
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
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 20,
                    color: value
                        ? (activeColor ?? const Color(0xFF007AFF))
                        : Colors.white54,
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
                CupertinoSwitch(
                  value: value,
                  activeTrackColor: activeColor ?? const Color(0xFF007AFF),
                  onChanged: onChanged,
                ),
              ],
            ),
          ),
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
    final effectiveBg =
        backgroundColor ??
        (isActive
            ? const Color(0xFF007AFF).withValues(alpha: 0.42)
            : const Color(0x9418222E));

    final effectiveBorder = isActive
        ? const Color(0xFF60A5FA).withValues(alpha: 0.8)
        : Colors.white.withValues(alpha: 0.22);

    final glassShape = LiquidRoundedSuperellipse(borderRadius: 16);
    final glassSettings = LiquidGlassSettings(
      blur: 16,
      thickness: 20,
      glassColor: effectiveBg,
      chromaticAberration: 0.02,
      refractiveIndex: 1.25,
      specularSharpness: GlassSpecularSharpness.sharp,
      lightIntensity: isActive ? 0.85 : 0.55,
      glowIntensity: isActive ? 0.3 : 0.08,
    );

    return BouncyPressable(
      scaleDown: 0.92,
      onTap: onPressed,
      child: Tooltip(
        message: tooltip,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: isActive
                    ? const Color(0xFF007AFF).withValues(alpha: 0.38)
                    : Colors.black.withValues(alpha: 0.28),
                blurRadius: isActive ? 16 : 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: AdaptiveGlass(
            shape: glassShape,
            settings: glassSettings,
            quality: GlassQuality.premium,
            useOwnLayer: true,
            isInteractive: true,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: effectiveBorder, width: 1.0),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: isActive ? 0.32 : 0.16),
                    Colors.white.withValues(alpha: 0.02),
                  ],
                ),
              ),
              child: Center(
                child: Icon(
                  icon,
                  size: iconSize,
                  color:
                      iconColor ??
                      (isActive ? const Color(0xFF60A5FA) : Colors.white),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Liquid crystal pill badge for tags, status indicators, and quick action chips
/// featuring Apple-style specular border, real backdrop blur, optional glow, and spring press physics.
class CupertinoCrystalPill extends StatelessWidget {
  final Widget child;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? glowColor;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final VoidCallback? onTap;

  const CupertinoCrystalPill({
    super.key,
    required this.child,
    this.backgroundColor,
    this.borderColor,
    this.glowColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    this.borderRadius = 14.0,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveBg = backgroundColor ?? Colors.white.withValues(alpha: 0.10);
    final effectiveBorder = borderColor ?? Colors.white.withValues(alpha: 0.22);

    Widget pill = ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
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
          ),
          child: child,
        ),
      ),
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
         pageBuilder: (context, animation, secondaryAnimation) =>
             builder(context),
         transitionDuration: const Duration(milliseconds: 380),
         reverseTransitionDuration: const Duration(milliseconds: 300),
         opaque: false,
         barrierColor: const Color(0x66000000),
         barrierDismissible: true,
         transitionsBuilder: (context, animation, secondaryAnimation, child) {
           // Apple fluid cubic deceleration curve
           final forwardCurve = CurvedAnimation(
             parent: animation,
             curve: const Cubic(0.16, 1.0, 0.3, 1.0),
             reverseCurve: Curves.easeInCubic,
           );

           // Scale expansion from 0.92 to 1.00
           final scaleAnimation = Tween<double>(
             begin: 0.92,
             end: 1.0,
           ).animate(forwardCurve);

           // Subtle vertical glide from 3% below
           final slideAnimation = Tween<Offset>(
             begin: const Offset(0.0, 0.03),
             end: Offset.zero,
           ).animate(forwardCurve);

           // Defogging opacity curve
           final fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
             CurvedAnimation(
               parent: animation,
               curve: const Interval(0.0, 0.65, curve: Curves.easeOut),
               reverseCurve: const Interval(0.35, 1.0, curve: Curves.easeIn),
             ),
           );

           // Outgoing screen secondary depth pushback (scale 1.0 -> 0.96)
           final secondaryScale = Tween<double>(begin: 1.0, end: 0.96).animate(
             CurvedAnimation(
               parent: secondaryAnimation,
               curve: const Cubic(0.16, 1.0, 0.3, 1.0),
             ),
           );

           return SlideTransition(
             position: slideAnimation,
             child: ScaleTransition(
               scale: scaleAnimation,
               child: FadeTransition(
                 opacity: fadeAnimation,
                 child: ScaleTransition(scale: secondaryScale, child: child),
               ),
             ),
           );
         },
       );
}
