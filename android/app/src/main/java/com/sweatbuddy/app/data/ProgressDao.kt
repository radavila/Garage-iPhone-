package com.sweatbuddy.app.data

import androidx.room.Dao
import androidx.room.Query
import kotlinx.coroutines.flow.Flow

/** Read-only queries for the Progress tab. */
@Dao
interface ProgressDao {
    @Query("SELECT * FROM session_results ORDER BY loggedAt DESC")
    fun observeResults(): Flow<List<SessionResultEntity>>

    @Query("SELECT * FROM session_results ORDER BY loggedAt DESC")
    suspend fun results(): List<SessionResultEntity>

    @Query("SELECT * FROM slot_results")
    suspend fun slotResults(): List<SlotResultEntity>

    @Query("SELECT * FROM set_results ORDER BY setIndex")
    suspend fun setResults(): List<SetResultEntity>

    @Query("SELECT * FROM workouts")
    suspend fun workouts(): List<WorkoutEntity>

    @Query("SELECT * FROM gyms")
    suspend fun gyms(): List<GymEntity>

    @Query("SELECT * FROM movements")
    suspend fun movements(): List<MovementEntity>

    @Query("SELECT * FROM user_settings WHERE id = 'default' LIMIT 1")
    suspend fun settings(): UserSettingsEntity?
}
