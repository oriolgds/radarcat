package cat.radarcat.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.graphics.drawable.IconCompat

/**
 * Native builder for the Android 16/17 promoted ongoing "Live Update"
 * (LIVE_UPDATE_PLAN.md §2 and its §5 fallback). flutter_local_notifications
 * maps ProgressStyleInformation but never sets the chronometer, and the
 * notification chronometer is what the promoted status-bar chip renders as
 * ticking text — without it the chip shows a meaningless "0s" counting up
 * from the post time. This builder posts the full progress template natively
 * with a count-down chronometer to the arrival time, plus the rain-glyph
 * small icon.
 */
object RainLiveUpdateNotification {

    fun show(context: Context, args: Map<*, *>): Boolean {
        return try {
            val nm = NotificationManagerCompat.from(context)
            if (!nm.areNotificationsEnabled()) return false

            val channelId = args["channelId"] as String
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    channelId,
                    args["channelName"] as? String ?: "Live Update",
                    NotificationManager.IMPORTANCE_LOW,
                )
                channel.description = args["channelDescription"] as? String
                nm.createNotificationChannel(channel)
            }

            val id = (args["id"] as Number).toInt()
            val accent = (args["accent"] as Number).toInt()
            val phase = args["phase"] as? String
            val startingNow = phase == "startingNow"
            val indeterminate = args["indeterminate"] == true
            val windowMinutes = (args["windowMinutes"] as Number).toInt()
            val arrivalMs = (args["arrivalMs"] as? Number)?.toLong()
            val timeoutMs = (args["timeoutMs"] as? Number)?.toLong()
            val icon = when ((args["icon"] as? Number)?.toInt()) {
                1 -> R.drawable.ic_rain_live_2
                2 -> R.drawable.ic_rain_live_3
                3 -> R.drawable.ic_rain_live_heavy
                else -> R.drawable.ic_rain_live
            }

            val builder = NotificationCompat.Builder(context, channelId)
                .setSmallIcon(icon)
                .setContentTitle(args["title"] as? String ?: "")
                .setContentText(args["body"] as? String ?: "")
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setSilent(true)
                .setAutoCancel(false)
                .setColor(accent)
                .setPriority(
                    if (args["priorityHigh"] == true) {
                        NotificationCompat.PRIORITY_HIGH
                    } else {
                        NotificationCompat.PRIORITY_LOW
                    }
                )
                .setRequestPromotedOngoing(true)
            if (timeoutMs != null && timeoutMs > 0) builder.setTimeoutAfter(timeoutMs)

            // The promoted pill renders only the small icon plus the system
            // timer text. That timer defaults to elapsed-since-post — the
            // meaningless "0s" — whenever no chronometer is set, so every
            // phase without a countdown hides it outright. Only the imminent
            // phase shows text: a count-down to the arrival.
            if (phase == "imminent" && arrivalMs != null) {
                builder.setWhen(arrivalMs)
                    .setUsesChronometer(true)
                    .setChronometerCountDown(true)
            } else {
                builder.setShowWhen(false)
            }

            val style = NotificationCompat.ProgressStyle()
                .setProgressSegments(
                    listOf(
                        NotificationCompat.ProgressStyle.Segment(windowMinutes)
                            .setColor(accent)
                    )
                )
                .setStyledByProgress(true)
                .setProgressTrackerIcon(IconCompat.createWithResource(context, icon))
            if (indeterminate) {
                style.setProgressIndeterminate(true)
            } else if (startingNow) {
                // The countdown is done: the track reads full while the chip
                // announces "Començarà a ploure ara".
                style.setProgress(windowMinutes)
            } else if (arrivalMs != null) {
                val remainingMs = (arrivalMs - System.currentTimeMillis())
                    .coerceIn(0L, windowMinutes * 60_000L)
                style.setProgress(windowMinutes - (remainingMs / 60_000L).toInt())
            }
            builder.setStyle(style)

            // The promoted pill caches its small icon and only rebinds it
            // when the notification view is re-inflated (expand/collapse) —
            // a plain notify() update never refreshes it. On animation
            // re-posts, cancel + re-post first: that tears the entry down
            // and rebuilds it, forcing the pill to show the new glyph
            // frame. The chronometer is keyed on `when`, so the countdown
            // keeps ticking through the cycle. This is only safe while the
            // progress bar is determinate: on an indeterminate bar
            // (watching/ongoing) the teardown restarts the sweep animation
            // from zero, which reads as glitching in the expanded view —
            // those phases update in place instead.
            if (args["animateIcon"] == true && !indeterminate) {
                nm.cancel(id)
            }
            nm.notify(id, builder.build())
            true
        } catch (e: SecurityException) {
            false
        } catch (e: Exception) {
            false
        }
    }
}
