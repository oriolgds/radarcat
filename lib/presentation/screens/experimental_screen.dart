import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/rain_alert/rain_alert_config.dart';
import '../../core/services/rain_alert/rain_alert_notification_service.dart';
import '../providers/rain_alert_providers.dart';
import '../widgets/cupertino_glass.dart';
import '../widgets/glass_feedback.dart';
import 'rain_alert_experiment_screen.dart';
import 'rain_alert_permission_flow.dart';

/// Experimental features page (RAIN_ALERT_PLAN.md §5). A light list: one
/// switch tile per experiment. Tapping a row opens the experiment's detail
/// page with its full configuration, so the list stays small as experiments
/// are added. Every experiment is off by default.
///
/// Liquid Crystal rules honored: no nested backdrop filters, dynamic values
/// isolated from glass surfaces, package-native glass controls.
class ExperimentalScreen extends ConsumerStatefulWidget {
  const ExperimentalScreen({super.key});

  @override
  ConsumerState<ExperimentalScreen> createState() => _ExperimentalScreenState();
}

class _ExperimentalScreenState extends ConsumerState<ExperimentalScreen> {
  void _toast(
    String msg, {
    GlassToastVariant variant = GlassToastVariant.info,
  }) {
    if (!mounted) return;
    GlassToast.show(context, message: msg, variant: variant);
  }

  // ---------------------------------------------------------------------------
  // Enable flow (plan §6) — progressive, user-initiated, never a wall.
  // ---------------------------------------------------------------------------

  Future<bool> _onEnableRainAlert() async {
    final notificationsGranted =
        await RainAlertNotificationService().requestNotificationPermission();
    if (!notificationsGranted) {
      _toast(
        'Sense permís de notificacions no es poden mostrar avisos.',
        variant: GlassToastVariant.warning,
      );
    }

    // Background location: only when "Sempre GPS" is selected. A glass
    // pre-prompt explains why before opening system settings.
    if (ref.read(rainAlertConfigProvider).locationMode ==
        RainAlertLocationMode.alwaysGps) {
      if (!mounted) return true;
      await ensureBackgroundLocation(context);
    }

    final exact =
        await RainAlertNotificationService().requestExactAlarmsPermission();
    if (exact == false) {
      _toast(
        "Sense alarmes exactes l'avís pot arribar amb alguns minuts de retard.",
        variant: GlassToastVariant.warning,
      );
    }
    return true;
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(rainAlertConfigProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF0E1520),
      body: SafeArea(
        child: Column(
          children: [
            _buildNavBar(),
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  _sectionTitle('Experiments'),
                  _buildExperimentsListCard(config),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 8, top: 6),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          color: Colors.white38,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildNavBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: CupertinoGlassContainer(
        height: 58,
        borderRadius: 18,
        blurSigma: 12,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        backgroundColor: const Color(0x60162232),
        borderColor: Colors.white.withValues(alpha: 0.18),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            BouncyPressable(
              scaleDown: 0.92,
              onTap: () => Navigator.of(context).pop(),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.18),
                    width: 0.8,
                  ),
                ),
                child: const Center(
                  child: Icon(
                    CupertinoIcons.chevron_back,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ),
            const Text(
              'Experimental',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(width: 38),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Experiments list: one switch tile per experiment; tapping a row opens its
  // detail page. New experiments just add a tile here.
  // ---------------------------------------------------------------------------

  Widget _buildExperimentsListCard(RainAlertConfig config) {
    return _glassCard(
      child: Column(
        children: [
          CupertinoGlassSwitchRow(
            label: 'Actualitzacions en temps real',
            subtitle: 'Avís local de pluja imminent amb el radar de MeteoCat',
            icon: CupertinoIcons.cloud_bolt_rain_fill,
            value: config.enabled,
            onTap: () {
              Navigator.of(context).push(
                CupertinoPageRoute<void>(
                  builder: (_) => const RainAlertExperimentScreen(),
                ),
              );
            },
            onChanged: (value) async {
              if (value) {
                final ok = await _onEnableRainAlert();
                if (!ok) return;
              }
              await ref
                  .read(rainAlertConfigProvider.notifier)
                  .update((c) => c.copyWith(enabled: value));
            },
          ),
          const _CardDivider(),
          const _PlaceholderExperimentRow(
            label: 'Més experiments aviat',
            subtitle: 'Els propers experiments apareixeran aquí, desactivats',
            icon: CupertinoIcons.hammer_fill,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Shared glass building blocks
  // ---------------------------------------------------------------------------

  Widget _glassCard({required Widget child}) {
    return CupertinoGlassContainer(
      borderRadius: 20,
      blurSigma: 0,
      backgroundColor: const Color(0x451A2636),
      borderColor: Colors.white.withValues(alpha: 0.12),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
      child: child,
    );
  }
}

class _CardDivider extends StatelessWidget {
  const _CardDivider();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 14),
      child: Divider(height: 1, thickness: 0.6, color: Colors.white12),
    );
  }
}

/// Non-interactive placeholder row for future experiments: same icon-badge
/// layout as [CupertinoGlassSwitchRow] but with no switch and no tap action.
class _PlaceholderExperimentRow extends StatelessWidget {
  final String label;
  final String subtitle;
  final IconData icon;

  const _PlaceholderExperimentRow({
    required this.label,
    required this.subtitle,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.10),
                  width: 0.8,
                ),
              ),
              child: Center(
                child: Icon(icon, size: 17, color: Colors.white24),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white38,
                      fontSize: 15,
                      fontWeight: FontWeight.w400,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Colors.white24,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
