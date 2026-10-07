import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'cupertino_glass.dart';

/// Apple Liquid Crystal Speed-Dial / Floating Action Menu.
/// Replaces legacy PopupMenu with a luxury staggered spring animation,
/// crystal action pills, specular rim lighting, and non-blocking map touch handling.
class CupertinoLiquidSpeedDial extends StatefulWidget {
  final VoidCallback onOpenFavorites;
  final VoidCallback onOpenSocialMedia;

  const CupertinoLiquidSpeedDial({
    super.key,
    required this.onOpenFavorites,
    required this.onOpenSocialMedia,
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
  late final Animation<double> _iconRotationAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      reverseDuration: const Duration(milliseconds: 240),
    );

    // Apple spring deceleration curve
    final curved = CurvedAnimation(
      parent: _animController,
      curve: const Cubic(0.16, 1.0, 0.3, 1.0),
      reverseCurve: Curves.easeInCubic,
    );

    _scaleAnimation = Tween<double>(begin: 0.82, end: 1.0).animate(curved);
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.0, 0.65, curve: Curves.easeOut),
        reverseCurve: const Interval(0.4, 1.0, curve: Curves.easeIn),
      ),
    );

    // Staggered slide animations for the two action pills
    _item1SlideAnimation = Tween<double>(begin: -14.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.0, 0.85, curve: Cubic(0.16, 1.0, 0.3, 1.0)),
      ),
    );
    _item2SlideAnimation = Tween<double>(begin: -20.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.2, 1.0, curve: Cubic(0.16, 1.0, 0.3, 1.0)),
      ),
    );

    _iconRotationAnimation = Tween<double>(
      begin: 0.0,
      end: 0.5,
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
    setState(() {});
  }

  void _closeMenu() {
    _animController.reverse().then((_) {
      if (mounted &&
          !_animController.isAnimating &&
          _animController.value == 0) {
        _portalController.hide();
        setState(() {});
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

  @override
  Widget build(BuildContext context) {
    final isOpen = _portalController.isShowing;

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
                offset: const Offset(0, 10),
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
                      width: 230,
                      decoration: BoxDecoration(
                        color: const Color(0x65141E2B),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.24),
                          width: 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.38),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                          BoxShadow(
                            color: const Color(0xFF007AFF)
                                .withValues(alpha: 0.15),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Colors.white.withValues(alpha: 0.12),
                                  Colors.transparent,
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
              ),
            ],
          );
        },
        child: AnimatedBuilder(
          animation: _iconRotationAnimation,
          builder: (context, _) {
            return CupertinoGlassIconButton(
              icon: isOpen ? CupertinoIcons.xmark : CupertinoIcons.sparkles,
              tooltip: isOpen ? 'Tancar menú' : 'Més opcions',
              size: 48,
              iconSize: isOpen ? 20 : 22,
              isActive: isOpen,
              onPressed: _toggleMenu,
            );
          },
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
