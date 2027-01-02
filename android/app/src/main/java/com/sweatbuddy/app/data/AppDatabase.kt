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
import androidx.room.Upsert
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase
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

    @Update
    suspend fun updateSlot(row: WorkoutSlotEntity)

    @Query("DELETE FROM workout_slots WHERE workoutId = :workoutId")
    suspend fun deleteSlots(workoutId: String)

    @Query("SELECT * FROM session_results")
    fun observeResults(): Flow<List<SessionResultEntity>>

    @Query("SELECT * FROM session_results")
    suspend fun results(): List<SessionResultEntity>

    @Query("SELECT * FROM session_results WHERE id = :id LIMIT 1")
    suspend fun result(id: String): SessionResultEntity?

    // Upsert updates in place. REPLACE would delete and reinsert, cascading away slot and set rows.
    @Upsert
    suspend fun upsertResult(result: SessionResultEntity)

    @Update
    suspend fun updateResult(result: SessionResultEntity)

    @Query("SELECT * FROM slot_results")
    suspend fun slotResults(): List<SlotResultEntity>

    @Query("SELECT * FROM slot_results WHERE sessionResultId = :resultId ORDER BY position")
    suspend fun slotResultsFor(resultId: String): List<SlotResultEntity>

    @Upsert
    suspend fun upsertSlotResults(rows: List<SlotResultEntity>)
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
        SetResultEntity::class,
        GymEntity::class,
        GymEquipmentEntity::class,
        SubstitutionEntity::class,
    ],
    version = 10,
    exportSchema = true,
)
abstract class AppDatabase : RoomDatabase() {
    abstract fun dao(): TrainingDao
    abstract fun setLogDao(): SetLogDao
    abstract fun progressDao(): ProgressDao

    companion object {
        val MIGRATION_1_2 = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE user_settings ADD COLUMN fitnessLevelKey TEXT NOT NULL DEFAULT 'training'")
                db.execSQL("ALTER TABLE workouts ADD COLUMN methodologySource TEXT NOT NULL DEFAULT 'settings'")
                db.execSQL("ALTER TABLE workouts ADD COLUMN timeBias TEXT NOT NULL DEFAULT 'planned'")
                db.execSQL("ALTER TABLE workouts ADD COLUMN loadBias TEXT NOT NULL DEFAULT 'prescribed'")
                db.execSQL("ALTER TABLE workouts ADD COLUMN baseEstimatedMinutes INTEGER NOT NULL DEFAULT 0")
                db.execSQL("ALTER TABLE workouts ADD COLUMN fitnessLevelKey TEXT NOT NULL DEFAULT 'training'")
                db.execSQL("ALTER TABLE workouts ADD COLUMN startedAt INTEGER")
                db.execSQL("ALTER TABLE workout_slots ADD COLUMN basePrescription TEXT NOT NULL DEFAULT ''")
                db.execSQL("ALTER TABLE session_results ADD COLUMN startedAt INTEGER")
                db.execSQL("ALTER TABLE session_results ADD COLUMN endedAt INTEGER")
                db.execSQL("ALTER TABLE session_results ADD COLUMN durationSeconds INTEGER")
                db.execSQL("ALTER TABLE session_results ADD COLUMN timeDomain TEXT")
                db.execSQL("ALTER TABLE session_results ADD COLUMN plannedMinutes INTEGER")
                db.execSQL("ALTER TABLE session_results ADD COLUMN timeBias TEXT")
                db.execSQL("ALTER TABLE session_results ADD COLUMN loadBias TEXT")
                db.execSQL("ALTER TABLE session_results ADD COLUMN fitnessLevelKey TEXT")
                db.execSQL("ALTER TABLE session_results ADD COLUMN methodologyKey TEXT")
                db.execSQL("ALTER TABLE session_results ADD COLUMN timeFit TEXT")
                db.execSQL("ALTER TABLE session_results ADD COLUMN loadFit TEXT")
                db.execSQL("UPDATE workouts SET baseEstimatedMinutes = estimatedMinutes WHERE baseEstimatedMinutes = 0")
                db.execSQL("UPDATE workout_slots SET basePrescription = prescription WHERE basePrescription = ''")
            }
        }

        /** Session-only Equipment taken / Busy gym overlay. Existing workouts start with nothing taken. */
        val MIGRATION_2_3 = object : Migration(2, 3) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE workouts ADD COLUMN unavailableEquipmentJson TEXT NOT NULL DEFAULT '[]'")
            }
        }

        /** Set-level logging: `set_results`, planned movement on slot results, log drafts, effort scale. */
        val MIGRATION_3_4 = object : Migration(3, 4) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL(
                    "CREATE TABLE IF NOT EXISTS `set_results` (`id` TEXT NOT NULL, `slotResultId` TEXT NOT NULL, " +
                        "`setIndex` INTEGER NOT NULL, `kind` TEXT NOT NULL, `reps` INTEGER, `loadValue` REAL, " +
                        "`loadUnit` TEXT NOT NULL, `durationSeconds` INTEGER, `distanceMeters` REAL, `rpe` REAL, " +
                        "`isCompleted` INTEGER NOT NULL, PRIMARY KEY(`id`), FOREIGN KEY(`slotResultId`) " +
                        "REFERENCES `slot_results`(`id`) ON UPDATE NO ACTION ON DELETE CASCADE )",
                )
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_set_results_slotResultId` ON `set_results` (`slotResultId`)")
                db.execSQL("ALTER TABLE slot_results ADD COLUMN plannedMovementKey TEXT")
                db.execSQL("ALTER TABLE slot_results ADD COLUMN plannedPrescription TEXT")
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_slot_results_movementKey` ON `slot_results` (`movementKey`)")
                db.execSQL("ALTER TABLE workouts ADD COLUMN logDraftJson TEXT")
                db.execSQL("ALTER TABLE user_settings ADD COLUMN effortScaleKey TEXT NOT NULL DEFAULT 'rir'")
            }
        }

        /** First-run onboarding. Existing installs already have gyms and a week, so they are marked complete. */
        val MIGRATION_4_5 = object : Migration(4, 5) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE user_settings ADD COLUMN onboardingCompletedAt INTEGER")
                db.execSQL("ALTER TABLE user_settings ADD COLUMN trainingDaysPerWeek INTEGER NOT NULL DEFAULT 0")
                db.execSQL("ALTER TABLE user_settings ADD COLUMN defaultTimeBias TEXT NOT NULL DEFAULT 'planned'")
                db.execSQL("UPDATE user_settings SET onboardingCompletedAt = ${System.currentTimeMillis()}")
            }
        }

        /** Limitation flags on the user profile. Existing installs start with none. */
        val MIGRATION_5_6 = object : Migration(5, 6) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE user_settings ADD COLUMN limitationFlagKeys TEXT NOT NULL DEFAULT ''")
            }
        }

        /** Warm-up check-off on the workout, copied onto the session result. */
        val MIGRATION_6_7 = object : Migration(6, 7) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE workouts ADD COLUMN warmUpJson TEXT")
                db.execSQL("ALTER TABLE session_results ADD COLUMN warmUpStatus TEXT")
                db.execSQL("ALTER TABLE session_results ADD COLUMN warmUpJson TEXT")
            }
        }

        /** Conditioning timer score on the session result. */
        val MIGRATION_7_8 = object : Migration(7, 8) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE session_results ADD COLUMN conditioningMode TEXT")
                db.execSQL("ALTER TABLE session_results ADD COLUMN conditioningScore TEXT")
                db.execSQL("ALTER TABLE session_results ADD COLUMN conditioningJson TEXT")
            }
        }

        /** Last-used Today scaling preset per gym. Existing installs start with Rx. */
        val MIGRATION_8_9 = object : Migration(8, 9) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE user_settings ADD COLUMN scalingPresetByGym TEXT NOT NULL DEFAULT ''")
            }
        }

        /** Timer cue settings. Existing installs get the approved defaults. */
        val MIGRATION_9_10 = object : Migration(9, 10) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE user_settings ADD COLUMN timerCountdownEnabled INTEGER NOT NULL DEFAULT 1")
                db.execSQL("ALTER TABLE user_settings ADD COLUMN timerCountdownSeconds INTEGER NOT NULL DEFAULT 10")
                db.execSQL("ALTER TABLE user_settings ADD COLUMN timerBeepsEnabled INTEGER NOT NULL DEFAULT 1")
                db.execSQL("ALTER TABLE user_settings ADD COLUMN timerVoiceEnabled INTEGER NOT NULL DEFAULT 1")
                db.execSQL("ALTER TABLE user_settings ADD COLUMN timerVoiceRate REAL NOT NULL DEFAULT 1.0")
                db.execSQL("ALTER TABLE user_settings ADD COLUMN timerRespectSilentSwitch INTEGER NOT NULL DEFAULT 0")
            }
        }

        /** Every migration in order. Each schema change appends one entry and commits its exported schema JSON. */
        val ALL_MIGRATIONS: Array<Migration> = arrayOf(MIGRATION_1_2, MIGRATION_2_3, MIGRATION_3_4, MIGRATION_4_5, MIGRATION_5_6, MIGRATION_6_7, MIGRATION_7_8, MIGRATION_8_9, MIGRATION_9_10)

        fun create(context: Context): AppDatabase =
            Room.databaseBuilder(context, AppDatabase::class.java, "sweat-buddy.db")
                .addMigrations(*ALL_MIGRATIONS)
                .build()
    }
}
