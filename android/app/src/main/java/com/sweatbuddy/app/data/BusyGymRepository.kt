package com.sweatbuddy.app.data

import com.sweatbuddy.app.domain.SessionOverlay

/** Writes the session-only taken-equipment overlay onto a workout. The gym is never changed. */
class BusyGymRepository(db: AppDatabase) {
    private val dao = db.dao()

    suspend fun setUnavailable(workoutId: String, keys: Iterable<String>, gymKeys: Set<String>) {
        val workout = dao.workout(workoutId) ?: return
        if (!workout.canSwapEquipment) return
        val normalized = SessionOverlay.normalized(keys, gymKeys)
        if (normalized == workout.unavailableEquipmentKeys) return
        dao.updateWorkout(workout.copy(unavailableEquipmentJson = WorkoutEntity.encodeKeys(normalized)))
    }

    /** Marks or frees only the listed keys and keeps the rest of the overlay as it is. */
    suspend fun update(workoutId: String, keys: List<String>, taken: Set<String>, gymKeys: Set<String>) {
        val workout = dao.workout(workoutId) ?: return
        val next = workout.unavailableEquipmentKeys.toMutableSet()
        keys.forEach { key -> if (key in taken) next += key else next -= key }
        setUnavailable(workoutId, next, gymKeys)
    }
}
