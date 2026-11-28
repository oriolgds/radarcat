import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'cupertino_glass.dart';

/// Apple Liquid Crystal Speed-Dial / Floating Action Menu.
/// Features hardware-accelerated icon rotation and crossfade morph,
/// isolated liquid glass floating capsule, and staggered spring action pills with overshoot damping.
class CupertinoLiquidSpeedDial extends StatefulWidget {
  final VoidCallback onOpenFavorites;
  final VoidCallback onOpenSocialMedia;
  final VoidCallback? onOpenGeneralForecast;
  final VoidCallback? onOpenMunicipalForecast;

  const CupertinoLiquidSpeedDial({
    super.key,
    required this.onOpenFavorites,
    required this.onOpenSocialMedia,
    this.onOpenGeneralForecast,
    this.onOpenMunicipalForecast,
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
  late final Animation<double> _item1SlideAnimation;
  late final Animation<double> _item2SlideAnimation;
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

    // Staggered spring slide-in animations for the two action pills
    _item1SlideAnimation = Tween<double>(begin: -16.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.0, 0.85, curve: Cubic(0.16, 1.0, 0.3, 1.0)),
      ),
    );
    _item2SlideAnimation = Tween<double>(begin: -22.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.15, 1.0, curve: Cubic(0.16, 1.0, 0.3, 1.0)),
      ),
    );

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
    HapticFeedback.lightImpact();
    if (_portalController.isShowing) {
      _closeMenu();
    } else {
      _openMenu();
    }
  }

  void _openMenu() {
    _portalController.show();
    _animController.forward(from: 0.0);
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
                  onTap: _closeMenu,
                  onPanDown: (_) => _closeMenu(),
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
                      decoration: BoxDecoration(
                        color: const Color(0xE8141E2B),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.24),
                          width: 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.40),
                            blurRadius: 28,
                            offset: const Offset(0, 10),
                          ),
                          BoxShadow(
                            color: const Color(0xFF007AFF)
                                .withValues(alpha: 0.18),
                            blurRadius: 18,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Colors.white.withValues(alpha: 0.14),
                                Colors.white.withValues(alpha: 0.02),
                              ],
                            ),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Item 0: General Forecast
                              _LiquidMenuActionTile(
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

                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 10),
                                child: Divider(
                                  height: 9,
                                  thickness: 0.6,
                                  color: Colors.white12,
                                ),
                              ),

                              // Item 0.5: Municipal Forecast
                              _LiquidMenuActionTile(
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

                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 10),
                                child: Divider(
                                  height: 9,
                                  thickness: 0.6,
                                  color: Colors.white12,
                                ),
                              ),

                              // Item 1: Favorites
                              AnimatedBuilder(
                                animation: _item1SlideAnimation,
                                builder: (context, child) {
                                  return Transform.translate(
                                    offset: Offset(
                                      0,
                                      _item1SlideAnimation.value,
                                    ),
                                    child: child,
                                  );
                                },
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
                                padding: EdgeInsets.symmetric(horizontal: 10),
                                child: Divider(
                                  height: 9,
                                  thickness: 0.6,
                                  color: Colors.white12,
                                ),
                              ),

                              // Item 2: Community & Social Networks
                              AnimatedBuilder(
                                animation: _item2SlideAnimation,
                                builder: (context, child) {
                                  return Transform.translate(
                                    offset: Offset(
                                      0,
                                      _item2SlideAnimation.value,
                                    ),
                                    child: child,
                                  );
                                },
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
                            ],
                          ),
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

/// Action tile inside the Liquid Speed-Dial Menu
class _LiquidMenuActionTile extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return BouncyPressable(
      scaleDown: 0.95,
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: Colors.white.withValues(alpha: 0.04),
        ),
        child: Row(
          children: [
            // Liquid crystal icon avatar
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                gradient: iconGradient,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.35),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: iconColor.withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Center(child: Icon(icon, color: Colors.white, size: 18)),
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
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (badgeText != null) ...[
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
                            badgeText!,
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
                    subtitle,
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

            const Icon(
              CupertinoIcons.chevron_forward,
              color: Colors.white30,
              size: 14,
            ),
          ],
        ),
      ),
    );
  }
}

/// Backward compatibility alias for CupertinoLiquidSpeedDial
typedef CupertinoMoreMenu = CupertinoLiquidSpeedDial;
