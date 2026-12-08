import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../widgets/glass_feedback.dart';

/// Shared background-location permission flow (plan §6). A glass pre-prompt
/// explains why the permission is needed before opening the app's Location
/// permission page (where "Permetre sempre" lives), so the user is never sent
/// to Settings without context. Used by the rain-alert detail page on mode
/// change and from the permissions checklist.
Future<void> ensureBackgroundLocation(BuildContext context) async {
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.always) return;
  if (!context.mounted) return;

  if (permission == LocationPermission.whileInUse ||
      permission == LocationPermission.deniedForever) {
    // Foreground granted but background missing — or permanently denied, in
    // which case only Settings can fix it. Either way: pre-prompt, then jump
    // straight to the app's Location permission page.
    final proceed = await _confirmBackgroundLocationDialog(
      context,
      blocked: permission == LocationPermission.deniedForever,
    );
    if (proceed == true) await _openLocationPermissionSettings();
    return;
  }

  // The runtime dialog was refused: nothing more can be done from here.
  GlassToast.show(
    context,
    message:
        "Mode 'Sempre GPS' requereix el permís d'ubicació 'Permetre sempre'.",
    variant: GlassToastVariant.warning,
  );
}

Future<bool?> _confirmBackgroundLocationDialog(
  BuildContext context, {
  required bool blocked,
}) {
  return showCupertinoDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => CupertinoAlertDialog(
      title: const Text("Ubicació en segon pla"),
      content: Text(
        blocked
            ? "Per avisar-te de pluja 15 minuts abans encara que no tinguis "
                  "l'app oberta, RadarCAT necessita el permís d'ubicació "
                  "'Permetre sempre'. El permís està blocat: reactiva'l a la "
                  "pàgina d'ubicació de RadarCAT als ajustos."
            : "Per avisar-te de pluja 15 minuts abans encara que no tinguis "
                  "l'app oberta, RadarCAT necessita el permís d'ubicació "
                  "'Permetre sempre'. Trieu-lo a la pàgina d'ubicació de "
                  "RadarCAT als ajustos.",
      ),
      actions: [
        CupertinoDialogAction(
          child: const Text('Més tard'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
        ),
        CupertinoDialogAction(
          isDefaultAction: true,
          child: const Text('Obre ajustos'),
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
