package com.sweatbuddy.app.data

import android.content.Context
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.Update
import kotlinx.coroutines.flow.Flow

@Dao
interface TrainingDao {
    @Query("SELECT * FROM user_settings WHERE id = 'default' LIMIT 1")
    fun observeSettings(): Flow<UserSettingsEntity?>

    @Query("SELECT * FROM user_settings WHERE id = 'default' LIMIT 1")
    suspend fun settings(): UserSettingsEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertSettings(row: UserSettingsEntity)

    @Query("SELECT * FROM equipment_catalog ORDER BY sortOrder")
    suspend fun catalog(): List<EquipmentCatalogEntity>

    @Query("SELECT * FROM equipment_catalog ORDER BY sortOrder")
    fun observeCatalog(): Flow<List<EquipmentCatalogEntity>>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertCatalog(rows: List<EquipmentCatalogEntity>)

    @Query("SELECT * FROM movements ORDER BY sortOrder")
    suspend fun movements(): List<MovementEntity>

    @Query("SELECT * FROM movements ORDER BY sortOrder")
    fun observeMovements(): Flow<List<MovementEntity>>

    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun insertMovements(rows: List<MovementEntity>)

    @Query("SELECT * FROM substitutions")
    suspend fun substitutions(): List<SubstitutionEntity>

    @Query("SELECT * FROM substitutions")
    fun observeSubstitutions(): Flow<List<SubstitutionEntity>>

    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun insertSubstitutions(rows: List<SubstitutionEntity>)

    @Query("SELECT * FROM gyms")
    suspend fun gyms(): List<GymEntity>

    @Query("SELECT * FROM gyms")
    fun observeGyms(): Flow<List<GymEntity>>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertGym(gym: GymEntity)

    @Update
    suspend fun updateGym(gym: GymEntity)

    @Query("DELETE FROM gyms WHERE id = :id")
    suspend fun deleteGym(id: String)

    @Query("SELECT * FROM gym_equipment WHERE gymId = :gymId")
    suspend fun equipmentForGym(gymId: String): List<GymEquipmentEntity>

    @Query("SELECT * FROM gym_equipment")
    fun observeGymEquipment(): Flow<List<GymEquipmentEntity>>

    @Query("SELECT * FROM gym_equipment")
    suspend fun allGymEquipment(): List<GymEquipmentEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertGymEquipment(rows: List<GymEquipmentEntity>)

    @Update
    suspend fun updateGymEquipment(row: GymEquipmentEntity)

    @Query("DELETE FROM gym_equipment WHERE gymId = :gymId")
    suspend fun deleteEquipmentForGym(gymId: String)

    @Query("SELECT * FROM workouts")
    suspend fun workouts(): List<WorkoutEntity>

    @Query("SELECT * FROM workouts")
    fun observeWorkouts(): Flow<List<WorkoutEntity>>

    @Query("SELECT * FROM workouts WHERE scheduledDate >= :start AND scheduledDate < :end LIMIT 1")
    suspend fun workoutOn(start: Long, end: Long): WorkoutEntity?

    @Query("SELECT * FROM workouts WHERE id = :id LIMIT 1")
    suspend fun workout(id: String): WorkoutEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertWorkout(workout: WorkoutEntity)

    @Update
    suspend fun updateWorkout(workout: WorkoutEntity)

    @Query("DELETE FROM workouts WHERE id = :id")
    suspend fun deleteWorkout(id: String)

    @Query("SELECT * FROM workout_slots")
    fun observeSlots(): Flow<List<WorkoutSlotEntity>>

    @Query("SELECT * FROM workout_slots WHERE workoutId = :workoutId ORDER BY position")
    suspend fun slotsFor(workoutId: String): List<WorkoutSlotEntity>

    @Query("SELECT * FROM workout_slots")
    suspend fun allSlots(): List<WorkoutSlotEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertSlots(rows: List<WorkoutSlotEntity>)

    @Query("DELETE FROM workout_slots WHERE workoutId = :workoutId")
    suspend fun deleteSlots(workoutId: String)

    @Query("SELECT * FROM session_results")
    fun observeResults(): Flow<List<SessionResultEntity>>

    @Query("SELECT * FROM session_results")
    suspend fun results(): List<SessionResultEntity>

    @Query("SELECT * FROM session_results WHERE id = :id LIMIT 1")
    suspend fun result(id: String): SessionResultEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertResult(result: SessionResultEntity)

    @Update
    suspend fun updateResult(result: SessionResultEntity)

    @Query("SELECT * FROM slot_results")
    suspend fun slotResults(): List<SlotResultEntity>

    @Query("SELECT * FROM slot_results WHERE sessionResultId = :resultId ORDER BY position")
    suspend fun slotResultsFor(resultId: String): List<SlotResultEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertSlotResults(rows: List<SlotResultEntity>)
}

@Database(
    entities = [
        EquipmentCatalogEntity::class,
        MovementEntity::class,
        UserSettingsEntity::class,
        WorkoutEntity::class,
        WorkoutSlotEntity::class,
        SessionResultEntity::class,
        SlotResultEntity::class,
        GymEntity::class,
        GymEquipmentEntity::class,
        SubstitutionEntity::class,
    ],
    version = 1,
    exportSchema = false,
)
abstract class AppDatabase : RoomDatabase() {
    abstract fun dao(): TrainingDao

    companion object {
        fun create(context: Context): AppDatabase =
            Room.databaseBuilder(context, AppDatabase::class.java, "sweat-buddy.db")
                .fallbackToDestructiveMigration()
                .build()
    }
}
