import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/cupertino_glass.dart';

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

class _SocialMediaScreenState extends State<SocialMediaScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final AnimationController _pulseController;
  late final Animation<double> _entranceFade;
  late final Animation<Offset> _headerSlide;
  late final Animation<Offset> _contentSlide;
  late final Animation<double> _pulseGlow;

  bool _isTipsExpanded = true;
  String? _copiedKey;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
    );

    _entranceFade = CurvedAnimation(
      parent: _entranceController,
      curve: Curves.easeOut,
    );

    _headerSlide = Tween<Offset>(
      begin: const Offset(0.0, -0.06),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Cubic(0.16, 1.0, 0.3, 1.0),
      ),
    );

    _contentSlide = Tween<Offset>(
      begin: const Offset(0.0, 0.04),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Cubic(0.16, 1.0, 0.3, 1.0),
      ),
    );

    // Subtle 24/7 breathing glow pulse for the live status badge
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);

    _pulseGlow = Tween<double>(begin: 0.35, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _entranceController.forward();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _openUrl(String url) async {
    HapticFeedback.lightImpact();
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
    HapticFeedback.lightImpact();
    try {
      await Clipboard.setData(ClipboardData(text: text));
      setState(() => _copiedKey = key);
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted && _copiedKey == key) {
          setState(() => _copiedKey = null);
        }
      });
    } catch (_) {}
    if (!mounted) return;
    _showToast('$label copiat al porta-retalls');
  }

  void _showToast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xF218202A),
        content: Row(
          children: [
            const Icon(
              CupertinoIcons.checkmark_alt_circle_fill,
              color: Color(0xFF34C759),
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Colors.white24, width: 0.8),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 720;

    return Scaffold(
      backgroundColor: const Color(0xFF0E1520),
      body: Stack(
        children: [
          // 1. High performance GPU ambient lighting gradients (Zero blur pass overhead)
          Positioned(
            top: -100,
            right: -80,
            child: IgnorePointer(
              child: Container(
                width: 360,
                height: 360,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF2AABEE).withValues(alpha: 0.20),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 300,
            left: -100,
            child: IgnorePointer(
              child: Container(
                width: 320,
                height: 320,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFFE1306C).withValues(alpha: 0.12),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -60,
            right: 40,
            child: IgnorePointer(
              child: Container(
                width: 280,
                height: 280,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF007AFF).withValues(alpha: 0.15),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 2. Main Screen Scaffold Content
          SafeArea(
            child: Column(
              children: [
                // Frosted Glass Top Navigation Bar
                SlideTransition(
                  position: _headerSlide,
                  child: FadeTransition(
                    opacity: _entranceFade,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      child: CupertinoGlassContainer(
                        height: 58,
                        borderRadius: 18,
                        blurSigma: 24,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        backgroundColor: const Color(0x45162232),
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
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _copiedKey == 'top_bot'
                                      ? const Color(0xFF34C759).withValues(alpha: 0.25)
                                      : Colors.white.withValues(alpha: 0.10),
                                  border: Border.all(
                                    color: _copiedKey == 'top_bot'
                                        ? const Color(0xFF34C759)
                                        : Colors.white.withValues(alpha: 0.20),
                                    width: 0.8,
                                  ),
                                ),
                                child: Center(
                                  child: Icon(
                                    _copiedKey == 'top_bot'
                                        ? CupertinoIcons.checkmark
                                        : CupertinoIcons.link,
                                    size: 17,
                                    color: _copiedKey == 'top_bot'
                                        ? const Color(0xFF4CD964)
                                        : Colors.white70,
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

                // Scrollable Body Content (Isolated for locked 60/120 FPS)
                Expanded(
                  child: SlideTransition(
                    position: _contentSlide,
                    child: FadeTransition(
                      opacity: _entranceFade,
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
                                _buildTelegramHeroCard(context),

                                const SizedBox(height: 24),

                                // OFFICIAL SOCIAL NETWORKS (INSTAGRAM & X)
                                _buildSectionHeader(
                                  title: 'XARXES SOCIALS OFICIALS',
                                  subtitle:
                                      'Segueix el seguiment meteorològic i les fotos publicades',
                                ),
                                const SizedBox(height: 10),

                                _buildSocialNetworksCards(context),

                                const SizedBox(height: 24),

                                // PHOTO SUBMISSION GUIDELINES
                                _buildCollaborationSection(),

                                const SizedBox(height: 28),

                                // FOOTER BRANDING
                                _buildFooter(),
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
          ),
        ],
      ),
    );
  }

  /// The Hero Card for the Telegram Bot.
  Widget _buildTelegramHeroCard(BuildContext context) {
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
                  border: Border.all(
                    color: Colors.transparent,
                    width: 1.2,
                  ),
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
                          color: const Color(0xFF2AABEE).withValues(alpha: 0.45),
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

                    // Animated Active 24/7 pulse indicator
                    AnimatedBuilder(
                      animation: _pulseGlow,
                      builder: (context, _) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF34C759).withValues(
                              alpha: 0.12 + (0.10 * _pulseGlow.value),
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFF34C759).withValues(
                                alpha: 0.30 + (0.35 * _pulseGlow.value),
                              ),
                              width: 0.8,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF34C759).withValues(
                                  alpha: 0.25 * _pulseGlow.value,
                                ),
                                blurRadius: 8,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFF34C759),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF34C759).withValues(
                                        alpha: _pulseGlow.value,
                                      ),
                                      blurRadius: 6,
                                      spreadRadius: 1.5,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'Actiu 24/7',
                                style: TextStyle(
                                  color: Color(0xFF4CD964),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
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
                            color: const Color(0xFF2AABEE).withValues(alpha: 0.45),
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
                        subtitle:
                            'Captura tempestes, calamarsa, núvols, neu, llamps o postes de sol.',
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
                        subtitle:
                            'Adjunta la imatge indicant municipi, comarca i el teu nom d\'usuari.',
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
                        subtitle:
                            'Les millors captures es publiquen a Instagram i X amb menció a l\'autor!',
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // High-refraction Primary CTA Button: Open Telegram Bot
                BouncyPressable(
                  scaleDown: 0.95,
                  onTap: () => _openUrl(SocialMediaScreen.telegramBotUrl),
                  child: Container(
                    height: 52,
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
                          color: const Color(0xFF2AABEE).withValues(alpha: 0.45),
                          blurRadius: 18,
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

                        const Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _TelegramVectorGlyph(size: 20),
                              SizedBox(width: 10),
                              Text(
                                'Obrir Bot a Telegram',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              SizedBox(width: 8),
                              Icon(
                                CupertinoIcons.arrow_right,
                                size: 16,
                                color: Colors.white,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 10),

                // Secondary CTA: Copy Link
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
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: _copiedKey == 'hero_bot'
                              ? const Color(0xFF34C759).withValues(alpha: 0.20)
                              : Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _copiedKey == 'hero_bot'
                                ? const Color(0xFF34C759)
                                : Colors.white.withValues(alpha: 0.16),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _copiedKey == 'hero_bot'
                                  ? CupertinoIcons.checkmark_alt
                                  : CupertinoIcons.doc_on_doc,
                              size: 13,
                              color: _copiedKey == 'hero_bot'
                                  ? const Color(0xFF4CD964)
                                  : Colors.white70,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _copiedKey == 'hero_bot'
                                  ? 'Enllaç copiat!'
                                  : SocialMediaScreen.telegramBotShortUrl,
                              style: TextStyle(
                                color: _copiedKey == 'hero_bot'
                                    ? const Color(0xFF4CD964)
                                    : Colors.white70,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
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
          child: Center(
            child: Icon(icon, size: 13, color: iconColor),
          ),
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
          description:
              'Fotografies seleccionades de la comunitat, seguiment de temporals i radar en directe.',
          badge: 'Fotos & Històries',
          badgeColor: const Color(0xFFE1306C),
          iconWidget: const _InstagramVectorGlyph(size: 26),
          iconBackgroundGradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF833AB4),
              Color(0xFFFD1D1D),
              Color(0xFFF77737),
            ],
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
          description:
              'Avisos d\'última hora, imatges de radar en temps real i novetats de RadarCAT.',
          badge: 'Temps Real & Alertes',
          badgeColor: const Color(0xFF60A5FA),
          iconWidget: const _XVectorGlyph(size: 22),
          iconBackgroundGradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF242A32),
              Color(0xFF14181F),
              Color(0xFF000000),
            ],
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
                child: Container(
                  height: 40,
                  width: 44,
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
                    child: Icon(
                      isCopied
                          ? CupertinoIcons.checkmark
                          : CupertinoIcons.doc_on_doc,
                      size: 15,
                      color: isCopied
                          ? const Color(0xFF4CD964)
                          : Colors.white70,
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
              onTap: () => setState(() => _isTipsExpanded = !_isTipsExpanded),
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
                    Text(
                      _isTipsExpanded ? 'Ocultar' : 'Veure consells',
                      style: const TextStyle(
                        color: Color(0xFF60A5FA),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _isTipsExpanded
                          ? CupertinoIcons.chevron_up
                          : CupertinoIcons.chevron_down,
                      size: 12,
                      color: const Color(0xFF60A5FA),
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
                description:
                    'Especifica sempre on s\'ha pres la captura per situar-la sobre el radar de pluja.',
              ),
              const CupertinoHairlineDivider(indent: 52),
              _buildGuidelineItem(
                icon: CupertinoIcons.clock_fill,
                iconColor: const Color(0xFFFF9500),
                title: 'Hora aproximada',
                description:
                    'Molt útil durant episodis de tempestes actives o canvis sobtats de temps.',
              ),
              const CupertinoHairlineDivider(indent: 52),
              _buildGuidelineItem(
                icon: CupertinoIcons.person_crop_circle_badge_checkmark,
                iconColor: const Color(0xFFA855F7),
                title: 'Autor i menció',
                description:
                    'Afegeix el teu compte d\'Instagram o X perquè et puguem etiquetar quan es publiqui!',
              ),
              const CupertinoHairlineDivider(indent: 52),
              _buildGuidelineItem(
                icon: CupertinoIcons.shield_lefthalf_fill,
                iconColor: const Color(0xFFFF3B30),
                title: 'Seguretat davant de tot',
                description:
                    'Gaudeix de la meteo amb precaució. No prenguis riscos davant de llamps o crescudes.',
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
            child: Center(
              child: Icon(icon, size: 16, color: iconColor),
            ),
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
            style: const TextStyle(
              fontSize: 12,
              color: Colors.white38,
            ),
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
          style: TextStyle(
            color: Colors.white24,
            fontSize: 11,
          ),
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
      child: CustomPaint(
        painter: _TelegramPainter(),
      ),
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
      child: CustomPaint(
        painter: _InstagramPainter(),
      ),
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
      child: CustomPaint(
        painter: _XPainter(),
      ),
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
