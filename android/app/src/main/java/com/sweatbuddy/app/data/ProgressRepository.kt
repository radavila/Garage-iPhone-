package com.sweatbuddy.app.data

import com.sweatbuddy.app.domain.EffortScale
import com.sweatbuddy.app.domain.ProgressPlannedDay
import com.sweatbuddy.app.domain.ProgressSession
import com.sweatbuddy.app.domain.ProgressSlot
import kotlinx.coroutines.flow.Flow

/** Everything the Progress tab reads, copied into value snapshots for `ProgressService`. */
data class ProgressSnapshot(
    val sessions: List<ProgressSession>,
    val planned: List<ProgressPlannedDay>,
    val gymNames: Map<String, String>,
    val barbellKeys: Set<String>,
    val effortScale: EffortScale,
)

class ProgressRepository(db: AppDatabase) {
    private val dao = db.progressDao()

    /** Emits whenever a session result is saved, so Progress refreshes after each log. */
    fun observeResults(): Flow<List<SessionResultEntity>> = dao.observeResults()

    suspend fun latestResults(): List<SessionResultEntity> = dao.results()

    suspend fun snapshot(results: List<SessionResultEntity>): ProgressSnapshot {
        val slots = dao.slotResults().groupBy { it.sessionResultId }
        val sets = dao.setResults().groupBy { it.slotResultId }
        val workouts = dao.workouts()
        val movements = dao.movements()
        val titles = workouts.associate { it.id to it.title }
        val movementNames = movements.associate { it.key to it.name }

        val sessions = results.map { result ->
            ProgressSession(
                id = result.id,
                workoutId = result.workoutId,
                title = titles[result.workoutId] ?: "Session",
                loggedAt = result.loggedAt,
                gymId = result.gymId?.takeIf { it.isNotBlank() },
                durationSeconds = result.durationSeconds,
                score = result.score,
                notes = result.notes,
                scalingLine = if (result.timeFit != null || result.loadFit != null) result.scalingLine else null,
                warmUpStatus = result.warmUpStatus,
                warmUpJson = result.warmUpJson,
                conditioningMode = result.conditioningMode,
                conditioningScore = result.conditioningScore,
                slots = slots[result.id].orEmpty().sortedBy { it.position }.map { slot ->
                    ProgressSlot(
                        id = slot.id,
                        position = slot.position,
                        movementKey = slot.movementKey,
                        movementName = slot.movementName,
                        pattern = slot.pattern,
                        plannedMovementKey = slot.plannedMovementKey,
                        plannedMovementName = slot.plannedMovementKey?.let { movementNames[it] },
                        loadText = slot.loadText,
                        notes = slot.notes,
                        sets = sets[slot.id].orEmpty().sortedBy { it.setIndex }.map { it.toEntry() },
                    )
                },
            )
        }
        return ProgressSnapshot(
            sessions = sessions,
            planned = workouts.map { ProgressPlannedDay(it.scheduledDate, it.isRestDay, it.isCompleted) },
            gymNames = dao.gyms().associate { it.id to it.name },
            barbellKeys = movements.filter { "barbell" in it.equipmentList() }.map { it.key }.toSet(),
            effortScale = dao.settings()?.effortScale ?: EffortScale.DEFAULT,
        )
    }
}
