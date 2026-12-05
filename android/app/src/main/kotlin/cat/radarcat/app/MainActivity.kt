package cat.radarcat.app

import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "radarcat/rain_alert"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestIgnoreBatteryOptimizations" -> {
                        result.success(requestIgnoreBatteryOptimizations())
                    }
                    "isIgnoringBatteryOptimizations" -> {
                        val pm = getSystemService(POWER_SERVICE) as PowerManager
                        result.success(
                            pm.isIgnoringBatteryOptimizations(packageName)
                        )
                    }
                    "canScheduleExactAlarms" -> {
                        result.success(canScheduleExactAlarms())
                    }
                    "openNotificationSettings" -> {
                        result.success(openNotificationSettings())
                    }
                    "openExactAlarmSettings" -> {
                        result.success(openExactAlarmSettings())
                    }
                    "openAppSettings" -> {
                        result.success(openAppSettings())
                    }
                    "openLocationPermissionSettings" -> {
                        result.success(openLocationPermissionSettings())
                    }
                    "showLiveUpdate" -> {
                        // Native Android 16/17 progress-template Live Update
                        // with the chip countdown chronometer (see
                        // RainLiveUpdateNotification). Dart falls back to the
                        // flutter_local_notifications path when this is not
                        // implemented (background isolate).
                        val args = call.arguments as? Map<*, *>
                        result.success(
                            if (args == null) {
                                false
                            } else {
                                RainLiveUpdateNotification.show(this, args)
                            }
                        )
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** Opens this app's exact notification settings page. */
    private fun openNotificationSettings(): Boolean {
        return try {
            val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    /** Opens the exact-alarm permission page for this app (Android 12+). */
    private fun openExactAlarmSettings(): Boolean {
        if (android.os.Build.VERSION.SDK_INT < 31) return false
        return try {
            val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM)
                .setData(Uri.parse("package:$packageName"))
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    /** Opens the app details screen (location "Permetre sempre" lives there). */
    private fun openAppSettings(): Boolean {
        return try {
            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                .setData(Uri.parse("package:$packageName"))
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    /** Opens the app's Location permission page directly — the screen where
     * "Permetre sempre" is chosen. The action and the permission extra are
     * hidden from the SDK but handled by AOSP Settings (the single-permission
     * extra since Android 12); falls back to the app details page when the
     * platform cannot resolve the dedicated page. */
    private fun openLocationPermissionSettings(): Boolean {
        return try {
            val intent = Intent("android.settings.MANAGE_APP_PERMISSIONS").apply {
                putExtra(Intent.EXTRA_PACKAGE_NAME, packageName)
                putExtra(
                    "android.intent.extra.PERMISSION_NAME",
                    android.Manifest.permission.ACCESS_FINE_LOCATION
                )
            }
            startActivity(intent)
            true
        } catch (e: Exception) {
            openAppSettings()
        }
    }

    /** Returns true if the system dialog was shown (opt-in diagnostic only). */
    private fun requestIgnoreBatteryOptimizations(): Boolean {
        val pm = getSystemService(POWER_SERVICE) as PowerManager
        if (pm.isIgnoringBatteryOptimizations(packageName)) return true
        return try {
            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                .setData(Uri.parse("package:$packageName"))
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    /** Android 12+: whether exact alarms are currently allowed. */
    private fun canScheduleExactAlarms(): Boolean {
        return if (android.os.Build.VERSION.SDK_INT >= 31) {
            val am = getSystemService(ALARM_SERVICE) as android.app.AlarmManager
            am.canScheduleExactAlarms()
        } else {
            true
        }
    }
}
