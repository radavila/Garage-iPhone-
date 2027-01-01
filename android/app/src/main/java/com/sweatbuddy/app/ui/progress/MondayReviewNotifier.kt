package com.sweatbuddy.app.ui.progress

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.sweatbuddy.app.MainActivity
import com.sweatbuddy.app.R
import com.sweatbuddy.app.data.MondayReviewStore
import java.time.DayOfWeek
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.temporal.TemporalAdjusters

/** Optional local Monday-morning reminder. Inexact, so no exact-alarm permission is needed. */
object MondayReviewNotifier {
    const val CHANNEL = "monday-review"
    const val ACTION = "com.sweatbuddy.app.MONDAY_REVIEW"
    private const val NOTIFICATION_ID = 3101
    private const val REQUEST = 3101

    fun canPost(context: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            ActivityCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    fun schedule(context: Context) {
        ensureChannel(context)
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, nextMondayMorning(), pending(context))
    }

    fun cancel(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        alarms.cancel(pending(context))
        NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID)
    }

    fun rescheduleIfEnabled(context: Context) {
        if (MondayReviewStore(context).reminderEnabled) schedule(context)
    }

    fun show(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ActivityCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        ensureChannel(context)
        val open = PendingIntent.getActivity(
            context,
            REQUEST,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_guided)
            .setContentTitle("Monday review")
            .setContentText("Last week's sessions, sets, and one adjustment for this week are ready.")
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, notification)
    }

    private fun pending(context: Context): PendingIntent {
        val intent = Intent(context, MondayReviewReceiver::class.java).setAction(ACTION)
        return PendingIntent.getBroadcast(context, REQUEST, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    private fun ensureChannel(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "Monday review", NotificationManager.IMPORTANCE_DEFAULT),
        )
    }

    fun nextMondayMorning(now: LocalDateTime = LocalDateTime.now(), zone: ZoneId = ZoneId.systemDefault()): Long {
        var next = now.with(TemporalAdjusters.nextOrSame(DayOfWeek.MONDAY)).withHour(8).withMinute(0).withSecond(0).withNano(0)
        if (!next.isAfter(now)) next = next.plusWeeks(1)
        return next.atZone(zone).toInstant().toEpochMilli()
    }
}

class MondayReviewReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != MondayReviewNotifier.ACTION) return
        MondayReviewNotifier.show(context)
        if (MondayReviewStore(context).reminderEnabled) {
            MondayReviewNotifier.schedule(context)
        }
    }
}
