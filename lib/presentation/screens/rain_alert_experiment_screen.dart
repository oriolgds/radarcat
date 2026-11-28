import 'dart:io' show Platform;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/services/rain_alert/rain_alert_config.dart';
import '../../core/services/rain_alert/rain_alert_notification_service.dart';
import '../../core/services/rain_alert/rain_alert_service.dart';
import '../../core/services/rain_alert/rain_alert_status.dart';
import '../providers/rain_alert_providers.dart';
import '../widgets/cupertino_glass.dart';
import '../widgets/glass_feedback.dart';
import 'rain_alert_permission_flow.dart';

/// Detail page for the "Actualitzacions en temps real" experiment. Holds the
/// full configuration — explanation, permission checklist, tuning, engine
/// status, testing tools and the nowcast fusion weights — so the experiments
/// list stays a compact switch list as experiments multiply.
///
/// Liquid Crystal rules honored: no nested backdrop filters, dynamic values
/// isolated from glass surfaces, package-native glass controls.
class RainAlertExperimentScreen extends ConsumerStatefulWidget {
  const RainAlertExperimentScreen({super.key});

  @override
  ConsumerState<RainAlertExperimentScreen> createState() =>
      _RainAlertExperimentScreenState();
}

class _RainAlertExperimentScreenState
    extends ConsumerState<RainAlertExperimentScreen> {
  static const _batteryChannel = MethodChannel('radarcat/rain_alert');

  final RainAlertNotificationService _notifier = RainAlertNotificationService();

  @override
  void initState() {
    super.initState();
    // Refresh the status card and the permission checklist when opened.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(rainAlertStatusProvider.notifier).refresh();
      _refreshPermissionStatus();
    });
  }

  // Permission checklist state (refreshed on open and after each grant).
  bool _notificationsGranted = true;
  bool _exactAlarmsGranted = true;
  LocationPermission _locationPermission = LocationPermission.unableToDetermine;

  Future<void> _refreshPermissionStatus() async {
    try {
      final notifications = await _notifier.areNotificationsEnabled();
      var exact = true;
      try {
        exact =
            await _batteryChannel.invokeMethod<bool>(
              'canScheduleExactAlarms',
            ) ??
            true;
      } catch (_) {}
      var location = LocationPermission.unableToDetermine;
      try {
        location = await Geolocator.checkPermission();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _notificationsGranted = notifications;
        _exactAlarmsGranted = exact;
        _locationPermission = location;
      });
    } catch (_) {}
  }

  void _toast(
    String msg, {
    GlassToastVariant variant = GlassToastVariant.info,
  }) {
    if (!mounted) return;
    GlassToast.show(context, message: msg, variant: variant);
  }

  Future<void> _requestBatteryExemption() async {
    try {
      if (!Platform.isAndroid) {
        _toast('Només disponible a Android.');
        return;
      }
      await _batteryChannel.invokeMethod('requestIgnoreBatteryOptimizations');
    } catch (_) {
      _toast(
        "No s'ha pogut obrir el diàleg d'estalvi de bateria.",
        variant: GlassToastVariant.error,
      );
    }
  }

  /// The test Live Update can only appear when notifications are enabled for
  /// the app; Android drops the call silently otherwise, so gate on it first.
  Future<bool> _ensureNotificationsEnabledForTest() async {
    final enabled = await _notifier.areNotificationsEnabled();
    if (enabled || !mounted) return enabled;
    var openSettings = false;
    await showCupertinoDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: const Text('Notificacions desactivades'),
        content: const Text(
          'RadarCAT no té permís de notificacions, així que el Live Update '
          "no es pot mostrar. Activa'l als ajustos del sistema.",
        ),
        actions: [
          CupertinoDialogAction(
            child: const Text('Ara no'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            child: const Text('Obre ajustos'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    ).then((v) => openSettings = v ?? false);
    if (openSettings) await Geolocator.openAppSettings();
    return false;
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(rainAlertConfigProvider);
    final status = ref.watch(rainAlertStatusProvider);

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
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      "Actualitzacions en temps real escolta el radar de "
                      "MeteoCat en segon pla i et fa arribar un avís local "
                      "uns minuts abans que la pluja arribi a la teva "
                      "ubicació o als teus punts preferits. Tot es calcula "
                      "al telèfon: no cal tenir l'app oberta i no s'envia "
                      "cap dada a cap servidor. En dies secs l'motor dorm "
                      "(1–2 consultes al dia); si la predicció anuncia "
                      "risc, puja la vigilància fins que estigui prou segur "
                      "de l'hora d'arribada i programa l'avís.",
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.36),
                        fontSize: 12.5,
                        height: 1.45,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _sectionTitle('Permisos necessaris'),
                  _buildPermissionsCard(config),
                  const SizedBox(height: 20),
                  _sectionTitle('Configuració'),
                  _buildConfigCard(config),
                  const SizedBox(height: 20),
                  _sectionTitle('Estat del sistema'),
                  _buildStatusCard(config, status),
                  const SizedBox(height: 20),
                  _sectionTitle('Proves'),
                  _buildTestingCard(),
                  const SizedBox(height: 20),
                  _sectionTitle('Avançat · fusió del nowcast'),
                  _buildAdvancedCard(config),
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
            const Expanded(
              child: Text(
                'Actualitzacions en temps real',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
            ),
            const SizedBox(width: 38),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Status card (plan §5.1 card 2)
  // ---------------------------------------------------------------------------

  Widget _buildStatusCard(RainAlertConfig config, RainAlertStatus status) {
    final enabled = config.enabled;
    return _glassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _statusRow(
            icon: enabled
                ? CupertinoIcons.checkmark_circle_fill
                : CupertinoIcons.circle,
            color: enabled ? const Color(0xFF32ADE6) : Colors.white24,
            label: 'Motor',
            value: enabled ? 'actiu' : 'inactiu',
          ),
          const _CardDivider(),
          _statusRow(
            icon: CupertinoIcons.time,
            color: Colors.white54,
            label: 'Última comprovació',
            value: _timeOr(status.lastCheckAt, 'mai'),
          ),
          const _CardDivider(),
          _statusRow(
            icon: CupertinoIcons.arrow_clockwise,
            color: Colors.white54,
            label: 'Propera comprovació',
            value: _timeOr(status.nextCheckAt, '—'),
          ),
          const _CardDivider(),
          RepaintBoundary(
            child: _statusRow(
              icon: CupertinoIcons.drop,
              color: const Color(0xFF38BDF8),
              label: 'Probabilitat fusió',
              value: status.lastFusedProbability == null
                  ? '—'
                  : '${(status.lastFusedProbability! * 100).toStringAsFixed(0)} %'
                        ' (adv ${((status.lastAdvectionProbability ?? 0) * 100).toStringAsFixed(0)} %)',
            ),
          ),
          const _CardDivider(),
          _statusRow(
            icon: CupertinoIcons.doc_text,
            color: Colors.white54,
            label: 'Última decisió',
            value: status.decisionDetail ?? '—',
          ),
          const _CardDivider(),
          _statusRow(
            icon: CupertinoIcons.bell_fill,
            color: const Color(0xFF0A84FF),
            label: 'Pròxim avís',
            value: _timeOr(status.nextAlertAt, '—'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _glassButton(
                  label: 'Comprova ara',
                  icon: CupertinoIcons.play_fill,
                  onTap: () async {
                    _toast('Executant comprovació...');
                    await RainAlertService.instance.runRadarCheck();
                    await ref.read(rainAlertStatusProvider.notifier).refresh();
                    _toast('Comprovació completada.');
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _glassButton(
                  label: 'Refresca estat',
                  icon: CupertinoIcons.refresh,
                  onTap: () async {
                    await ref.read(rainAlertStatusProvider.notifier).refresh();
                    _toast('Estat actualitzat.');
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _timeOr(DateTime? time, String fallback) {
    if (time == null) return fallback;
    final local = time.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)} ${two(local.hour)}:${two(local.minute)}';
  }

  Widget _statusRow({
    required IconData icon,
    required Color color,
    required String label,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(color: Colors.white60, fontSize: 13),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Testing card: exercise the pipeline without waiting for rain
  // ---------------------------------------------------------------------------

  Widget _buildTestingCard() {
    return _glassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _statusRow(
            icon: CupertinoIcons.alarm,
            color: const Color(0xFF0A84FF),
            label: 'Avís de prova',
            value: 'notificació exacta en ~2 min',
          ),
          const SizedBox(height: 10),
          _glassButton(
            label: 'Dispara avís de prova',
            icon: CupertinoIcons.alarm_fill,
            onTap: () async {
              final ok = await RainAlertService.instance.scheduleTestAlert();
              _toast(
                ok
                    ? 'Avís programat — mira la notificació en ~2 min.'
                    : 'No s\'ha pogut programar (permís d\'alarmes exactes?).',
              );
            },
          ),
          const SizedBox(height: 10),
          _statusRow(
            icon: CupertinoIcons.antenna_radiowaves_left_right,
            color: const Color(0xFF32ADE6),
            label: 'Força finestra de risc',
            value: 'vigilància real amb forecast sec',
          ),
          const SizedBox(height: 10),
          _glassButton(
            label: 'Força vigilància ara',
            icon: CupertinoIcons.play_circle_fill,
            onTap: () async {
              _toast('Forçant finestra de risc...');
              await RainAlertService.instance.forceRiskWindowToday();
              await RainAlertService.instance.runRadarCheck();
              await ref.read(rainAlertStatusProvider.notifier).refresh();
              _toast('Fet — l\'estat mostra el nowcast real.');
            },
          ),
          const SizedBox(height: 10),
          _statusRow(
            icon: CupertinoIcons.infinite,
            color: const Color(0xFF32ADE6),
            label: 'Live Update de prova',
            value: 'notificació persistent (Android 17)',
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _glassButton(
                  label: 'Vigilant',
                  icon: CupertinoIcons.eye_fill,
                  onTap: () async {
                    if (!await _ensureNotificationsEnabledForTest()) return;
                    final ok = await RainAlertService.instance
                        .showTestLiveUpdate(imminent: false);
                    _toast(
                      ok
                          ? 'Live Update "vigilant" publicat (cian).'
                          : 'No s\'ha pogut publicar. Revisa el permís de '
                                'notificacions.',
                      variant: ok
                          ? GlassToastVariant.info
                          : GlassToastVariant.error,
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _glassButton(
                  label: 'Imminent',
                  icon: CupertinoIcons.exclamationmark_triangle_fill,
                  onTap: () async {
                    if (!await _ensureNotificationsEnabledForTest()) return;
                    final ok = await RainAlertService.instance
                        .showTestLiveUpdate(imminent: true);
                    _toast(
                      ok
                          ? 'Live Update "imminent" publicat (blau).'
                          : 'No s\'ha pogut publicar. Revisa el permís de '
                                'notificacions.',
                      variant: ok
                          ? GlassToastVariant.info
                          : GlassToastVariant.error,
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _glassButton(
            label: 'Cancel·la Live Update',
            icon: CupertinoIcons.xmark_circle_fill,
            onTap: () async {
              await RainAlertService.instance.cancelTestLiveUpdate();
              _toast('Live Update retirat.');
            },
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Permissions checklist (plan §6): one row per permission, live status,
  // explicit action. The user always knows what is missing and why.
  // ---------------------------------------------------------------------------

  Widget _buildPermissionsCard(RainAlertConfig config) {
    final backgroundLocationNeeded =
        config.locationMode == RainAlertLocationMode.alwaysGps;
    final backgroundLocationGranted =
        _locationPermission == LocationPermission.always;

    return _glassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              "Concedeix aquests permisos perquè l'avís funcioni amb l'app "
              "tancada. Pots comprovar-los o tornar-los a demanar aquí.",
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ),
          _permissionRow(
            granted: _notificationsGranted,
            icon: CupertinoIcons.bell_fill,
            label: 'Notificacions',
            statusText: _notificationsGranted
                ? 'Concedit — els avisos es poden mostrar'
                : 'Falta — sense això no veuràs cap avís',
            actionLabel: _notificationsGranted ? null : 'Concedeix',
            onAction: () async {
              await _notifier.requestNotificationPermission();
              await _refreshPermissionStatus();
            },
          ),
          const _CardDivider(),
          _permissionRow(
            granted: _exactAlarmsGranted,
            icon: CupertinoIcons.alarm_fill,
            label: 'Alarmes exactes',
            statusText: _exactAlarmsGranted
                ? "Concedit — l'avís sonarà a l'hora justa"
                : "Falta — l'avís podria arribar amb alguns minuts de retard",
            actionLabel: _exactAlarmsGranted ? null : 'Concedeix',
            onAction: () async {
              await _notifier.requestExactAlarmsPermission();
              await _refreshPermissionStatus();
            },
          ),
          const _CardDivider(),
          _permissionRow(
            granted: backgroundLocationGranted,
            icon: CupertinoIcons.location_fill,
            label: 'Ubicació en segon pla',
            statusText: !backgroundLocationNeeded
                ? 'No necessari en el mode "Preferits"'
                : backgroundLocationGranted
                ? 'Concedit — "Permetre sempre" actiu'
                : "Falta — cal \"Permetre sempre\" per vigilar el radar "
                      "amb l'app tancada",
            actionLabel: !backgroundLocationNeeded || backgroundLocationGranted
                ? null
                : 'Concedeix',
            onAction: backgroundLocationNeeded && !backgroundLocationGranted
                ? () async {
                    await ensureBackgroundLocation(context);
                    await _refreshPermissionStatus();
                  }
                : null,
          ),
        ],
      ),
    );
  }

  Widget _permissionRow({
    required bool granted,
    required IconData icon,
    required String label,
    required String statusText,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final color = granted ? const Color(0xFF30D158) : const Color(0xFFFF9F0A);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        children: [
          Icon(
            granted
                ? CupertinoIcons.checkmark_circle_fill
                : CupertinoIcons.exclamationmark_circle_fill,
            size: 17,
            color: color,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  statusText,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.42),
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          if (actionLabel != null)
            BouncyPressable(
              scaleDown: 0.94,
              onTap: onAction,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF0A84FF).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF0A84FF).withValues(alpha: 0.45),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  actionLabel,
                  style: const TextStyle(
                    color: Color(0xFF64B5FF),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Configuration card: everything the experiment offers to tune
  // ---------------------------------------------------------------------------

  Widget _buildConfigCard(RainAlertConfig config) {
    return _glassCard(
      child: Column(
        children: [
          _RangeSlider(
            value: config.leadTimeMinutes.toDouble(),
            min: 5,
            max: 60,
            divisions: 11,
            label: 'Antelació de l\'avís',
            displayValueFormatter: (v) => '${v.round()} min',
            onChanged: (_) {},
            onChangeEnd: (v) => ref
                .read(rainAlertConfigProvider.notifier)
                .update((c) => c.copyWith(leadTimeMinutes: v.round())),
          ),
          const _CardDivider(),
          _segmentedRow(
            label: 'Sensibilitat',
            subtitle: 'Estricte = gairebé zero falsos avisos',
            selected: config.sensitivity.index,
            options: const [
              CupertinoPillOption<int>(value: 0, label: 'Estricte'),
              CupertinoPillOption<int>(value: 1, label: 'Equilibrat'),
              CupertinoPillOption<int>(value: 2, label: 'Sensible'),
            ],
            onChanged: (v) => ref
                .read(rainAlertConfigProvider.notifier)
                .update(
                  (c) =>
                      c.copyWith(sensitivity: RainAlertSensitivity.values[v]),
                ),
          ),
          const _CardDivider(),
          _segmentedRow(
            label: 'Ubicació',
            subtitle: config.locationMode == RainAlertLocationMode.alwaysGps
                ? 'Segueix el GPS (permís de segon pla)'
                : 'Només els punts preferits desats',
            selected: config.locationMode.index,
            options: const [
              CupertinoPillOption<int>(value: 0, label: 'Sempre GPS'),
              CupertinoPillOption<int>(value: 1, label: 'Preferits'),
            ],
            onChanged: (v) async {
              final next = RainAlertLocationMode.values[v];
              if (next == RainAlertLocationMode.alwaysGps) {
                await ensureBackgroundLocation(context);
              }
              await ref
                  .read(rainAlertConfigProvider.notifier)
                  .update((c) => c.copyWith(locationMode: next));
            },
          ),
          const _CardDivider(),
          CupertinoGlassSwitchRow(
            label: 'Hores de silenci',
            subtitle:
                'Els avisos s\'ajornen (mai s\'eliminen) fins ${config.quietEndHour}:00',
            icon: CupertinoIcons.moon_fill,
            value: config.quietHoursEnabled,
            onChanged: (value) => ref
                .read(rainAlertConfigProvider.notifier)
                .update((c) => c.copyWith(quietHoursEnabled: value)),
          ),
          if (config.quietHoursEnabled) ...[
            _RangeSlider(
              value: config.quietStartHour.toDouble(),
              min: 0,
              max: 23,
              divisions: 23,
              label: 'Inici silenci',
              displayValueFormatter: (v) => '${v.round()}:00',
              onChanged: (_) {},
              onChangeEnd: (v) => ref
                  .read(rainAlertConfigProvider.notifier)
                  .update((c) => c.copyWith(quietStartHour: v.round())),
            ),
            _RangeSlider(
              value: config.quietEndHour.toDouble(),
              min: 0,
              max: 23,
              divisions: 23,
              label: 'Fi silenci',
              displayValueFormatter: (v) => '${v.round()}:00',
              onChanged: (_) {},
              onChangeEnd: (v) => ref
                  .read(rainAlertConfigProvider.notifier)
                  .update((c) => c.copyWith(quietEndHour: v.round())),
            ),
          ],
          const _CardDivider(),
          _RangeSlider(
            value: config.forecastHorizonDays.toDouble(),
            min: 1,
            max: 3,
            divisions: 2,
            label: 'Rang de dies de la porta diària',
            displayValueFormatter: (v) => '${v.round()} d',
            onChanged: (_) {},
            onChangeEnd: (v) => ref
                .read(rainAlertConfigProvider.notifier)
                .update((c) => c.copyWith(forecastHorizonDays: v.round())),
          ),
          const _CardDivider(),
          _segmentedRow(
            label: 'Cadència màxima',
            subtitle: 'Mínim interval entre comprovacions de radar',
            selected: config.maxCadence.index,
            options: const [
              CupertinoPillOption<int>(value: 0, label: '10 min'),
              CupertinoPillOption<int>(value: 1, label: '20 min'),
              CupertinoPillOption<int>(value: 2, label: '30 min'),
            ],
            onChanged: (v) => ref
                .read(rainAlertConfigProvider.notifier)
                .update(
                  (c) => c.copyWith(maxCadence: RainAlertMaxCadence.values[v]),
                ),
          ),
          const _CardDivider(),
          BouncyPressable(
            scaleDown: 0.985,
            behavior: HitTestBehavior.opaque,
            onTap: _requestBatteryExemption,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                children: [
                  Icon(
                    CupertinoIcons.battery_75_percent,
                    size: 17,
                    color: Colors.white60,
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      "Exemptar d'estalvi de bateria",
                      style: TextStyle(color: Colors.white, fontSize: 15),
                    ),
                  ),
                  Icon(
                    CupertinoIcons.chevron_forward,
                    size: 14,
                    color: Colors.white30,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Advanced card (plan §3.3 tunables)
  // ---------------------------------------------------------------------------

  Widget _buildAdvancedCard(RainAlertConfig config) {
    return _glassCard(
      child: Column(
        children: [
          _RangeSlider(
            value: config.weightAdvection,
            min: 0.1,
            max: 1.0,
            label: 'Pes advecció (MeteoCat nowcast)',
            displayValueFormatter: (v) => v.toStringAsFixed(2),
            onChanged: (_) {},
            onChangeEnd: (v) => ref
                .read(rainAlertConfigProvider.notifier)
                .update((c) => c.copyWith(weightAdvection: v)),
          ),
          const _CardDivider(),
          _RangeSlider(
            value: config.weightTrend,
            min: 0.0,
            max: 0.6,
            label: 'Pes tendència radar',
            displayValueFormatter: (v) => v.toStringAsFixed(2),
            onChanged: (_) {},
            onChangeEnd: (v) => ref
                .read(rainAlertConfigProvider.notifier)
                .update((c) => c.copyWith(weightTrend: v)),
          ),
          const _CardDivider(),
          _RangeSlider(
            value: config.weightForecast,
            min: 0.0,
            max: 0.5,
            label: 'Pes predicció diària',
            displayValueFormatter: (v) => v.toStringAsFixed(2),
            onChanged: (_) {},
            onChangeEnd: (v) => ref
                .read(rainAlertConfigProvider.notifier)
                .update((c) => c.copyWith(weightForecast: v)),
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

  Widget _segmentedRow({
    required String label,
    required String subtitle,
    required int selected,
    required List<CupertinoPillOption<int>> options,
    required ValueChanged<int> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(color: Colors.white38, fontSize: 12),
          ),
          const SizedBox(height: 10),
          CupertinoSlidingPillControl<int>(
            selectedValue: selected,
            onValueChanged: onChanged,
            options: options,
          ),
        ],
      ),
    );
  }

  Widget _glassButton({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return BouncyPressable(
      scaleDown: 0.96,
      onTap: onTap,
      child: Container(
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.16),
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: Colors.white70),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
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

/// Maps a [min, max] range onto the normalized (0–1) [CupertinoLiquidSlider].
/// Keeps the jelly-thumb/slider visuals of the shared control while exposing
/// physical units (minutes, hours, weights).
class _RangeSlider extends StatelessWidget {
  final double min;
  final double max;
  final int? divisions;
  final double value;
  final String? label;
  final String Function(double value)? displayValueFormatter;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double> onChangeEnd;

  const _RangeSlider({
    required this.min,
    required this.max,
    required this.value,
    required this.onChangeEnd,
    this.divisions,
    this.label,
    this.displayValueFormatter,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final norm = ((value - min) / (max - min)).clamp(0.0, 1.0);
    return CupertinoLiquidSlider(
      value: norm,
      divisions: divisions,
      label: label,
      displayValueFormatter: (v) =>
          displayValueFormatter?.call(min + v * (max - min)) ??
          (min + v * (max - min)).toStringAsFixed(1),
      onChanged: (v) => onChanged?.call(min + v * (max - min)),
      onChangeEnd: (v) => onChangeEnd(min + v * (max - min)),
    );
  }
}
