import 'package:flutter/cupertino.dart';
import 'package:geolocator/geolocator.dart';

import '../widgets/glass_feedback.dart';

/// Shared background-location permission flow (plan §6). A glass pre-prompt
/// explains why the permission is needed before opening system settings, so
/// the user is never sent to Settings without context. Used by the experiments
/// list (on enable) and the rain-alert detail page (on mode change and from
/// the permissions checklist).
Future<void> ensureBackgroundLocation(BuildContext context) async {
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.whileInUse ||
      permission == LocationPermission.always) {
    if (permission == LocationPermission.always) return;
    // Foreground granted, background missing: pre-prompt, then settings.
    if (!context.mounted) return;
    final proceed = await _confirmBackgroundLocationDialog(context);
    if (proceed == true) await Geolocator.openAppSettings();
    return;
  }
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission != LocationPermission.always) {
    if (!context.mounted) return;
    GlassToast.show(
      context,
      message:
          "Mode 'Sempre GPS' requereix el permís d'ubicació 'Permetre sempre'.",
      variant: GlassToastVariant.warning,
    );
  }
}

Future<bool?> _confirmBackgroundLocationDialog(BuildContext context) {
  return showCupertinoDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => CupertinoAlertDialog(
      title: const Text("Ubicació en segon pla"),
      content: const Text(
        "Per avisar-te de pluja 15 minuts abans encara que no tinguis "
        "l'app oberta, RadarCAT necessita el permís d'ubicació "
        "'Permetre sempre'. Trieu-lo als ajustos del sistema.",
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
