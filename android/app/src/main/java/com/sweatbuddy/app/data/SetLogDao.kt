package com.sweatbuddy.app.data

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query

@Dao
interface SetLogDao {
    @Insert(onConflict = OnConflictStrategy.ABORT)
    suspend fun insertSets(rows: List<SetResultEntity>)

    @Query("SELECT * FROM set_results WHERE slotResultId = :slotResultId ORDER BY setIndex")
    suspend fun setsFor(slotResultId: String): List<SetResultEntity>

    @Query("SELECT * FROM set_results WHERE slotResultId IN (:slotResultIds) ORDER BY setIndex")
    suspend fun setsFor(slotResultIds: List<String>): List<SetResultEntity>

    @Query("SELECT * FROM slot_results WHERE movementKey IN (:movementKeys)")
    suspend fun slotResultsForMovements(movementKeys: List<String>): List<SlotResultEntity>

    @Query("SELECT logDraftJson FROM workouts WHERE id = :workoutId LIMIT 1")
    suspend fun draft(workoutId: String): String?

    /** Never writes onto a completed workout, so a late autosave cannot bring back a cleared draft. */
    @Query("UPDATE workouts SET logDraftJson = :json WHERE id = :workoutId AND isCompleted = 0")
    suspend fun saveDraft(workoutId: String, json: String?)

    @Query("UPDATE user_settings SET effortScaleKey = :key, updatedAt = :updatedAt WHERE id = 'default'")
    suspend fun setEffortScale(key: String, updatedAt: Long)
}
