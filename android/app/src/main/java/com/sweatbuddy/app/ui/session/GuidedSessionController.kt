package com.sweatbuddy.app.ui.session

import android.content.Context
import com.sweatbuddy.app.data.GuidedEvent
import com.sweatbuddy.app.data.GuidedSessionState
import com.sweatbuddy.app.data.LogDraft
import com.sweatbuddy.app.data.SetLogRepository
import com.sweatbuddy.app.data.TrainingRepository
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow

/**
 * App-wide guided session side effects: the ongoing notification and rest-end alarm after every guided change, and
 * notification actions (**Set done**, **Skip rest**, rest end) applied to the saved draft through the same state
 * machine as the guided screen.
 */
class GuidedSessionController(
    private val context: Context,
    private val setLog: SetLogRepository,
    private val training: TrainingRepository,
    private val clock: () -> Double = { System.currentTimeMillis() / 1000.0 },
) {
    private val _changes = MutableSharedFlow<String>(extraBufferCapacity = 8)

    /** Workout ids whose draft a notification action changed, so an open guided screen reloads. */
    val changes: SharedFlow<String> = _changes

    /** Call after any guided draft change. */
    fun publish(workoutId: String, workoutTitle: String, draft: LogDraft) {
        val content = GuidedNotificationContent.from(workoutTitle, draft)
        if (content == null) {
            stop()
            return
        }
        GuidedNotifier.show(context, workoutId, content)
        val restEnds = content.restEndsAtMillis
        if (restEnds != null && restEnds > clock() * 1000) {
            GuidedNotifier.scheduleRestEnd(context, workoutId, restEnds)
        } else {
            GuidedNotifier.cancelRestEnd(context)
        }
        var published = draft
        var conditioningEnd = content.conditioningEndsAtMillis
        val run = published.conditioning
        if (run != null && run.isActive && conditioningEnd != null && conditioningEnd <= clock() * 1000) {
            val tick = com.sweatbuddy.app.domain.ConditioningTimer.tick(run, clock())
            published = published.copy(conditioning = tick.run)
            conditioningEnd = published.conditioning?.phaseEndsAt?.let { (it * 1000).toLong() }
        }
        if (conditioningEnd != null && conditioningEnd > clock() * 1000) {
            GuidedNotifier.scheduleConditioningEnd(context, workoutId, conditioningEnd)
        } else {
            GuidedNotifier.cancelConditioningEnd(context)
        }
    }

    /** The session was saved or skipped. */
    fun stop() {
        GuidedNotifier.cancelAll(context)
    }

    /** Applies a notification action. Returns true when the draft changed. */
    suspend fun handle(action: String, workoutId: String, setId: String?, completedRounds: Int? = null): Boolean {
        val workout = training.workoutSnapshot(workoutId)?.workout ?: return false
        if (workout.isCompleted) {
            stop()
            return false
        }
        val draft = setLog.savedDraft(workoutId)?.takeIf { it.guided != null } ?: return false
        val now = clock()
        val (next, applied) = when (action) {
            GuidedNotifier.ACTION_SET_DONE ->
                setId?.let { GuidedSessionState.completeSetExternally(draft, it, workout.methodology, now) } ?: (draft to false)
            GuidedNotifier.ACTION_SKIP_REST -> GuidedSessionState.skipRest(draft).let { it to (it != draft) }
            GuidedNotifier.ACTION_REST_END -> GuidedSessionState.tick(draft, workout.methodology, now).let { (ticked, event) ->
                if (event == GuidedEvent.REST_ENDED) {
                    GuidedNotificationContent.from(workout.title, ticked)?.let { GuidedNotifier.showRestDone(context, it) }
                }
                ticked to (event != GuidedEvent.NONE)
            }
            GuidedNotifier.ACTION_ROUND_DONE -> {
                val run = draft.conditioning
                if (run == null) draft to false
                else {
                    val (next, applied) = com.sweatbuddy.app.domain.ConditioningTimer.roundDone(run, completedRounds)
                    draft.copy(conditioning = next) to applied
                }
            }
            GuidedNotifier.ACTION_CONDITIONING_END -> {
                val run = draft.conditioning
                if (run == null) draft to false
                else {
                    val tick = com.sweatbuddy.app.domain.ConditioningTimer.tick(run, now)
                    draft.copy(conditioning = tick.run) to (tick.event != com.sweatbuddy.app.domain.ConditioningEvent.NONE)
                }
            }
            else -> draft to false
        }
        if (!applied) {
            publish(workoutId, workout.title, draft)
            return false
        }
        setLog.saveDraft(workoutId, next)
        publish(workoutId, workout.title, next)
        _changes.tryEmit(workoutId)
        return true
    }
}
