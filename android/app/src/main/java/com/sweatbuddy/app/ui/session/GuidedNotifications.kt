package com.sweatbuddy.app.ui.session

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.sweatbuddy.app.MainActivity
import com.sweatbuddy.app.R
import com.sweatbuddy.app.data.GuidedPhase
import com.sweatbuddy.app.data.GuidedSessionState
import com.sweatbuddy.app.data.LogDraft
import com.sweatbuddy.app.domain.SetEntry
import com.sweatbuddy.app.domain.SetKind
import com.sweatbuddy.app.domain.SetNumberFormat

/** What the ongoing guided notification shows. Pure, so it is testable on the JVM. */
data class GuidedNotificationContent(
    /** `1. Back squat` */
    val title: String,
    /** `Set 2 of 5 · 185 lb × 5 · Lower Strength` */
    val text: String,
    /** The next open set; **Set done** sends it back so a stale tap is ignored. Null when every set is done. */
    val setId: String?,
    /** Rest end in epoch milliseconds while resting, else null. */
    val restEndsAtMillis: Long?,
    val finished: Boolean,
    /** `Next set: 1. Back squat` for the rest-done alert. */
    val nextSetLine: String,
    val conditioningRunning: Boolean = false,
    val conditioningCanRoundDone: Boolean = false,
    val conditioningCompletedRounds: Int = 0,
    val conditioningEndsAtMillis: Long? = null,
    val conditioningCountsDown: Boolean = true,
    val conditioningStartedAtMillis: Long? = null,
) {
    companion object {
        fun from(workoutTitle: String, draft: LogDraft): GuidedNotificationContent? {
            if (draft.guided == null) return null
            val slotIndex = GuidedSessionState.currentSlotIndex(draft) ?: return null
            val slot = draft.slots[slotIndex]
            val progress = GuidedSessionState.progress(draft)
            val finished = GuidedSessionState.isFinished(draft)
            val setIndex = GuidedSessionState.currentSetIndex(draft)
            val set = setIndex?.let { slot.sets[it] }
            val setLine = if (finished) "All sets done" else "Set ${(setIndex ?: slot.sets.lastIndex) + 1} of ${slot.sets.size}"
            val parts = listOfNotNull(setLine, set?.let(::detail)?.takeIf { !finished }, workoutTitle)
            val timer = draft.conditioning?.takeIf { it.isActive || it.phase == com.sweatbuddy.app.domain.ConditioningPhase.SCORING }
            val timerParts = timer?.let {
                listOf(it.mode.label, "${it.completedRounds} rounds")
            }
            return GuidedNotificationContent(
                title = timer?.mode?.label ?: "${slot.position}. ${slot.movementName}",
                text = (timerParts ?: parts).joinToString(" · "),
                setId = if (finished || timer?.showsRoundDone == true) null else set?.id,
                restEndsAtMillis = progress.restEndsAt?.takeIf { progress.phase == GuidedPhase.REST && timer == null }?.let { (it * 1000).toLong() },
                finished = finished,
                nextSetLine = "Next set: ${slot.position}. ${slot.movementName}",
                conditioningRunning = timer != null,
                conditioningCanRoundDone = timer?.showsRoundDone == true,
                conditioningCompletedRounds = timer?.completedRounds ?: 0,
                conditioningEndsAtMillis = timer?.phaseEndsAt?.let { (it * 1000).toLong() },
                conditioningCountsDown = timer?.mode != com.sweatbuddy.app.domain.ConditioningMode.FOR_TIME ||
                    timer?.phase == com.sweatbuddy.app.domain.ConditioningPhase.COUNTDOWN,
                conditioningStartedAtMillis = (timer?.phaseStartedAt ?: timer?.startedAt)?.let { (it * 1000).toLong() },
            )
        }

        /** `185 lb × 5`, `0:45`, `500 m`. Same rule as iPhone `GuidedActivityContent.detail`. */
        fun detail(set: SetEntry): String? = when (set.kind) {
            SetKind.REPS -> {
                val load = set.loadValue?.let { "${SetNumberFormat.number(it)} ${set.weightUnit.raw}" }
                when {
                    load != null && set.reps != null -> "$load × ${set.reps}"
                    load != null -> load
                    set.reps != null -> "${set.reps} reps"
                    else -> null
                }
            }
            SetKind.TIME -> set.durationSeconds?.let { SetNumberFormat.clock(it) }
            SetKind.DISTANCE -> set.distanceMeters?.let { SetNumberFormat.distance(it) }
        }
    }
}

/** Ongoing guided notification, its **Set done** / **Skip rest** actions, and the inexact rest-end alarm. */
object GuidedNotifier {
    const val CHANNEL_SESSION = "guided_session"
    const val CHANNEL_REST_DONE = "guided_rest_done"
    const val NOTIFICATION_ID = 4201
    const val REST_DONE_ID = 4202

    const val ACTION_SET_DONE = "com.sweatbuddy.app.guided.SET_DONE"
    const val ACTION_SKIP_REST = "com.sweatbuddy.app.guided.SKIP_REST"
    const val ACTION_REST_END = "com.sweatbuddy.app.guided.REST_END"
    const val ACTION_ROUND_DONE = "com.sweatbuddy.app.guided.ROUND_DONE"
    const val ACTION_CONDITIONING_END = "com.sweatbuddy.app.guided.CONDITIONING_END"
    const val EXTRA_WORKOUT_ID = "workoutId"
    const val EXTRA_SET_ID = "setId"
    const val EXTRA_COMPLETED_ROUNDS = "completedRounds"

    private const val REQUEST_SET_DONE = 1
    private const val REQUEST_SKIP_REST = 2
    private const val REQUEST_REST_END = 3
    private const val REQUEST_OPEN = 4
    private const val REQUEST_ROUND_DONE = 5
    private const val REQUEST_CONDITIONING_END = 6

    fun ensureChannels(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_SESSION, "Guided session", NotificationManager.IMPORTANCE_LOW).apply {
                description = "The current set and rest countdown while a guided session runs."
                setShowBadge(false)
            },
        )
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_REST_DONE, "Rest done", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Alerts when rest between sets ends."
            },
        )
    }

    fun canPost(context: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            ActivityCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    fun build(context: Context, workoutId: String, content: GuidedNotificationContent): android.app.Notification {
        val builder = NotificationCompat.Builder(context, CHANNEL_SESSION)
            .setSmallIcon(R.drawable.ic_stat_guided)
            .setContentTitle(content.title)
            .setContentText(content.text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_WORKOUT)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(openApp(context))
        val restEnds = content.restEndsAtMillis
        val conditioningEnd = content.conditioningEndsAtMillis
        when {
            content.conditioningRunning && conditioningEnd != null && content.conditioningCountsDown -> {
                builder.setWhen(conditioningEnd).setShowWhen(true).setUsesChronometer(true).setChronometerCountDown(true)
                builder.setSubText(content.title)
            }
            content.conditioningRunning && content.conditioningStartedAtMillis != null && !content.conditioningCountsDown -> {
                builder.setWhen(content.conditioningStartedAtMillis).setShowWhen(true).setUsesChronometer(true).setChronometerCountDown(false)
                builder.setSubText(content.title)
            }
            restEnds != null -> {
                builder.setWhen(restEnds).setShowWhen(true).setUsesChronometer(true).setChronometerCountDown(true)
                builder.setSubText("Rest")
            }
            else -> builder.setShowWhen(false)
        }
        if (content.conditioningCanRoundDone) {
            builder.addAction(
                0,
                "Round done",
                roundDoneIntent(context, workoutId, content.conditioningCompletedRounds),
            )
        }
        content.setId?.let { setId ->
            builder.addAction(0, "Set done", actionIntent(context, ACTION_SET_DONE, workoutId, setId, REQUEST_SET_DONE))
        }
        if (restEnds != null) {
            builder.addAction(0, "Skip rest", actionIntent(context, ACTION_SKIP_REST, workoutId, null, REQUEST_SKIP_REST))
        }
        return builder.build()
    }

    fun show(context: Context, workoutId: String, content: GuidedNotificationContent) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ActivityCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        ensureChannels(context)
        NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, build(context, workoutId, content))
    }

    fun showRestDone(context: Context, content: GuidedNotificationContent) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ActivityCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        ensureChannels(context)
        val notification = NotificationCompat.Builder(context, CHANNEL_REST_DONE)
            .setSmallIcon(R.drawable.ic_stat_guided)
            .setContentTitle("Rest done")
            .setContentText(content.nextSetLine)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .setContentIntent(openApp(context))
            .build()
        NotificationManagerCompat.from(context).notify(REST_DONE_ID, notification)
    }

    /** Inexact, so no exact-alarm permission is needed; it may arrive a little late while the phone idles. */
    fun scheduleRestEnd(context: Context, workoutId: String, atMillis: Long) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, actionIntent(context, ACTION_REST_END, workoutId, null, REQUEST_REST_END))
    }

    fun cancelRestEnd(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        alarms.cancel(actionIntent(context, ACTION_REST_END, "", null, REQUEST_REST_END))
    }

    fun scheduleConditioningEnd(context: Context, workoutId: String, atMillis: Long) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        alarms.setAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP,
            atMillis,
            actionIntent(context, ACTION_CONDITIONING_END, workoutId, null, REQUEST_CONDITIONING_END),
        )
    }

    fun cancelConditioningEnd(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        alarms.cancel(actionIntent(context, ACTION_CONDITIONING_END, "", null, REQUEST_CONDITIONING_END))
    }

    private fun roundDoneIntent(context: Context, workoutId: String, completedRounds: Int): PendingIntent {
        val intent = Intent(context, GuidedActionReceiver::class.java)
            .setAction(ACTION_ROUND_DONE)
            .putExtra(EXTRA_WORKOUT_ID, workoutId)
            .putExtra(EXTRA_COMPLETED_ROUNDS, completedRounds)
        return PendingIntent.getBroadcast(context, REQUEST_ROUND_DONE, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    fun cancelAll(context: Context) {
        cancelRestEnd(context)
        cancelConditioningEnd(context)
        NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID)
        NotificationManagerCompat.from(context).cancel(REST_DONE_ID)
    }

    fun actionIntent(context: Context, action: String, workoutId: String, setId: String?, requestCode: Int): PendingIntent {
        val intent = Intent(context, GuidedActionReceiver::class.java)
            .setAction(action)
            .putExtra(EXTRA_WORKOUT_ID, workoutId)
        setId?.let { intent.putExtra(EXTRA_SET_ID, it) }
        return PendingIntent.getBroadcast(context, requestCode, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    private fun openApp(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        return PendingIntent.getActivity(context, REQUEST_OPEN, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }
}
