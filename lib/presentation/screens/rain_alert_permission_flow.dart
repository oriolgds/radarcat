import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../widgets/glass_feedback.dart';

/// Shared background-location permission flow (plan §6), engineered to
/// satisfy the Google Play User Data policy's prominent disclosure and
/// consent requirement: a clear in-app disclosure — what data is collected
/// (location), for what feature (radar rain warnings), that it is collected
/// in the background ("fins i tot quan l'aplicació està tancada o no
/// s'està utilitzant") and that nothing is shared — presented BEFORE any
/// runtime permission request or Settings navigation, and requiring an
/// explicit confirmation action (the dialog cannot be dismissed by tapping
/// outside). Used by the rain-alert detail page on mode change and from the
/// permissions checklist.
Future<void> ensureBackgroundLocation(BuildContext context) async {
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.always) return;
  if (!context.mounted) return;

  // The prominent disclosure and consent gate. 'Acceptar' is the recorded
  // consent; 'Cancel·lar' aborts without requesting anything.
  final consented = await _showBackgroundLocationDisclosure(context);
  if (consented != true || !context.mounted) return;

  if (permission == LocationPermission.denied ||
      permission == LocationPermission.unableToDetermine) {
    permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.always) return;
    if (permission == LocationPermission.denied) {
      // The runtime dialog was refused: nothing more can be done from here.
      if (!context.mounted) return;
      GlassToast.show(
        context,
        message:
            "Mode 'Sempre GPS' requereix el permís d'ubicació 'Permetre sempre'.",
        variant: GlassToastVariant.warning,
      );
      return;
    }
  }

  // Foreground granted (or previously deniedForever): the 'Permetre sempre'
  // upgrade only exists on the app's Location permission page in Settings,
  // so go straight there — consent for the background collection was just
  // given in the disclosure.
  await _openLocationPermissionSettings();
}

/// The prominent disclosure itself (Play User Data policy). Non-dismissible
/// except through its two actions: consent must be an explicit, unambiguous
/// user action. Wording follows Play's recommended template — app name, data
/// collected, the feature it enables, the background clause, and the fact
/// that the data never leaves the device.
Future<bool?> _showBackgroundLocationDisclosure(BuildContext context) {
  return showCupertinoDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => CupertinoAlertDialog(
      title: const Text('Ubicació en segon pla'),
      content: const Text(
        'RadarCAT recopila dades d\'ubicació per calcular quan la pluja '
        'arribarà a la teva ubicació i avisar-te abans, fins i tot quan '
        "l'aplicació està tancada o no s'està utilitzant.\n\n"
        "Aquestes dades no s'envien, no s'emmagatzemen i no es comparteixen "
        'amb ningú: el radar de MeteoCat i la predicció es processen '
        'íntegrament al telèfon.',
      ),
      actions: [
        CupertinoDialogAction(
          child: const Text('Cancel·lar'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
        ),
        CupertinoDialogAction(
          isDefaultAction: true,
          child: const Text('Acceptar'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
        ),
      ],
    ),
  );
}

/// Opens the app's Location permission page directly (hidden action handled
/// by AOSP Settings; Android 12+ honours the single-permission extra and
/// lands on "Ubicació"). Falls back to the app details screen when the
/// platform cannot resolve the dedicated page.
Future<void> _openLocationPermissionSettings() async {
  try {
    const channel = MethodChannel('radarcat/rain_alert');
    final opened =
        await channel.invokeMethod<bool>('openLocationPermissionSettings') ??
        false;
    if (opened) return;
  } catch (_) {}
  try {
    await Geolocator.openAppSettings();
  } catch (_) {}
}
