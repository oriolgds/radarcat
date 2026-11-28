import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_glass_theme.dart';
import '../widgets/cupertino_glass.dart';
import '../widgets/glass_feedback.dart';

/// Motion gate shared by every new loop/entrance on this screen: honor the
/// OS reduced-motion setting, and stay static under the test binding so
/// `pumpAndSettle` remains deterministic.
bool get _motionAllowed =>
    !WidgetsBinding.instance.platformDispatcher.accessibilityFeatures
        .disableAnimations &&
    !WidgetsBinding.instance.runtimeType.toString().contains('Test');

/// Screen dedicated to RadarCAT's community channels, spotters, and social media networks.
/// Highlights the Telegram photo submission bot as the primary hero feature,
/// alongside official Instagram and X (Twitter) channels with Apple Liquid Crystal styling.
/// Fully optimized for locked 60/120 FPS by removing nested backdrop filters and using GPU layer isolation.
class SocialMediaScreen extends StatefulWidget {
  const SocialMediaScreen({super.key});

  static const String telegramBotUrl = 'https://t.me/radarcat_fotos_bot';
  static const String telegramBotHandle = '@radarcat_fotos_bot';
  static const String telegramBotShortUrl = 't.me/radarcat_fotos_bot';

  static const String instagramUrl = 'https://www.instagram.com/radarcat_ai/';
  static const String instagramHandle = '@radarcat_ai';

  static const String twitterUrl = 'https://x.com/radarcat_AI';
  static const String twitterHandle = '@radarcat_AI';

  @override
  State<SocialMediaScreen> createState() => _SocialMediaScreenState();
}

class _SocialMediaScreenState extends State<SocialMediaScreen> {
  bool _isTipsExpanded = true;
  String? _copiedKey;
  Timer? _copyResetTimer;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _copyResetTimer?.cancel();
    super.dispose();
  }

  Future<void> _openUrl(String url) async {
    // Tap haptic is owned by the BouncyPressable that invokes this —
    // never double-fire.
    try {
      final uri = Uri.parse(url);
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      if (!mounted) return;
      _showToast("No s'ha pogut obrir l'enllaç: $url");
    }
  }

  Future<void> _copyToClipboard(String text, String key, String label) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      setState(() => _copiedKey = key);
      _copyResetTimer?.cancel();
      _copyResetTimer = Timer(const Duration(seconds: 2), () {
        if (mounted && _copiedKey == key) {
          setState(() => _copiedKey = null);
        }
      });
      // GlassToast(success) fires the single hapticSuccess for us.
      _showToast(
        '$label copiat al porta-retalls',
        variant: GlassToastVariant.success,
      );
    } catch (_) {
      if (!mounted) return;
      _showToast(
        "No s'ha pogut copiar l'enllaç",
        variant: GlassToastVariant.error,
      );
    }
  }

  void _showToast(
    String message, {
    GlassToastVariant variant = GlassToastVariant.info,
  }) {
    GlassToast.show(context, message: message, variant: variant);
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 720;

    return Scaffold(
      backgroundColor: const Color(0xFF0E1520),
      body: Stack(
        children: [
          // 1. High performance GPU ambient lighting gradients (Zero blur pass
          //    overhead). Each drifts/breathes over 8 s inside its own
          //    RepaintBoundary (gated on reduced motion), desynchronised by
          //    phase offsets.
          Positioned(
            top: -100,
            right: -80,
            child: IgnorePointer(
              child: _AmbientGlow(
                width: 360,
                height: 360,
                color: const Color(0xFF2AABEE).withValues(alpha: 0.20),
                phase: 0.0,
              ),
            ),
          ),
          Positioned(
            top: 300,
            left: -100,
            child: IgnorePointer(
              child: _AmbientGlow(
                width: 320,
                height: 320,
                color: const Color(0xFFE1306C).withValues(alpha: 0.12),
                phase: 0.33,
              ),
            ),
          ),
          Positioned(
            bottom: -60,
            right: 40,
            child: IgnorePointer(
              child: _AmbientGlow(
                width: 280,
                height: 280,
                color: const Color(0xFF007AFF).withValues(alpha: 0.15),
                phase: 0.66,
              ),
            ),
          ),

          // 2. Main Screen Scaffold Content
          SafeArea(
            child: Column(
              children: [
                // Frosted Glass Top Navigation Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: CupertinoGlassContainer(
                    height: 58,
                    borderRadius: 18,
                    blurSigma: 12,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    backgroundColor: const Color(0x60162232),
                    borderColor: Colors.white.withValues(alpha: 0.22),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Back Button
                        BouncyPressable(
                          scaleDown: 0.92,
                          onTap: () => Navigator.of(context).pop(),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: 0.10),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.20),
                                width: 0.8,
                              ),
                            ),
                            child: const Center(
                              child: Icon(
                                CupertinoIcons.chevron_back,
                                size: 19,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),

                        // Center Screen Title
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              CupertinoIcons.bubble_left_bubble_right_fill,
                              size: 17,
                              color: Color(0xFF60A5FA),
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Comunitat & Xarxes',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ],
                        ),

                        // Quick Share / Copy bot link
                        BouncyPressable(
                          scaleDown: 0.92,
                          onTap: () => _copyToClipboard(
                            SocialMediaScreen.telegramBotShortUrl,
                            'top_bot',
                            'Enllaç del Bot',
                          ),
                          child: AnimatedContainer(
                            width: 38,
                            height: 38,
                            duration: _motionAllowed
                                ? const Duration(milliseconds: 220)
                                : Duration.zero,
                            curve: AppGlassTheme.spring,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _copiedKey == 'top_bot'
                                  ? const Color(0xFF34C759)
                                        .withValues(alpha: 0.25)
                                  : Colors.white.withValues(alpha: 0.10),
                              border: Border.all(
                                color: _copiedKey == 'top_bot'
                                    ? const Color(0xFF34C759)
                                    : Colors.white.withValues(alpha: 0.20),
                                width: 0.8,
                              ),
                            ),
                            child: Center(
                              child: _CopyFeedbackIcon(
                                copied: _copiedKey == 'top_bot',
                                size: 17,
                                idleIcon: CupertinoIcons.link,
                                copiedIcon: CupertinoIcons.checkmark,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Scrollable Body Content (Isolated for locked 60/120 FPS)
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics(),
                    ),
                    padding: EdgeInsets.fromLTRB(
                      isWide ? 32 : 16,
                      6,
                      isWide ? 32 : 16,
                      32,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // HERO: TELEGRAM PHOTO BOT CARD
                            _EntranceStagger(
                              index: 0,
                              child: _buildTelegramHeroCard(context),
                            ),

                            const SizedBox(height: 24),

                            // OFFICIAL SOCIAL NETWORKS (INSTAGRAM & X)
                            _EntranceStagger(
                              index: 1,
                              child: _buildSectionHeader(
                                title: 'XARXES SOCIALS OFICIALS',
                                subtitle:
                                    'Segueix el seguiment meteorològic i les fotos publicades',
                              ),
                            ),
                            const SizedBox(height: 10),

                            _EntranceStagger(
                              index: 2,
                              child: _buildSocialNetworksCards(context),
                            ),

                            const SizedBox(height: 24),

                            // PHOTO SUBMISSION GUIDELINES
                            _EntranceStagger(
                              index: 3,
                              child: _buildCollaborationSection(),
                            ),

                            const SizedBox(height: 28),

                            // FOOTER BRANDING
                            _EntranceStagger(
                              index: 4,
                              child: _buildFooter(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The Hero Card for the Telegram Bot.
  Widget _buildTelegramHeroCard(BuildContext context) {
    final isHeroCopied = _copiedKey == 'hero_bot';

    return Container(
      decoration: BoxDecoration(
        color: const Color(0x32162638),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2AABEE).withValues(alpha: 0.18),
            blurRadius: 28,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Directional Top-Left Specular Gradient Border
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.transparent, width: 1.2),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0x8052B6FF),
                      Color(0x352AABEE),
                      Color(0x10FFFFFF),
                    ],
                  ),
                ),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Tag & Animated Live Status Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Badge: Canal Principal
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2AABEE).withValues(alpha: 0.20),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFF2AABEE)
                              .withValues(alpha: 0.45),
                          width: 0.8,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            CupertinoIcons.star_fill,
                            size: 11,
                            color: Color(0xFF52B6FF),
                          ),
                          SizedBox(width: 5),
                          Text(
                            'CANAL PRINCIPAL',
                            style: TextStyle(
                              color: Color(0xFF78C7FF),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Animated Active 24/7 pulse indicator (isolated GPU layer)
                    const _Active247PulseBadge(),
                  ],
                ),

                const SizedBox(height: 16),

                // Bot Identity Header: Telegram Icon + Title + Handle
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Liquid Crystal Telegram Icon Avatar
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFF2AABEE),
                            Color(0xFF229ED9),
                            Color(0xFF0088CC),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF2AABEE)
                                .withValues(alpha: 0.45),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.35),
                          width: 1.0,
                        ),
                      ),
                      child: const Center(
                        child: _TelegramVectorGlyph(size: 32),
                      ),
                    ),

                    const SizedBox(width: 14),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Bot de RadarCAT',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            SocialMediaScreen.telegramBotHandle,
                            style: TextStyle(
                              color: Color(0xFF52B6FF),
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Envia les teves fotografies i vídeos meteorològics per ser publicats!',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.72),
                              fontSize: 13,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 18),

                // How it works 3-step timeline crystal card
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x22101C2B),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.10),
                      width: 0.8,
                    ),
                  ),
                  child: Column(
                    children: [
                      _buildStepRow(
                        step: '1',
                        icon: CupertinoIcons.camera_fill,
                        iconColor: const Color(0xFF60A5FA),
                        title: 'Fes una fotografia o vídeo',
                        subtitle: 'Captura tempestes, calamarsa, núvols, neu, llamps o postes de sol.',
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: CupertinoHairlineDivider(indent: 38),
                      ),
                      _buildStepRow(
                        step: '2',
                        icon: CupertinoIcons.paperplane_fill,
                        iconColor: const Color(0xFF2AABEE),
                        title: 'Envia-la directament al bot',
                        subtitle: 'Adjunta la imatge indicant municipi, comarca i el teu nom d\'usuari.',
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: CupertinoHairlineDivider(indent: 38),
                      ),
                      _buildStepRow(
                        step: '3',
                        icon: CupertinoIcons.star_circle_fill,
                        iconColor: const Color(0xFFFF9500),
                        title: 'La publiquem a les xarxes',
                        subtitle: 'Les millors captures es publiquen a Instagram i X amb menció a l\'autor!',
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // High-refraction Primary CTA Button: Open Telegram Bot
                // (press glow 0.45→0.70 + arrow slides +4 px)
                _TelegramCta(
                  onOpen: () => _openUrl(SocialMediaScreen.telegramBotUrl),
                ),

                const SizedBox(height: 10),

                // Secondary CTA: Copy Link (AnimatedSize width morph + icon
                // swap + checkmark pop)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    BouncyPressable(
                      scaleDown: 0.92,
                      onTap: () => _copyToClipboard(
                        SocialMediaScreen.telegramBotShortUrl,
                        'hero_bot',
                        'Enllaç del Bot',
                      ),
                      child: AnimatedSize(
                        duration: _motionAllowed
                            ? const Duration(milliseconds: 220)
                            : Duration.zero,
                        curve: AppGlassTheme.spring,
                        child: AnimatedContainer(
                          duration: _motionAllowed
                              ? const Duration(milliseconds: 220)
                              : Duration.zero,
                          curve: AppGlassTheme.spring,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: isHeroCopied
                                ? const Color(0xFF34C759)
                                      .withValues(alpha: 0.20)
                                : Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isHeroCopied
                                  ? const Color(0xFF34C759)
                                  : Colors.white.withValues(alpha: 0.16),
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _CopyFeedbackIcon(
                                copied: isHeroCopied,
                                size: 13,
                                idleIcon: CupertinoIcons.doc_on_doc,
                                copiedIcon: CupertinoIcons.checkmark_alt,
                              ),
                              const SizedBox(width: 6),
                              AnimatedSwitcher(
                                duration: _motionAllowed
                                    ? const Duration(milliseconds: 180)
                                    : Duration.zero,
                                transitionBuilder: (child, animation) =>
                                    ScaleTransition(
                                      scale: Tween<double>(
                                        begin: 0.6,
                                        end: 1.0,
                                      ).animate(animation),
                                      child: FadeTransition(
                                        opacity: animation,
                                        child: child,
                                      ),
                                    ),
                                child: Text(
                                  key: ValueKey(isHeroCopied),
                                  isHeroCopied
                                      ? 'Enllaç copiat!'
                                      : SocialMediaScreen.telegramBotShortUrl,
                                  style: TextStyle(
                                    color: isHeroCopied
                                        ? const Color(0xFF4CD964)
                                        : Colors.white70,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepRow({
    required String step,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: iconColor.withValues(alpha: 0.18),
            border: Border.all(
              color: iconColor.withValues(alpha: 0.40),
              width: 0.8,
            ),
          ),
          child: Center(child: Icon(icon, size: 13, color: iconColor)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.65),
                  fontSize: 12,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Official Social Networks: Instagram and X
  Widget _buildSocialNetworksCards(BuildContext context) {
    return CupertinoInsetGroup(
      backgroundColor: const Color(0x30182436),
      children: [
        // Instagram Row Card
        _buildSocialRowItem(
          title: 'Instagram',
          handle: SocialMediaScreen.instagramHandle,
          description: 'Fotografies seleccionades de la comunitat, seguiment de temporals i radar en directe.',
          badge: 'Fotos & Històries',
          badgeColor: const Color(0xFFE1306C),
          iconWidget: const _InstagramVectorGlyph(size: 26),
          iconBackgroundGradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF833AB4), Color(0xFFFD1D1D), Color(0xFFF77737)],
          ),
          itemKey: 'instagram',
          onTapOpen: () => _openUrl(SocialMediaScreen.instagramUrl),
          onTapCopy: () => _copyToClipboard(
            SocialMediaScreen.instagramUrl,
            'instagram',
            'Enllaç d\'Instagram',
          ),
        ),

        const CupertinoHairlineDivider(indent: 68),

        // X (Twitter) Row Card
        _buildSocialRowItem(
          title: 'X (Twitter)',
          handle: SocialMediaScreen.twitterHandle,
          description: 'Avisos d\'última hora, imatges de radar en temps real i novetats de RadarCAT.',
          badge: 'Temps Real & Alertes',
          badgeColor: const Color(0xFF60A5FA),
          iconWidget: const _XVectorGlyph(size: 22),
          iconBackgroundGradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF242A32), Color(0xFF14181F), Color(0xFF000000)],
          ),
          itemKey: 'x_twitter',
          onTapOpen: () => _openUrl(SocialMediaScreen.twitterUrl),
          onTapCopy: () => _copyToClipboard(
            SocialMediaScreen.twitterUrl,
            'x_twitter',
            'Enllaç de X',
          ),
        ),
      ],
    );
  }

  Widget _buildSocialRowItem({
    required String title,
    required String handle,
    required String description,
    required String badge,
    required Color badgeColor,
    required Widget iconWidget,
    required Gradient iconBackgroundGradient,
    required String itemKey,
    required VoidCallback onTapOpen,
    required VoidCallback onTapCopy,
  }) {
    final isCopied = _copiedKey == itemKey;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Liquid Glass Icon Avatar
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(15),
                  gradient: iconBackgroundGradient,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                    width: 0.9,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.28),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Center(child: iconWidget),
              ),

              const SizedBox(width: 14),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: badgeColor.withValues(alpha: 0.35),
                              width: 0.7,
                            ),
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(
                              color: badgeColor,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      handle,
                      style: const TextStyle(
                        color: Color(0xFF60A5FA),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.70),
                        fontSize: 12.5,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Action buttons row (Seguir + Copiar)
          Row(
            children: [
              Expanded(
                child: BouncyPressable(
                  scaleDown: 0.94,
                  onTap: onTapOpen,
                  child: Container(
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF007AFF).withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF007AFF).withValues(alpha: 0.45),
                        width: 0.8,
                      ),
                    ),
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Seguir perfil',
                            style: TextStyle(
                              color: Color(0xFF60A5FA),
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            CupertinoIcons.arrow_up_right,
                            size: 13,
                            color: const Color(0xFF60A5FA),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              BouncyPressable(
                scaleDown: 0.92,
                onTap: onTapCopy,
                child: AnimatedContainer(
                  height: 40,
                  width: 44,
                  duration: _motionAllowed
                      ? const Duration(milliseconds: 220)
                      : Duration.zero,
                  curve: AppGlassTheme.spring,
                  decoration: BoxDecoration(
                    color: isCopied
                        ? const Color(0xFF34C759).withValues(alpha: 0.20)
                        : Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isCopied
                          ? const Color(0xFF34C759)
                          : Colors.white.withValues(alpha: 0.16),
                      width: 0.8,
                    ),
                  ),
                  child: Center(
                    child: _CopyFeedbackIcon(
                      copied: isCopied,
                      size: 15,
                      idleIcon: CupertinoIcons.doc_on_doc,
                      copiedIcon: CupertinoIcons.checkmark,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Guidelines and advice for spotters and users sending photos
  Widget _buildCollaborationSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionHeader(
              title: 'COM COL·LABORAR',
              subtitle: 'Consells per enviar imatges i mencions',
            ),
            BouncyPressable(
              scaleDown: 0.90,
              // Discrete toggle → the selection tick speaks alone.
              enableHaptic: false,
              onTap: () {
                AppGlassTheme.hapticSelect();
                setState(() => _isTipsExpanded = !_isTipsExpanded);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.14),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: _motionAllowed
                          ? const Duration(milliseconds: 180)
                          : Duration.zero,
                      child: Text(
                        key: ValueKey(_isTipsExpanded),
                        _isTipsExpanded ? 'Ocultar' : 'Veure consells',
                        style: const TextStyle(
                          color: Color(0xFF60A5FA),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _isTipsExpanded ? 0.5 : 0.0,
                      duration: _motionAllowed
                          ? const Duration(milliseconds: 240)
                          : Duration.zero,
                      curve: AppGlassTheme.spring,
                      child: const Icon(
                        CupertinoIcons.chevron_down,
                        size: 12,
                        color: Color(0xFF60A5FA),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        AnimatedCrossFade(
          firstChild: CupertinoInsetGroup(
            backgroundColor: const Color(0x30182436),
            children: [
              _buildGuidelineItem(
                icon: CupertinoIcons.location_solid,
                iconColor: const Color(0xFF34C759),
                title: 'Indica municipi o comarca',
                description: 'Especifica sempre on s\'ha pres la captura per situar-la sobre el radar de pluja.',
              ),
              const CupertinoHairlineDivider(indent: 52),
              _buildGuidelineItem(
                icon: CupertinoIcons.clock_fill,
                iconColor: const Color(0xFFFF9500),
                title: 'Hora aproximada',
                description: 'Molt útil durant episodis de tempestes actives o canvis sobtats de temps.',
              ),
              const CupertinoHairlineDivider(indent: 52),
              _buildGuidelineItem(
                icon: CupertinoIcons.person_crop_circle_badge_checkmark,
                iconColor: const Color(0xFFA855F7),
                title: 'Autor i menció',
                description: 'Afegeix el teu compte d\'Instagram o X perquè et puguem etiquetar quan es publiqui!',
              ),
              const CupertinoHairlineDivider(indent: 52),
              _buildGuidelineItem(
                icon: CupertinoIcons.shield_lefthalf_fill,
                iconColor: const Color(0xFFFF3B30),
                title: 'Seguretat davant de tot',
                description: 'Gaudeix de la meteo amb precaució. No prenguis riscos davant de llamps o crescudes.',
              ),
            ],
          ),
          secondChild: const SizedBox.shrink(),
          crossFadeState: _isTipsExpanded
              ? CrossFadeState.showFirst
              : CrossFadeState.showSecond,
          duration: const Duration(milliseconds: 260),
        ),
      ],
    );
  }

  Widget _buildGuidelineItem({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String description,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: iconColor.withValues(alpha: 0.15),
              border: Border.all(
                color: iconColor.withValues(alpha: 0.35),
                width: 0.8,
              ),
            ),
            child: Center(child: Icon(icon, size: 16, color: iconColor)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 12.5,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required String subtitle,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Colors.white60,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 12, color: Colors.white38),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 5,
              height: 5,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF60A5FA),
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'RadarCAT • Comunitat Meteorològica de Catalunya',
              style: TextStyle(
                color: Colors.white38,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 5,
              height: 5,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF60A5FA),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Dades de radar en temps real proporcionades per Meteocat',
          style: TextStyle(color: Colors.white24, fontSize: 11),
        ),
      ],
    );
  }
}

/// Crisp, authentic Telegram paper-airplane vector icon
class _TelegramVectorGlyph extends StatelessWidget {
  final double size;

  const _TelegramVectorGlyph({required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _TelegramPainter()),
    );
  }
}

class _TelegramPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final paintMain = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final paintFold = Paint()
      ..color = const Color(0xFFD2EAFD)
      ..style = PaintingStyle.fill;

    // Full Paper Airplane Body Path
    final path = Path()
      ..moveTo(w * 0.88, h * 0.16)
      ..lineTo(w * 0.14, h * 0.49)
      ..lineTo(w * 0.38, h * 0.65)
      ..lineTo(w * 0.42, h * 0.86)
      ..lineTo(w * 0.54, h * 0.73)
      ..lineTo(w * 0.74, h * 0.85)
      ..close();

    canvas.drawPath(path, paintMain);

    // Inner wing fold shadow for depth
    final foldPath = Path()
      ..moveTo(w * 0.88, h * 0.16)
      ..lineTo(w * 0.38, h * 0.65)
      ..lineTo(w * 0.54, h * 0.73)
      ..close();

    canvas.drawPath(foldPath, paintFold);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Crisp Instagram camera glyph in clean white
class _InstagramVectorGlyph extends StatelessWidget {
  final double size;

  const _InstagramVectorGlyph({required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _InstagramPainter()),
    );
  }
}

class _InstagramPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.088
      ..strokeCap = StrokeCap.round;

    final fillPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(strokePaint.strokeWidth / 2),
      Radius.circular(size.width * 0.28),
    );

    // Outer rounded square
    canvas.drawRRect(rrect, strokePaint);

    // Center circle
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.5),
      size.width * 0.22,
      strokePaint,
    );

    // Top-right flash dot
    canvas.drawCircle(
      Offset(size.width * 0.74, size.height * 0.26),
      size.width * 0.055,
      fillPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Crisp modern X logo glyph
class _XVectorGlyph extends StatelessWidget {
  final double size;

  const _XVectorGlyph({required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _XPainter()),
    );
  }
}

class _XPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final w = size.width;
    final h = size.height;

    // Geometric X path
    final path = Path()
      ..moveTo(w * 0.12, h * 0.12)
      ..lineTo(w * 0.45, h * 0.54)
      ..lineTo(w * 0.12, h * 0.88)
      ..lineTo(w * 0.28, h * 0.88)
      ..lineTo(w * 0.54, h * 0.61)
      ..lineTo(w * 0.76, h * 0.88)
      ..lineTo(w * 0.88, h * 0.88)
      ..lineTo(w * 0.54, h * 0.45)
      ..lineTo(w * 0.85, h * 0.12)
      ..lineTo(w * 0.69, h * 0.12)
      ..lineTo(w * 0.45, h * 0.38)
      ..lineTo(w * 0.24, h * 0.12)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Standalone 24/7 pulse badge isolated in its own GPU layer so that
/// the continuous breathing animation never repaints the surrounding cards.
class _Active247PulseBadge extends StatefulWidget {
  const _Active247PulseBadge();

  @override
  State<_Active247PulseBadge> createState() => _Active247PulseBadgeState();
}

class _Active247PulseBadgeState extends State<_Active247PulseBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseGlow;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    if (_motionAllowed) {
      _pulseController.repeat(reverse: true);
    }

    _pulseGlow = Tween<double>(begin: 0.35, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _pulseGlow,
        builder: (context, child) {
          final g = _pulseGlow.value;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF34C759).withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
              // Border alpha breathes in phase with the dot pulse.
              border: Border.all(
                color: const Color(0xFF34C759)
                    .withValues(alpha: 0.30 + 0.40 * g),
                width: 0.8,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Opacity(
                  opacity: g,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFF34C759),
                      boxShadow: [
                        BoxShadow(
                          color: Color(0xFF34C759),
                          blurRadius: 5,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                child!,
              ],
            ),
          );
        },
        child: const Text(
          'Actiu 24/7',
          style: TextStyle(
            color: Color(0xFF4CD964),
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

// ─── Screen-local micro-widgets (social screen) ──────────────────────────────

/// Ambient background glow: 8 s drift (±12 px) + alpha breathe inside its own
/// RepaintBoundary. Instant static state under reduced motion / test binding.
class _AmbientGlow extends StatefulWidget {
  final double width;
  final double height;
  final Color color;

  /// 0.0–1.0 desync offset so the three glows don't pulse in unison.
  final double phase;

  const _AmbientGlow({
    required this.width,
    required this.height,
    required this.color,
    this.phase = 0.0,
  });

  @override
  State<_AmbientGlow> createState() => _AmbientGlowState();
}

class _AmbientGlowState extends State<_AmbientGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift;

  @override
  void initState() {
    super.initState();
    _drift = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 8000),
    );
    if (_motionAllowed) {
      _drift.value = widget.phase;
      _drift.repeat(reverse: true);
    } else {
      _drift.value = 0.5;
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _drift,
        builder: (context, child) {
          final t = _drift.value;
          final dx = _motionAllowed ? 12 * math.sin(2 * math.pi * t) : 0.0;
          return Transform.translate(
            offset: Offset(dx, -0.6 * dx),
            child: Opacity(opacity: 0.75 + 0.25 * t, child: child),
          );
        },
        child: Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [widget.color, Colors.transparent],
            ),
          ),
        ),
      ),
    );
  }
}

/// Screen entrance: fade + slide-up, delayed by `index * 60 ms` capped at
/// 300 ms. Fires once; instant under reduced motion / test binding.
class _EntranceStagger extends StatefulWidget {
  final int index;
  final Widget child;

  const _EntranceStagger({required this.index, required this.child});

  @override
  State<_EntranceStagger> createState() => _EntranceStaggerState();
}

class _EntranceStaggerState extends State<_EntranceStagger>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    if (!_motionAllowed) {
      _controller.value = 1.0;
      return;
    }
    final delay = Duration(
      milliseconds: math.min(widget.index * 60, 300),
    );
    if (delay == Duration.zero) {
      _controller.forward();
    } else {
      Future<void>.delayed(delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: _controller, curve: Curves.easeOut),
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.02),
          end: Offset.zero,
        ).animate(
          CurvedAnimation(parent: _controller, curve: AppGlassTheme.spring),
        ),
        child: widget.child,
      ),
    );
  }
}

/// Copy-button glyph: AnimatedSwitcher (180 ms, scale 0.6→1.0) between the
/// idle and copied icons, plus a one-shot 1.0→1.12→1.0 pop when the copy
/// lands.
class _CopyFeedbackIcon extends StatefulWidget {
  final bool copied;
  final double size;
  final IconData idleIcon;
  final IconData copiedIcon;

  const _CopyFeedbackIcon({
    required this.copied,
    required this.size,
    required this.idleIcon,
    required this.copiedIcon,
  });

  @override
  State<_CopyFeedbackIcon> createState() => _CopyFeedbackIconState();
}

class _CopyFeedbackIconState extends State<_CopyFeedbackIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop;

  @override
  void initState() {
    super.initState();
    _pop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
  }

  @override
  void didUpdateWidget(covariant _CopyFeedbackIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.copied && !oldWidget.copied && _motionAllowed) {
      _pop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pop,
      builder: (context, child) {
        final t = _pop.value;
        final popScale = 1.0 + 0.12 * math.sin(math.pi * t);
        return Transform.scale(
          scale: _motionAllowed ? popScale : 1.0,
          child: child,
        );
      },
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        switchInCurve: Curves.easeOutBack,
        transitionBuilder: (child, animation) => ScaleTransition(
          scale: Tween<double>(begin: 0.6, end: 1.0).animate(animation),
          child: FadeTransition(opacity: animation, child: child),
        ),
        child: Icon(
          key: ValueKey<bool>(widget.copied),
          widget.copied ? widget.copiedIcon : widget.idleIcon,
          size: widget.size,
          color: widget.copied ? const Color(0xFF4CD964) : Colors.white70,
        ),
      ),
    );
  }
}

/// Telegram primary CTA: press glow 0.45→0.70 alpha + arrow sliding +4 px
/// while pressed. Tap haptic owned by the built-in BouncyPressable.
class _TelegramCta extends StatefulWidget {
  final VoidCallback onOpen;

  const _TelegramCta({required this.onOpen});

  @override
  State<_TelegramCta> createState() => _TelegramCtaState();
}

class _TelegramCtaState extends State<_TelegramCta> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: BouncyPressable(
        scaleDown: 0.95,
        onTap: widget.onOpen,
        child: AnimatedContainer(
          height: 52,
          duration: _motionAllowed
              ? const Duration(milliseconds: 180)
              : Duration.zero,
          curve: AppGlassTheme.spring,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF2AABEE),
                Color(0xFF0088CC),
                Color(0xFF0071BC),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2AABEE)
                    .withValues(alpha: _pressed ? 0.70 : 0.45),
                blurRadius: _pressed ? 26 : 18,
                offset: const Offset(0, 4),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.40),
              width: 1.0,
            ),
          ),
          child: Stack(
            children: [
              // Bevel highlight sheen
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 24,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(15),
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withValues(alpha: 0.40),
                        Colors.white.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),

              Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _TelegramVectorGlyph(size: 20),
                    const SizedBox(width: 10),
                    const Text(
                      'Obrir Bot a Telegram',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedSlide(
                      // +4 px on a 16 px glyph = 0.25 of its size.
                      offset: _pressed
                          ? const Offset(0.25, 0)
                          : Offset.zero,
                      duration: _motionAllowed
                          ? const Duration(milliseconds: 180)
                          : Duration.zero,
                      curve: AppGlassTheme.spring,
                      child: const Icon(
                        CupertinoIcons.arrow_right,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
