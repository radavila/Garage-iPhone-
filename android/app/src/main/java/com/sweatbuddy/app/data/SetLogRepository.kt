package com.sweatbuddy.app.data

import com.sweatbuddy.app.domain.AdaptedSlot
import com.sweatbuddy.app.domain.EffortScale
import com.sweatbuddy.app.domain.EquipmentAttributeDefaults
import com.sweatbuddy.app.domain.EquipmentAttributeKind
import com.sweatbuddy.app.domain.EquipmentAttributeUnit
import com.sweatbuddy.app.domain.GymInventoryProfile
import com.sweatbuddy.app.domain.LastTimeHint
import com.sweatbuddy.app.domain.LastTimeService
import com.sweatbuddy.app.domain.LoggedSlotSnapshot
import com.sweatbuddy.app.domain.PlateInventory
import com.sweatbuddy.app.domain.PrescriptionParser
import com.sweatbuddy.app.domain.SetEntry
import com.sweatbuddy.app.domain.SetSummaryFormatter
import com.sweatbuddy.app.domain.WeightUnit
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * One Log card. [movementKey] is the movement Today rendered for the active gym; the plan's original stays in
 * [plannedMovementKey].
 */
@Serializable
data class SlotLogDraft(
    val id: String,
    val position: Int,
    val movementKey: String,
    val movementName: String,
    val pattern: String,
    val plannedMovementKey: String,
    val plannedPrescription: String,
    val adaptedLabel: String? = null,
    val loadUnit: String = WeightUnit.LB.raw,
    val notes: String = "",
    val sets: List<SetEntry> = emptyList(),
) {
    val summary: String get() = SetSummaryFormatter.summary(sets)
}

/** Autosaved Log state, stored as JSON in `workouts.logDraftJson`. Guided sessions reuse the same draft. */
@Serializable
data class LogDraft(
    val version: Int = 1,
    val scoreText: String = "",
    val slots: List<SlotLogDraft> = emptyList(),
    /** Guided session position; null until **Start session**. Older drafts decode without it. */
    val guided: GuidedProgress? = null,
    /** Conditioning timer. Older drafts decode without it. */
    val conditioning: com.sweatbuddy.app.domain.ConditioningRun? = null,
) {
    fun encode(): String = json.encodeToString(serializer(), this)

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        fun decode(text: String?): LogDraft? {
            if (text.isNullOrBlank()) return null
            return try {
                json.decodeFromString(serializer(), text)
            } catch (_: Exception) {
                null
            }
        }
    }
}

data class LogSession(
    val workoutId: String,
    val draft: LogDraft,
    val hints: Map<Int, LastTimeHint>,
    val effortScale: EffortScale,
    /** Plate math inventory per barbell movement: the active gym minus this session's taken gear. */
    val plateProfiles: Map<String, GymInventoryProfile> = emptyMap(),
)

object LogDraftBuilder {
    fun freshSlots(
        workout: WorkoutSnapshot,
        adapted: List<AdaptedSlot>,
        profile: GymInventoryProfile?,
        movements: List<MovementEntity>,
    ): List<SlotLogDraft> {
        val byKey = movements.associateBy { it.key }
        return workout.orderedSlots.map { slot ->
            val render = adapted.firstOrNull { it.position == slot.position }
            val movementKey = render?.renderedMovementKey ?: slot.movementKey
            val prescription = render?.prescription ?: slot.prescription
            val unit = defaultUnit(byKey[movementKey]?.equipmentList().orEmpty(), profile)
            SlotLogDraft(
                id = slot.id,
                position = slot.position,
                movementKey = movementKey,
                movementName = render?.renderedMovementName ?: slot.movementName,
                pattern = render?.pattern ?: slot.pattern,
                plannedMovementKey = slot.movementKey,
                plannedPrescription = prescription,
                adaptedLabel = render?.adaptedLabel,
                loadUnit = unit.raw,
                sets = PrescriptionParser.plannedSets(prescription, unit),
            )
        }
    }

    /**
     * Keeps each saved card whose performed movement still matches the render. A card whose movement changed
     * (Equipment taken, Busy gym, or a gym switch) restarts with the new movement's planned sets, because sets
     * are never moved to a different movement.
     */
    fun reconcile(saved: LogDraft?, fresh: List<SlotLogDraft>): LogDraft {
        if (saved == null) return LogDraft(slots = fresh)
        val byId = saved.slots.associateBy { it.id }
        val slots = fresh.map { card ->
            val kept = byId[card.id]
            if (kept != null && kept.movementKey == card.movementKey) kept else card
        }
        return saved.copy(slots = slots)
    }

    /** The movement's own weighted gear, then the gym's plates or free weights, then lb. */
    fun defaultUnit(requiredEquipmentKeys: List<String>, profile: GymInventoryProfile?): WeightUnit {
        if (profile == null) return WeightUnit.LB
        // The bar's own unit does not decide the load unit; the plates do.
        val weighted = requiredEquipmentKeys.filter {
            it != EquipmentAttributeDefaults.BARBELL_KEY && EquipmentAttributeDefaults.kind(it) == EquipmentAttributeKind.WEIGHT_SET
        }
        val fallbacks = listOf("plates", "bumper_plates", "dumbbells", "kettlebells")
        for (key in weighted + fallbacks) {
            if (!profile.enabledKeys.contains(key)) continue
            when (profile.unit(key)) {
                EquipmentAttributeUnit.KG -> return WeightUnit.KG
                EquipmentAttributeUnit.LB -> return WeightUnit.LB
                else -> continue
            }
        }
        return WeightUnit.LB
    }
}

/** Log drafts, last-time hints, and the effort setting. Writes set rows only through `TrainingRepository.completeSession`. */
class SetLogRepository(
    db: AppDatabase,
    private val training: TrainingRepository,
) {
    private val dao = db.setLogDao()
    private val trainingDao = db.dao()

    suspend fun openSession(workoutId: String): LogSession? {
        val workout = training.workoutSnapshot(workoutId) ?: return null
        val today = training.todayState()
        val adapted = if (today.workout?.workout?.id == workoutId) today.adaptedSlots else emptyList()
        val fresh = LogDraftBuilder.freshSlots(workout, adapted, today.activeGym?.profile(), today.movements)
        val draft = LogDraftBuilder.reconcile(LogDraft.decode(dao.draft(workoutId)), fresh)
        val sessionProfile = today.activeGym?.profile()?.excluding(workout.workout.unavailableEquipmentKeys)
        val equipmentByMovement = today.movements.associate { it.key to it.equipmentList() }
        return LogSession(
            workoutId = workoutId,
            draft = draft,
            hints = lastTimeHints(workoutId, draft.slots, today.activeGym?.gym?.id),
            effortScale = today.settings.effortScale,
            plateProfiles = draft.slots.mapNotNull { slot ->
                PlateInventory.slotProfile(equipmentByMovement[slot.movementKey].orEmpty(), sessionProfile)
                    ?.let { slot.movementKey to it }
            }.toMap(),
        )
    }

    /** After a swap, rewrites a saved draft so swapped slots lose sets logged for the old movement. */
    suspend fun reconcileSavedDraft(workoutId: String) {
        if (dao.draft(workoutId) == null) return
        val session = openSession(workoutId) ?: return
        saveDraft(workoutId, session.draft)
    }

    /** The saved draft as is, without reconciling it against today's render. */
    suspend fun savedDraft(workoutId: String): LogDraft? = LogDraft.decode(dao.draft(workoutId))

    suspend fun saveDraft(workoutId: String, draft: LogDraft) {
        dao.saveDraft(workoutId, draft.encode())
    }

    suspend fun lastTimeHints(workoutId: String, slots: List<SlotLogDraft>, activeGymId: String?): Map<Int, LastTimeHint> {
        val keys = slots.map { it.movementKey }.distinct()
        if (keys.isEmpty()) return emptyMap()
        val rows = dao.slotResultsForMovements(keys)
        if (rows.isEmpty()) return emptyMap()
        val results = trainingDao.results().associateBy { it.id }
        val sets = dao.setsFor(rows.map { it.id }).groupBy { it.slotResultId }
        val history = rows.mapNotNull { row ->
            val result = results[row.sessionResultId] ?: return@mapNotNull null
            LoggedSlotSnapshot(
                resultId = result.id,
                workoutId = result.workoutId,
                movementKey = row.movementKey,
                loggedAt = result.loggedAt,
                gymId = result.gymId,
                sets = sets[row.id].orEmpty().map { it.toEntry() },
                loadText = row.loadText,
            )
        }
        val gymNames = trainingDao.gyms().associate { it.id to it.name }
        return slots.mapNotNull { slot ->
            LastTimeService.hint(slot.movementKey, history, activeGymId, gymNames, excludingWorkoutId = workoutId)
                ?.let { slot.position to it }
        }.toMap()
    }

    suspend fun setEffortScale(scale: EffortScale) {
        dao.setEffortScale(scale.key, System.currentTimeMillis())
    }
}
