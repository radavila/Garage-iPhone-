package com.sweatbuddy.app.data

import com.sweatbuddy.app.domain.Dates
import com.sweatbuddy.app.domain.LoadBias
import com.sweatbuddy.app.domain.MondayAdjustmentKind
import com.sweatbuddy.app.domain.MondayReview
import com.sweatbuddy.app.domain.MondayReviewService
import com.sweatbuddy.app.domain.ProgressService
import com.sweatbuddy.app.domain.TrainingDaySchedule

/** Applies an accepted Monday review adjustment to the generated week. Keep as-is writes nothing. */
class MondayReviewApplier(
    private val db: AppDatabase,
    private val training: TrainingRepository,
) {
    suspend fun accept(review: MondayReview): String {
        return when (val kind = review.adjustment.kind) {
            is MondayAdjustmentKind.DropDays -> {
                val dao = db.dao()
                val settings = dao.settings() ?: UserSettingsEntity()
                dao.upsertSettings(
                    settings.copy(
                        trainingDaysPerWeek = TrainingDaySchedule.clamp(kind.to),
                        updatedAt = System.currentTimeMillis(),
                    ),
                )
                training.generateCurrentWeek()
                "This week is set to ${kind.to} training days."
            }
            is MondayAdjustmentKind.AddLoad -> {
                bumpLoad(kind.movementKey, kind.deltaPounds)
                "This week's ${kind.movementName.lowercase()} top set is up 5 lb."
            }
            is MondayAdjustmentKind.HoldLoad -> "This week's loads stay as prescribed."
            MondayAdjustmentKind.KeepPlan -> "This week's plan is unchanged."
        }
    }

    private suspend fun bumpLoad(movementKey: String, deltaPounds: Double) {
        val dao = db.dao()
        val weekStart = Dates.mondayStart()
        val weekEnd = weekStart.plusWeeks(1)
        val progress = db.progressDao()
        var lastTop = 0.0
        val slotResults = progress.slotResults().groupBy { it.sessionResultId }
        val sets = progress.setResults().groupBy { it.slotResultId }
        for (slots in slotResults.values) {
            for (slot in slots.filter { it.movementKey == movementKey }) {
                val entries = sets[slot.id].orEmpty().map { it.toEntry() }
                val top = ProgressService.heaviest(entries)?.loadPounds ?: continue
                if (top > lastTop) lastTop = top
            }
        }
        val target = (if (lastTop > 0) lastTop else 0.0) + deltaPounds
        var bumped = false
        for (workout in dao.workouts()) {
            val day = Dates.localDate(workout.scheduledDate)
            if (workout.isCompleted || day.isBefore(weekStart) || !day.isBefore(weekEnd)) continue
            for (slot in dao.slotsFor(workout.id).filter { it.movementKey == movementKey }) {
                val next = MondayReviewService.bumpLoad(slot.prescription, target)
                val base = slot.basePrescription.ifBlank { slot.prescription }
                dao.updateSlot(
                    slot.copy(
                        prescription = next,
                        basePrescription = MondayReviewService.bumpLoad(base, target),
                    ),
                )
                bumped = true
            }
        }
        if (!bumped) {
            for (workout in dao.workouts()) {
                val day = Dates.localDate(workout.scheduledDate)
                if (!workout.canEditScale || day.isBefore(weekStart) || !day.isBefore(weekEnd)) continue
                if (dao.slotsFor(workout.id).any { it.movementKey == movementKey }) {
                    dao.updateWorkout(workout.copy(loadBias = LoadBias.HEAVIER.key))
                }
            }
        }
    }
}
