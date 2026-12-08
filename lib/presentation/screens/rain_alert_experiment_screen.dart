import 'dart:io' show Platform;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/services/rain_alert/rain_alert_config.dart';
import '../../core/services/rain_alert/rain_alert_notification_service.dart';
import '../../core/services/rain_alert/rain_alert_service.dart';
import '../providers/rain_alert_providers.dart';
import '../widgets/cupertino_glass.dart';
import '../widgets/glass_feedback.dart';
import 'rain_alert_permission_flow.dart';

/// Detail page for the "Actualitzacions en temps real" experiment. Holds the
/// configuration — explanation, permission checklist, tuning, testing tools
/// and the nowcast fusion weights — so the experiments list stays a compact
/// switch list as experiments multiply.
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
    extends ConsumerState<RainAlertExperimentScreen>
    with WidgetsBindingObserver {
  static const _platformChannel = MethodChannel('radarcat/rain_alert');

  final RainAlertNotificationService _notifier = RainAlertNotificationService();

  @override
  void initState() {
    super.initState();
    // Refresh the permission checklist when opened.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshPermissionStatus();
    });
    // ...and whenever the app comes back to the foreground: the user grants
    // permissions in system Settings, and returning must reflect the real
    // state instead of the stale values from before leaving.
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshPermissionStatus();
  }

  // Permission checklist state (refreshed on open and after each grant).
  bool _notificationsGranted = true;
  bool _exactAlarmsGranted = true;
  bool _batteryExemptionGranted = true;
  LocationPermission _locationPermission = LocationPermission.unableToDetermine;

  // Demo timing for the test Live Update (seconds). UI-only — production
  // countdowns come from the rain config, not this card.
  double _testCountdownSeconds = 15;
  double _testTextSeconds = 30;

  Future<void> _refreshPermissionStatus() async {
    try {
      final notifications = await _notifier.areNotificationsEnabled();
      var exact = true;
      try {
        exact =
            await _platformChannel.invokeMethod<bool>(
              'canScheduleExactAlarms',
            ) ??
            true;
      } catch (_) {}
      var battery = true;
      try {
        if (Platform.isAndroid) {
          battery =
              await _platformChannel.invokeMethod<bool>(
                'isIgnoringBatteryOptimizations',
              ) ??
              true;
        }
      } catch (_) {}
      var location = LocationPermission.unableToDetermine;
      try {
        location = await Geolocator.checkPermission();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _notificationsGranted = notifications;
        _exactAlarmsGranted = exact;
        _batteryExemptionGranted = battery;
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
      await _platformChannel.invokeMethod('requestIgnoreBatteryOptimizations');
      await _refreshPermissionStatus();
    } catch (_) {
      _toast(
        "No s'ha pogut obrir el diàleg d'estalvi de bateria.",
        variant: GlassToastVariant.error,
      );
    }
  }

  /// Opens the exact system settings page for a permission via the platform
  /// channel; falls back to the app details screen when the platform cannot
  /// serve the dedicated page.
  Future<void> _openSettingsPage(String method) async {
    try {
      if (Platform.isAndroid) {
        final opened =
            await _platformChannel.invokeMethod<bool>(method) ?? false;
        if (opened) return;
      }
    } catch (_) {}
    try {
      await Geolocator.openAppSettings();
    } catch (_) {}
  }

  /// The test Live Update can only appear when notifications are enabled for
  /// the app; Android drops the call silently otherwise. Requests the runtime
  /// permission first (the system dialog, shown on click — never at enable
  /// time); when the user has denied it, offers the path to system settings.
  Future<bool> _ensureNotificationsEnabledForTest() async {
    var enabled = await _notifier.requestNotificationPermission();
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
                  _sectionTitle('Configuració', onReset: _resetConfig),
                  _buildConfigCard(config),
                  const SizedBox(height: 20),
                  _sectionTitle('Proves', onReset: _resetTestCountdown),
                  _buildTestingCard(),
                  const SizedBox(height: 20),
                  _sectionTitle(
                    'Avançat · fusió del nowcast',
                    onReset: _resetAdvancedWeights,
                  ),
                  _buildAdvancedCard(config),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, {VoidCallback? onReset}) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 8, top: 6),
      child: Row(
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              color: Colors.white38,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const Spacer(),
          // Always-visible reset chip, as in the 'Opcions del mapa' modal
          // section headers: one tap returns every value of the section to
          // its default.
          if (onReset != null)
            BouncyPressable(
              scaleDown: 0.92,
              onTap: onReset,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF007AFF).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF007AFF).withValues(alpha: 0.3),
                    width: 0.8,
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      CupertinoIcons.arrow_counterclockwise,
                      size: 12,
                      color: Color(0xFF60A5FA),
                    ),
                    SizedBox(width: 4),
                    Text(
                      'Restablir',
                      style: TextStyle(
                        color: Color(0xFF60A5FA),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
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
  // Section resets ('Restablir' chips): every tunable of the section back to
  // its default in one tap. `enabled` is preserved — resetting the tunables
  // must never silently switch the experiment off.
  // ---------------------------------------------------------------------------

  void _resetConfig() {
    ref
        .read(rainAlertConfigProvider.notifier)
        .update(
          (c) => c.copyWith(
            leadTimeMinutes: 15,
            sensitivity: RainAlertSensitivity.conservative,
            locationMode: RainAlertLocationMode.alwaysGps,
            quietHoursEnabled: false,
            quietStartHour: 23,
            quietEndHour: 8,
            forecastHorizonDays: 1,
            maxCadence: RainAlertMaxCadence.minutes10,
          ),
        );
  }

  void _resetAdvancedWeights() {
    ref
        .read(rainAlertConfigProvider.notifier)
        .update(
          (c) => c.copyWith(
            weightAdvection: 0.5,
            weightTrend: 0.3,
            weightForecast: 0.2,
          ),
        );
  }

  void _resetTestCountdown() {
    setState(() {
      _testCountdownSeconds = 15;
      _testTextSeconds = 30;
    });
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
            icon: CupertinoIcons.infinite,
            color: const Color(0xFF32ADE6),
            label: 'Live Update de prova',
            value: "vigilant → compte enrere → 'Comença a ploure ara'",
          ),
          const SizedBox(height: 6),
          // Demo timing. Each of the two text phases (watching and "ara")
          // holds for the text duration; the countdown between them scales
          // on its own slider.
          _RangeSlider(
            value: _testCountdownSeconds,
            min: 5,
            max: 60,
            divisions: 11,
            label: "Durada del compte enrere",
            defaultValue: 15,
            onReset: () => setState(() => _testCountdownSeconds = 15),
            displayValueFormatter: (v) => '${v.round()} s',
            onChanged: (v) => setState(() => _testCountdownSeconds = v),
            onChangeEnd: (v) => setState(() => _testCountdownSeconds = v),
          ),
          _RangeSlider(
            value: _testTextSeconds,
            min: 5,
            max: 60,
            divisions: 11,
            label: "Durada dels textos (vigilància i 'ara')",
            defaultValue: 30,
            onReset: () => setState(() => _testTextSeconds = 30),
            displayValueFormatter: (v) => '${v.round()} s',
            onChanged: (v) => setState(() => _testTextSeconds = v),
            onChangeEnd: (v) => setState(() => _testTextSeconds = v),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _glassButton(
                  label: 'Obre Live Update',
                  icon: CupertinoIcons.eye_fill,
                  onTap: () async {
                    // Same path as production: the Android Live Update
                    // notification (LIVE_UPDATE_PLAN.md §4). The demo episode
                    // transitions watching → imminent → ongoing → close.
                    if (!await _ensureNotificationsEnabledForTest()) return;
                    final ok = await RainAlertService.instance
                        .showTestLiveUpdate(
                          countdown: Duration(
                            seconds: _testCountdownSeconds.round(),
                          ),
                          textPhase: Duration(
                            seconds: _testTextSeconds.round(),
                          ),
                        );
                    _toast(
                      ok
                          ? "Demo en curs: mira la notificació d'Android."
                          : "No s'ha pogut publicar. Revisa el permís de "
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
                  label: 'Tanca Live Update',
                  icon: CupertinoIcons.xmark_circle_fill,
                  onTap: () async {
                    await RainAlertService.instance.cancelTestLiveUpdate();
                    _toast('Live Update retirat.');
                  },
                ),
              ),
            ],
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
              'tancada. Cada botó obre directament la pàgina d\'ajustos on '
              'es concedeix.',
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
            actionLabel: _notificationsGranted ? 'Ajustos' : 'Concedeix',
            onAction: () async {
              await _openSettingsPage('openNotificationSettings');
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
            actionLabel: _exactAlarmsGranted ? 'Ajustos' : 'Concedeix',
            onAction: () async {
              await _openSettingsPage('openExactAlarmSettings');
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
            actionLabel: !backgroundLocationNeeded
                ? null
                : backgroundLocationGranted
                ? 'Ajustos'
                : 'Concedeix',
            onAction: backgroundLocationNeeded
                ? () async {
                    // Play policy: the prominent disclosure with explicit
                    // consent must precede any request or Settings jump, so
                    // an ungranted permission always routes through the
                    // shared flow instead of opening Settings directly.
                    if (backgroundLocationGranted) {
                      await _openSettingsPage('openLocationPermissionSettings');
                    } else {
                      await ensureBackgroundLocation(context);
                    }
                    await _refreshPermissionStatus();
                  }
                : null,
          ),
          const _CardDivider(),
          _permissionRow(
            granted: _batteryExemptionGranted,
            icon: CupertinoIcons.battery_75_percent,
            label: 'Estalvi de bateria',
            statusText: _batteryExemptionGranted
                ? 'Concedit — Android no aturarà les comprovacions en segon pla'
                : "Falta — Android podria aturar l'motor amb l'app tancada",
            actionLabel: _batteryExemptionGranted ? 'Ajustos' : 'Concedeix',
            onAction: _requestBatteryExemption,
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
            defaultValue: 15,
            onReset: () => ref
                .read(rainAlertConfigProvider.notifier)
                .update((c) => c.copyWith(leadTimeMinutes: 15)),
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
              defaultValue: 23,
              onReset: () => ref
                  .read(rainAlertConfigProvider.notifier)
                  .update((c) => c.copyWith(quietStartHour: 23)),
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
              defaultValue: 8,
              onReset: () => ref
                  .read(rainAlertConfigProvider.notifier)
                  .update((c) => c.copyWith(quietEndHour: 8)),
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
            defaultValue: 1,
            onReset: () => ref
                .read(rainAlertConfigProvider.notifier)
                .update((c) => c.copyWith(forecastHorizonDays: 1)),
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
            defaultValue: 0.5,
            onReset: () => ref
                .read(rainAlertConfigProvider.notifier)
                .update((c) => c.copyWith(weightAdvection: 0.5)),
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
            defaultValue: 0.3,
            onReset: () => ref
                .read(rainAlertConfigProvider.notifier)
                .update((c) => c.copyWith(weightTrend: 0.3)),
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
            defaultValue: 0.2,
            onReset: () => ref
                .read(rainAlertConfigProvider.notifier)
                .update((c) => c.copyWith(weightForecast: 0.2)),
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
/// physical units (minutes, hours, weights). [defaultValue] + [onReset]
/// enable the package's per-slider reset gem, as in the layer panel.
class _RangeSlider extends StatelessWidget {
  final double min;
  final double max;
  final int? divisions;
  final double value;
  final double? defaultValue;
  final VoidCallback? onReset;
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
    this.defaultValue,
    this.onReset,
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
      defaultValue: defaultValue == null
          ? null
          : ((defaultValue! - min) / (max - min)).clamp(0.0, 1.0),
      onReset: onReset,
      displayValueFormatter: (v) =>
          displayValueFormatter?.call(min + v * (max - min)) ??
          (min + v * (max - min)).toStringAsFixed(1),
      onChanged: (v) => onChanged?.call(min + v * (max - min)),
      onChangeEnd: (v) => onChangeEnd(min + v * (max - min)),
    );
  }
}
