package com.sweatbuddy.app.data

import com.sweatbuddy.app.domain.RestDefaults
import com.sweatbuddy.app.domain.SetEntry
import com.sweatbuddy.app.domain.SetKind
import com.sweatbuddy.app.domain.TrainingMethodology
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlin.math.ceil

@Serializable
enum class GuidedPhase {
    @SerialName("work") WORK,
    @SerialName("rest") REST,
    @SerialName("finished") FINISHED,
}

/**
 * Guided session position, saved inside the Log draft ([LogDraft.guided]) so it survives backgrounding and
 * relaunch, and Log opens with the same sets.
 */
@Serializable
data class GuidedProgress(
    val slotIndex: Int = 0,
    val phase: GuidedPhase = GuidedPhase.WORK,
    /** Epoch seconds when the current rest ends. */
    val restEndsAt: Double? = null,
    /** Length of the current rest, for the countdown ring. */
    val restTotalSeconds: Int? = null,
    /** Epoch seconds when the running work timer ends (timed sets and duration blocks). */
    val workEndsAt: Double? = null,
    /** Epoch seconds when the timed-set start countdown ends. */
    val workCountdownEndsAt: Double? = null,
    /** Rest per slot id after a ±15 s change during the session. */
    val restSecondsBySlot: Map<String, Int> = emptyMap(),
)

enum class GuidedEvent { NONE, REST_ENDED, WORK_ENDED, COUNTDOWN_ENDED }

/**
 * Pure state machine for guided sessions: current slot, next open set, work or rest, and rest end. Every change
 * goes through the Log draft. iPhone mirrors these rules in `GuidedSessionState.swift`. Times are epoch seconds.
 */
object GuidedSessionState {
    fun progress(draft: LogDraft): GuidedProgress = draft.guided ?: GuidedProgress()

    /** Adds guided progress to a draft, starting at the first slot that still has an open set. */
    fun start(draft: LogDraft): LogDraft {
        var next = draft
        if (next.guided == null) {
            var progress = GuidedProgress(slotIndex = nextOpenSlot(draft.slots, 0) ?: 0)
            if (isFinished(draft)) progress = progress.copy(phase = GuidedPhase.FINISHED)
            next = next.copy(guided = progress)
        }
        val index = currentSlotIndex(next) ?: return next
        return next.withProgress { it.copy(slotIndex = index) }
    }

    fun currentSlotIndex(draft: LogDraft): Int? {
        if (draft.slots.isEmpty()) return null
        return progress(draft).slotIndex.coerceIn(0, draft.slots.size - 1)
    }

    fun currentSlot(draft: LogDraft): SlotLogDraft? = currentSlotIndex(draft)?.let { draft.slots[it] }

    /** The first set in the current slot that is not done yet. */
    fun currentSetIndex(draft: LogDraft): Int? =
        currentSlot(draft)?.sets?.indexOfFirst { !it.isCompleted }?.takeIf { it >= 0 }

    fun nextSlot(draft: LogDraft): SlotLogDraft? {
        val index = currentSlotIndex(draft) ?: return null
        return draft.slots.getOrNull(index + 1)
    }

    fun isSlotDone(slot: SlotLogDraft): Boolean = slot.sets.all { it.isCompleted }

    fun isFinished(draft: LogDraft): Boolean = draft.slots.all { isSlotDone(it) }

    fun restSeconds(slot: SlotLogDraft, methodology: TrainingMethodology, progress: GuidedProgress): Int =
        progress.restSecondsBySlot[slot.id] ?: RestDefaults.seconds(methodology, slot.pattern)

    /** Marks the current open set done and starts rest. After a slot's last set, moves to the next open slot. */
    fun completeSet(draft: LogDraft, methodology: TrainingMethodology, now: Double): LogDraft {
        val next = start(draft)
        val slotIndex = currentSlotIndex(next) ?: return next
        val setIndex = currentSetIndex(next)
            ?: return next.withProgress { it.copy(slotIndex = nextOpenSlot(next.slots, slotIndex) ?: slotIndex) }
        return markDone(next, slotIndex, setIndex, methodology, now)
    }

    /**
     * **Set done** from outside the guided screen (the ongoing notification). The tap names the set it saw, so a
     * repeated or late tap that no longer matches the current open set is ignored. Returns the draft and whether it applied.
     */
    fun completeSetExternally(
        draft: LogDraft,
        expectedSetId: String,
        methodology: TrainingMethodology,
        now: Double,
    ): Pair<LogDraft, Boolean> {
        val started = start(draft)
        val slot = currentSlot(started) ?: return draft to false
        val setIndex = currentSetIndex(started) ?: return draft to false
        if (slot.sets[setIndex].id != expectedSetId) return draft to false
        return completeSet(started, methodology, now) to true
    }

    /** The checklist's done check. Marking a set done starts rest like **Set done**; clearing it reopens the set. */
    fun toggleSet(draft: LogDraft, slotId: String, setId: String, methodology: TrainingMethodology, now: Double): LogDraft {
        val next = start(draft)
        val slotIndex = next.slots.indexOfFirst { it.id == slotId }.takeIf { it >= 0 } ?: return next
        val setIndex = next.slots[slotIndex].sets.indexOfFirst { it.id == setId }.takeIf { it >= 0 } ?: return next
        if (next.slots[slotIndex].sets[setIndex].isCompleted) {
            val reopened = next.updateSet(slotIndex, setIndex) { it.copy(isCompleted = false) }
            return reopened.withProgress { if (it.phase == GuidedPhase.FINISHED) it.copy(phase = GuidedPhase.WORK) else it }
        }
        return markDone(next, slotIndex, setIndex, methodology, now)
    }

    fun skipRest(draft: LogDraft): LogDraft {
        val next = start(draft)
        val finished = isFinished(next)
        return next.withProgress {
            it.copy(restEndsAt = null, restTotalSeconds = null, phase = if (finished) GuidedPhase.FINISHED else GuidedPhase.WORK)
        }
    }

    /** ±15 s. Changes the running rest and keeps the new length for the current slot's later sets. */
    fun adjustRest(draft: LogDraft, delta: Int, methodology: TrainingMethodology, now: Double): LogDraft {
        val next = start(draft)
        val slot = currentSlot(next) ?: return next
        var progress = progress(next)
        val base = restSeconds(slot, methodology, progress)
        progress = progress.copy(restSecondsBySlot = progress.restSecondsBySlot + (slot.id to RestDefaults.clamped(base + delta)))
        val endsAt = progress.restEndsAt
        if (progress.phase == GuidedPhase.REST && endsAt != null) {
            val moved = maxOf(now, endsAt + delta)
            progress = if (moved <= now) {
                progress.copy(restEndsAt = null, restTotalSeconds = null, phase = GuidedPhase.WORK)
            } else {
                progress.copy(restEndsAt = moved, restTotalSeconds = maxOf(0, (progress.restTotalSeconds ?: 0) + delta))
            }
        }
        return next.copy(guided = progress)
    }

    /** Starts the work timer for a timed set or duration block. Ends any rest. */
    fun startWork(draft: LogDraft, now: Double, countdownSeconds: Int = 0): LogDraft {
        val next = start(draft)
        val slotIndex = currentSlotIndex(next) ?: return next
        val setIndex = currentSetIndex(next) ?: return next
        val set = next.slots[slotIndex].sets[setIndex]
        val seconds = set.durationSeconds ?: return next
        if (seconds <= 0 || set.kind != SetKind.TIME) return next
        val countdown = if (countdownSeconds == 5 || countdownSeconds == 10) countdownSeconds else 0
        return next.withProgress {
            if (countdown > 0) {
                it.copy(
                    restEndsAt = null,
                    restTotalSeconds = null,
                    phase = GuidedPhase.WORK,
                    workEndsAt = null,
                    workCountdownEndsAt = now + countdown,
                )
            } else {
                it.copy(
                    restEndsAt = null,
                    restTotalSeconds = null,
                    phase = GuidedPhase.WORK,
                    workEndsAt = now + seconds,
                    workCountdownEndsAt = null,
                )
            }
        }
    }

    fun skipWorkCountdown(draft: LogDraft, now: Double): LogDraft {
        val next = start(draft)
        if (next.guided?.workCountdownEndsAt == null) return next
        val slotIndex = currentSlotIndex(next) ?: return next
        val setIndex = currentSetIndex(next) ?: return next
        val seconds = next.slots[slotIndex].sets[setIndex].durationSeconds ?: return next
        if (seconds <= 0) return next
        return next.withProgress { it.copy(workCountdownEndsAt = null, workEndsAt = now + seconds) }
    }

    fun stopWork(draft: LogDraft): LogDraft = start(draft).withProgress { it.copy(workEndsAt = null, workCountdownEndsAt = null) }

    /** Moves to a slot. A running rest keeps counting; a running work timer stops. */
    fun goTo(draft: LogDraft, slotIndex: Int): LogDraft {
        val next = start(draft)
        if (next.slots.isEmpty()) return next
        return next.withProgress { it.copy(slotIndex = slotIndex.coerceIn(0, next.slots.size - 1), workEndsAt = null, workCountdownEndsAt = null) }
    }

    /** Ends rest or completes a timed set when its time is up. */
    fun tick(draft: LogDraft, methodology: TrainingMethodology, now: Double): Pair<LogDraft, GuidedEvent> {
        val progress = draft.guided ?: return draft to GuidedEvent.NONE
        val restEndsAt = progress.restEndsAt
        if (progress.phase == GuidedPhase.REST && restEndsAt != null && restEndsAt <= now) {
            return skipRest(draft) to GuidedEvent.REST_ENDED
        }
        val countdownEnds = progress.workCountdownEndsAt
        if (countdownEnds != null && countdownEnds <= now) {
            val started = skipWorkCountdown(draft, countdownEnds)
            val workEndsAt = started.guided?.workEndsAt
            if (workEndsAt != null && workEndsAt <= now) {
                return completeSet(started, methodology, now) to GuidedEvent.WORK_ENDED
            }
            return started to GuidedEvent.COUNTDOWN_ENDED
        }
        val workEndsAt = progress.workEndsAt
        if (workEndsAt != null && workEndsAt <= now) {
            return completeSet(draft, methodology, now) to GuidedEvent.WORK_ENDED
        }
        return draft to GuidedEvent.NONE
    }

    /** Whole seconds left until [endsAt], never negative. */
    fun remainingSeconds(endsAt: Double?, now: Double): Int {
        if (endsAt == null) return 0
        return maxOf(0, ceil(endsAt - now).toInt())
    }

    private fun markDone(draft: LogDraft, slotIndex: Int, setIndex: Int, methodology: TrainingMethodology, now: Double): LogDraft {
        val next = draft.updateSet(slotIndex, setIndex) { it.copy(isCompleted = true) }.withProgress { it.copy(workEndsAt = null, workCountdownEndsAt = null) }
        if (isFinished(next)) {
            return next.withProgress {
                it.copy(slotIndex = slotIndex, phase = GuidedPhase.FINISHED, restEndsAt = null, restTotalSeconds = null)
            }
        }
        val rest = restSeconds(next.slots[slotIndex], methodology, progress(next))
        val focus = if (isSlotDone(next.slots[slotIndex])) nextOpenSlot(next.slots, slotIndex) ?: slotIndex else slotIndex
        return next.withProgress {
            if (rest > 0) {
                it.copy(slotIndex = focus, phase = GuidedPhase.REST, restEndsAt = now + rest, restTotalSeconds = rest)
            } else {
                it.copy(slotIndex = focus, phase = GuidedPhase.WORK, restEndsAt = null, restTotalSeconds = null)
            }
        }
    }

    /** First slot with an open set, searching forward from [index] and then wrapping. */
    private fun nextOpenSlot(slots: List<SlotLogDraft>, index: Int): Int? {
        if (slots.isEmpty()) return null
        val order = (index until slots.size) + (0 until minOf(index, slots.size))
        return order.firstOrNull { !isSlotDone(slots[it]) }
    }

    private fun LogDraft.withProgress(transform: (GuidedProgress) -> GuidedProgress): LogDraft =
        copy(guided = transform(guided ?: GuidedProgress()))

    private fun LogDraft.updateSet(slotIndex: Int, setIndex: Int, transform: (SetEntry) -> SetEntry): LogDraft =
        copy(
            slots = slots.mapIndexed { index, slot ->
                if (index != slotIndex) slot else slot.copy(sets = slot.sets.mapIndexed { i, set -> if (i == setIndex) transform(set) else set })
            },
        )
}
