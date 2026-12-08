import 'dart:math' as math;
import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../core/theme/app_glass_theme.dart';
import 'cupertino_glass.dart';

/// Apple Liquid Crystal Speed-Dial / Floating Action Menu.
/// Features hardware-accelerated icon rotation and crossfade morph,
/// isolated liquid glass floating capsule, and staggered spring action pills with overshoot damping.
class CupertinoLiquidSpeedDial extends StatefulWidget {
  final VoidCallback onOpenFavorites;
  final VoidCallback onOpenSocialMedia;
  final VoidCallback? onOpenGeneralForecast;
  final VoidCallback? onOpenMunicipalForecast;
  final VoidCallback? onOpenExperimental;

  const CupertinoLiquidSpeedDial({
    super.key,
    required this.onOpenFavorites,
    required this.onOpenSocialMedia,
    this.onOpenGeneralForecast,
    this.onOpenMunicipalForecast,
    this.onOpenExperimental,
  });

  @override
  State<CupertinoLiquidSpeedDial> createState() =>
      _CupertinoLiquidSpeedDialState();
}

class _CupertinoLiquidSpeedDialState extends State<CupertinoLiquidSpeedDial>
    with SingleTickerProviderStateMixin {
  final OverlayPortalController _portalController = OverlayPortalController();
  final LayerLink _layerLink = LayerLink();

  late final AnimationController _animController;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _fadeAnimation;
  late final List<Animation<double>> _itemSlideAnimations;
  late final Animation<double> _rotationAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      reverseDuration: const Duration(milliseconds: 220),
    );

    // Apple fluid spring deceleration curve
    final curved = CurvedAnimation(
      parent: _animController,
      curve: const Cubic(0.16, 1.0, 0.3, 1.0),
      reverseCurve: Curves.easeInCubic,
    );

    _scaleAnimation = Tween<double>(begin: 0.84, end: 1.0).animate(curved);
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.0, 0.70, curve: Curves.easeOut),
        reverseCurve: const Interval(0.3, 1.0, curve: Curves.easeIn),
      ),
    );

    // Uniform staggered spring slide-in for ALL four action tiles: every tile
    // uses the same 16 px travel, offset by Interval(i * 0.07) — the old
    // bespoke 2-of-4 stagger read as a bug. Reduced motion: tiles rest at
    // offset 0 (instant states).
    final reduceMotion = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    _itemSlideAnimations = List<Animation<double>>.generate(5, (i) {
      if (reduceMotion) {
        return const AlwaysStoppedAnimation<double>(0.0);
      }
      return Tween<double>(begin: -16.0, end: 0.0).animate(
        CurvedAnimation(
          parent: _animController,
          curve: Interval(
            i * 0.07,
            1.0,
            curve: const Cubic(0.16, 1.0, 0.3, 1.0),
          ),
        ),
      );
    });

    // Full-open settle: one medium impact when the menu lands open — distinct
    // from the FAB's built-in light press tap, and never in the same frame.
    _animController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        AppGlassTheme.hapticImpact();
      }
    });

    // 90-degree smooth rotation during toggle
    _rotationAnimation = Tween<double>(
      begin: 0.0,
      end: math.pi / 2,
    ).animate(curved);
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _toggleMenu() {
    // Haptic note: the FAB BouncyPressable fires hapticTap itself; this
    // handler adds nothing on press (the full-open settle impact comes from
    // the status listener).
    if (_portalController.isShowing) {
      if (_animController.status == AnimationStatus.reverse) {
        // Mid-close re-tap: resume the open from the current value instead of
        // restarting the animation from zero.
        _animController.forward();
        return;
      }
      _closeMenu();
    } else {
      _openMenu();
    }
  }

  void _openMenu() {
    _portalController.show();
    // No `from:` — a mid-close re-tap must continue forward, not restart.
    _animController.forward();
  }

  void _closeMenu() {
    _animController.reverse().then((_) {
      if (mounted &&
          !_animController.isAnimating &&
          _animController.value == 0) {
        _portalController.hide();
      }
    });
  }

  void _handleFavorites() {
    _closeMenu();
    widget.onOpenFavorites();
  }

  void _handleSocialMedia() {
    _closeMenu();
    widget.onOpenSocialMedia();
  }

  void _handleGeneralForecast() {
    FocusScope.of(context).unfocus();
    _closeMenu();
    widget.onOpenGeneralForecast?.call();
  }

  void _handleMunicipalForecast() {
    FocusScope.of(context).unfocus();
    _closeMenu();
    widget.onOpenMunicipalForecast?.call();
  }

  void _handleExperimental() {
    FocusScope.of(context).unfocus();
    _closeMenu();
    widget.onOpenExperimental?.call();
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: OverlayPortal(
        controller: _portalController,
        overlayChildBuilder: (context) {
          return Stack(
            children: [
              // Transparent pass-through tap detector to dismiss menu on outside tap
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () {
                    AppGlassTheme.hapticSelect();
                    _closeMenu();
                  },
                  onPanDown: (_) {
                    // Separate gesture path (drag started outside) — one
                    // selection click per dismiss gesture, never two.
                    AppGlassTheme.hapticSelect();
                    _closeMenu();
                  },
                  child: const SizedBox.expand(),
                ),
              ),

              // Floating Liquid Glass Action Menu anchored directly beneath the button
              CompositedTransformFollower(
                link: _layerLink,
                showWhenUnlinked: false,
                targetAnchor: Alignment.bottomRight,
                followerAnchor: Alignment.topRight,
                offset: const Offset(0, 8),
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _animController,
                    builder: (context, child) {
                      return FadeTransition(
                        opacity: _fadeAnimation,
                        child: Transform.scale(
                          scale: _scaleAnimation.value,
                          alignment: Alignment.topRight,
                          child: child,
                        ),
                      );
                    },
                    child: Container(
                      width: 234,
                      // Ambient elevation lives on the host box; the surface
                      // itself is real refractive crystal (V2): iOS 26
                      // tactile optics over the live map, continuous
                      // superellipse, directional specular rim.
                      decoration: const BoxDecoration(
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x66000000), // black 0.40
                            blurRadius: 28,
                            offset: Offset(0, 10),
                          ),
                          BoxShadow(
                            color: Color(0x2E007AFF), // 0.18 blue glow
                            blurRadius: 18,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: AdaptiveGlass(
                        shape: const LiquidRoundedSuperellipse(
                          borderRadius: 20,
                        ),
                        settings: AppGlassTheme.crystalInteractive(),
                        quality: AppGlassTheme.platformDefaultQuality,
                        useOwnLayer: true,
                        platformViewBackdrop: true,
                        allowElevation: false,
                        child: Stack(
                          children: [
                            // Legibility scrim: the glass must stay crystal,
                            // but bright map/satellite tiles cannot compete
                            // with the menu copy (AGENTS.md §2.1 tint band —
                            // deep navy, not a murky opaque box).
                            const Positioned.fill(
                              child: IgnorePointer(
                                child: ColoredBox(color: Color(0x5C15202E)),
                              ),
                            ),
                            // Directional specular rim (top-left 0.32 →
                            // bottom-right 0.05), replacing the old solid
                            // border slab.
                            const Positioned.fill(
                              child: IgnorePointer(
                                child: CustomPaint(
                                  painter: SpecularBorderPainter(
                                    borderRadius: 20,
                                    borderWidth: 1.0,
                                    gradient: kAppleCardBorderGradient,
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Item 0: General Forecast
                                  _MenuStagger(
                                    animation: _itemSlideAnimations[0],
                                    child: _LiquidMenuActionTile(
                                      icon: CupertinoIcons.map_fill,
                                      iconColor: const Color(0xFF38BDF8),
                                      iconGradient: const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          Color(0xFF38BDF8),
                                          Color(0xFF0284C7),
                                        ],
                                      ),
                                      title: 'Predicció General',
                                      subtitle: 'Catalunya a 3 dies',
                                      onTap: _handleGeneralForecast,
                                    ),
                                  ),

                                  const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    child: Divider(
                                      height: 9,
                                      thickness: 0.6,
                                      color: Colors.white12,
                                    ),
                                  ),

                                  // Item 1: Municipal Forecast
                                  _MenuStagger(
                                    animation: _itemSlideAnimations[1],
                                    child: _LiquidMenuActionTile(
                                      icon: CupertinoIcons.cloud_sun_fill,
                                      iconColor: const Color(0xFF34D399),
                                      iconGradient: const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          Color(0xFF34D399),
                                          Color(0xFF059669),
                                        ],
                                      ),
                                      title: 'Predicció Municipal',
                                      subtitle: '24h i 7 dies per poble',
                                      onTap: _handleMunicipalForecast,
                                    ),
                                  ),

                                  const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    child: Divider(
                                      height: 9,
                                      thickness: 0.6,
                                      color: Colors.white12,
                                    ),
                                  ),

                                  // Item 2: Favorites
                                  _MenuStagger(
                                    animation: _itemSlideAnimations[2],
                                    child: _LiquidMenuActionTile(
                                      icon: CupertinoIcons.star_fill,
                                      iconColor: const Color(0xFFF5A623),
                                      iconGradient: const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          Color(0xFFFFB74D),
                                          Color(0xFFF57C00),
                                        ],
                                      ),
                                      title: 'Punts Preferits',
                                      subtitle: 'Municipis desats',
                                      onTap: _handleFavorites,
                                    ),
                                  ),

                                  const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    child: Divider(
                                      height: 9,
                                      thickness: 0.6,
                                      color: Colors.white12,
                                    ),
                                  ),

                                  // Item 3: Community & Social Networks
                                  _MenuStagger(
                                    animation: _itemSlideAnimations[3],
                                    child: _LiquidMenuActionTile(
                                      icon: CupertinoIcons.paperplane_fill,
                                      iconColor: const Color(0xFF2AABEE),
                                      iconGradient: const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          Color(0xFF2AABEE),
                                          Color(0xFF007AFF),
                                        ],
                                      ),
                                      badgeText: 'NOU',
                                      title: 'Comunitat & Xarxes',
                                      subtitle: 'Bot Telegram i fotos',
                                      onTap: _handleSocialMedia,
                                    ),
                                  ),

                                  const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    child: Divider(
                                      height: 9,
                                      thickness: 0.6,
                                      color: Colors.white12,
                                    ),
                                  ),

                                  // Item 4: Experimental features
                                  _MenuStagger(
                                    animation: _itemSlideAnimations[4],
                                    child: _LiquidMenuActionTile(
                                      icon: CupertinoIcons.hammer_fill,
                                      iconColor: const Color(0xFFBF5AF2),
                                      iconGradient: const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          Color(0xFFBF5AF2),
                                          Color(0xFF8944AB),
                                        ],
                                      ),
                                      badgeText: 'LAB',
                                      title: 'Experimental',
                                      subtitle: 'Funcions en proves',
                                      onTap: _handleExperimental,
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
              ),
            ],
          );
        },
        child: RepaintBoundary(
          child: BouncyPressable(
            scaleDown: 0.92,
            onTap: _toggleMenu,
            child: Tooltip(
              message: 'Més opcions',
              child: AnimatedBuilder(
                animation: _animController,
                builder: (context, child) {
                  final progress = _animController.value;

                  return Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Color.lerp(
                        const Color(0x9418222E),
                        const Color(0xFF007AFF).withValues(alpha: 0.42),
                        progress,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Color.lerp(
                          Colors.white.withValues(alpha: 0.22),
                          const Color(0xFF60A5FA).withValues(alpha: 0.80),
                          progress,
                        )!,
                        width: 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Color.lerp(
                            Colors.black.withValues(alpha: 0.28),
                            const Color(0xFF007AFF).withValues(alpha: 0.38),
                            progress,
                          )!,
                          blurRadius: lerpDouble(10, 16, progress)!,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Transform.rotate(
                      angle: _rotationAnimation.value,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Inactive icon (sparkles)
                          Opacity(
                            opacity: (1.0 - (progress * 2.0)).clamp(0.0, 1.0),
                            child: const Icon(
                              CupertinoIcons.sparkles,
                              size: 22,
                              color: Colors.white,
                            ),
                          ),
                          // Active icon (xmark)
                          Opacity(
                            opacity: ((progress - 0.5) * 2.0).clamp(0.0, 1.0),
                            child: const Icon(
                              CupertinoIcons.xmark,
                              size: 20,
                              color: Color(0xFF60A5FA),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Applies the uniform staggered slide for one menu tile (offset driven by
/// the tile's Interval(i * 0.07) animation).
class _MenuStagger extends StatelessWidget {
  final Animation<double> animation;
  final Widget child;

  const _MenuStagger({required this.animation, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) =>
          Transform.translate(offset: Offset(0, animation.value), child: child),
      child: child,
    );
  }
}

/// Action tile inside the Liquid Speed-Dial Menu. iOS pressed tint
/// (white 0.04 → 0.10 — no Material ripple) + 2 px chevron nudge on press;
/// the BouncyPressable owns scale and the tap haptic.
class _LiquidMenuActionTile extends StatefulWidget {
  final IconData icon;
  final Color iconColor;
  final Gradient iconGradient;
  final String title;
  final String subtitle;
  final String? badgeText;
  final VoidCallback onTap;

  const _LiquidMenuActionTile({
    required this.icon,
    required this.iconColor,
    required this.iconGradient,
    required this.title,
    required this.subtitle,
    this.badgeText,
    required this.onTap,
  });

  @override
  State<_LiquidMenuActionTile> createState() => _LiquidMenuActionTileState();
}

class _LiquidMenuActionTileState extends State<_LiquidMenuActionTile> {
  bool _pressed = false;

  void _setPressed(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    return BouncyPressable(
      scaleDown: 0.95,
      onTap: widget.onTap,
      child: Listener(
        onPointerDown: (_) => _setPressed(true),
        onPointerUp: (_) => _setPressed(false),
        onPointerCancel: (_) => _setPressed(false),
        child: AnimatedContainer(
          duration: AppGlassTheme.durPress,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: Colors.white.withValues(alpha: _pressed ? 0.10 : 0.04),
          ),
          child: Row(
            children: [
              // Liquid crystal icon avatar
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  gradient: widget.iconGradient,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                    width: 0.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: widget.iconColor.withValues(alpha: 0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Center(
                  child: Icon(widget.icon, color: Colors.white, size: 18),
                ),
              ),
              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            widget.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.2,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (widget.badgeText != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF007AFF)
                                  .withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: const Color(0xFF60A5FA)
                                    .withValues(alpha: 0.5),
                                width: 0.6,
                              ),
                            ),
                            child: Text(
                              widget.badgeText!,
                              style: const TextStyle(
                                color: Color(0xFF60A5FA),
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      widget.subtitle,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.74),
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),

              // Chevron nudges 2 px while pressed.
              TweenAnimationBuilder<double>(
                tween: Tween<double>(end: _pressed ? 2.0 : 0.0),
                duration: AppGlassTheme.durMicro,
                curve: AppGlassTheme.spring,
                builder: (context, nudge, child) =>
                    Transform.translate(offset: Offset(nudge, 0), child: child),
                child: const Icon(
                  CupertinoIcons.chevron_forward,
                  color: Colors.white30,
                  size: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Backward compatibility alias for CupertinoLiquidSpeedDial
typedef CupertinoMoreMenu = CupertinoLiquidSpeedDial;
