package com.sweatbuddy.app.data

import androidx.room.Room
import androidx.room.testing.MigrationTestHelper
import androidx.sqlite.db.SupportSQLiteDatabase
import androidx.sqlite.db.framework.FrameworkSQLiteOpenHelperFactory
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

@RunWith(AndroidJUnit4::class)
@Config(sdk = [35])
class MigrationTest {
    @get:Rule
    val helper = MigrationTestHelper(
        InstrumentationRegistry.getInstrumentation(),
        AppDatabase::class.java,
        emptyList(),
        FrameworkSQLiteOpenHelperFactory(),
    )

    @Test
    fun migrate1To2KeepsDataAndFillsScaleColumns() {
        helper.createDatabase(DB_NAME_1_2, 1).use { db -> insertVersion1Rows(db) }

        val db = helper.runMigrationsAndValidate(DB_NAME_1_2, 2, true, AppDatabase.MIGRATION_1_2)

        db.query(
            "SELECT methodologySource, timeBias, loadBias, baseEstimatedMinutes, fitnessLevelKey, startedAt FROM workouts WHERE id = 'w1'",
        ).use { cursor ->
            cursor.moveToFirst()
            assertEquals("settings", cursor.getString(0))
            assertEquals("planned", cursor.getString(1))
            assertEquals("prescribed", cursor.getString(2))
            assertEquals(40, cursor.getInt(3))
            assertEquals("training", cursor.getString(4))
            assertEquals(true, cursor.isNull(5))
        }
        db.query("SELECT basePrescription FROM workout_slots WHERE id = 's1'").use { cursor ->
            cursor.moveToFirst()
            assertEquals("5×5 @ RPE 7", cursor.getString(0))
        }
        db.query("SELECT score, gymId, durationSeconds, timeFit FROM session_results WHERE id = 'r1'").use { cursor ->
            cursor.moveToFirst()
            assertEquals(90, cursor.getInt(0))
            assertEquals("gym-home", cursor.getString(1))
            assertEquals(true, cursor.isNull(2))
            assertEquals(true, cursor.isNull(3))
        }
        db.query("SELECT loadText FROM slot_results WHERE id = 'sr1'").use { cursor ->
            cursor.moveToFirst()
            assertEquals("3×5 @ 185 lb", cursor.getString(0))
        }
        db.query("SELECT methodologyKey, fitnessLevelKey FROM user_settings WHERE id = 'default'").use { cursor ->
            cursor.moveToFirst()
            assertEquals("strength", cursor.getString(0))
            assertEquals("training", cursor.getString(1))
        }
        db.close()
    }

    @Test
    fun migrate2To3StartsEveryWorkoutWithNothingTaken() {
        helper.createDatabase(DB_NAME_2_3, 2).use { db ->
            db.execSQL("INSERT INTO workouts (id, title, scheduledDate, estimatedMinutes, methodologyKey, methodologySource, timeBias, loadBias, baseEstimatedMinutes, fitnessLevelKey, isCompleted, completedAt, startedAt, createdAt) VALUES ('w2', 'Upper strength', 0, 40, 'strength', 'settings', 'planned', 'prescribed', 40, 'training', 0, NULL, 500, 0)")
            db.execSQL("INSERT INTO workout_slots (id, workoutId, position, movementKey, movementName, pattern, prescription, basePrescription, notes) VALUES ('s2', 'w2', 1, 'bench_press', 'Bench press', 'press', '5×5', '5×5', '')")
        }

        val db = helper.runMigrationsAndValidate(DB_NAME_2_3, 3, true, AppDatabase.MIGRATION_2_3)

        db.query("SELECT unavailableEquipmentJson, title, startedAt FROM workouts WHERE id = 'w2'").use { cursor ->
            cursor.moveToFirst()
            assertEquals("[]", cursor.getString(0))
            assertEquals("Upper strength", cursor.getString(1))
            assertEquals(500, cursor.getInt(2))
        }
        db.query("SELECT movementKey FROM workout_slots WHERE id = 's2'").use { cursor ->
            cursor.moveToFirst()
            assertEquals("bench_press", cursor.getString(0))
        }
        db.close()
    }

    @Test
    fun migrate3To4KeepsResultsAndAddsEmptySetResults() {
        helper.createDatabase(DB_NAME, 1).use { db -> insertVersion1Rows(db) }
        helper.runMigrationsAndValidate(DB_NAME, 2, true, AppDatabase.MIGRATION_1_2).close()
        helper.runMigrationsAndValidate(DB_NAME, 3, true, AppDatabase.MIGRATION_2_3).close()

        val db = helper.runMigrationsAndValidate(DB_NAME, 4, true, AppDatabase.MIGRATION_3_4)

        db.query("SELECT movementKey, loadText, notes, plannedMovementKey, plannedPrescription FROM slot_results WHERE id = 'sr1'").use { cursor ->
            cursor.moveToFirst()
            assertEquals("back_squat", cursor.getString(0))
            assertEquals("3×5 @ 185 lb", cursor.getString(1))
            assertEquals("solid", cursor.getString(2))
            assertEquals(true, cursor.isNull(3))
            assertEquals(true, cursor.isNull(4))
        }
        db.query("SELECT COUNT(*) FROM set_results").use { cursor ->
            cursor.moveToFirst()
            assertEquals(0, cursor.getInt(0))
        }
        db.query("SELECT logDraftJson FROM workouts WHERE id = 'w1'").use { cursor ->
            cursor.moveToFirst()
            assertEquals(true, cursor.isNull(0))
        }
        db.query("SELECT effortScaleKey FROM user_settings WHERE id = 'default'").use { cursor ->
            cursor.moveToFirst()
            assertEquals("rir", cursor.getString(0))
        }
        db.execSQL("INSERT INTO set_results (id, slotResultId, setIndex, kind, reps, loadValue, loadUnit, isCompleted) VALUES ('set1', 'sr1', 0, 'reps', 5, 185.0, 'lb', 1)")
        db.query("SELECT reps, loadValue FROM set_results WHERE slotResultId = 'sr1'").use { cursor ->
            cursor.moveToFirst()
            assertEquals(5, cursor.getInt(0))
            assertEquals(185.0, cursor.getDouble(1), 0.001)
        }
        db.close()
    }

    @Test
    fun migrate4To5MarksExistingUsersOnboardedAndKeepsBuiltInWeek() {
        helper.createDatabase(DB_NAME_4_5, 1).use { db -> insertVersion1Rows(db) }
        helper.runMigrationsAndValidate(DB_NAME_4_5, 4, true, AppDatabase.MIGRATION_1_2, AppDatabase.MIGRATION_2_3, AppDatabase.MIGRATION_3_4).close()

        val db = helper.runMigrationsAndValidate(DB_NAME_4_5, 5, true, AppDatabase.MIGRATION_4_5)

        db.query("SELECT onboardingCompletedAt, trainingDaysPerWeek, defaultTimeBias, methodologyKey FROM user_settings WHERE id = 'default'").use { cursor ->
            cursor.moveToFirst()
            assertFalse(cursor.isNull(0))
            assertEquals(0, cursor.getInt(1))
            assertEquals("planned", cursor.getString(2))
            assertEquals("strength", cursor.getString(3))
        }
        db.query("SELECT loadText FROM slot_results WHERE id = 'sr1'").use { cursor ->
            cursor.moveToFirst()
            assertEquals("3×5 @ 185 lb", cursor.getString(0))
        }
        db.close()
    }

    @Test
    fun migrate5To6AddsEmptyLimitationFlagsAndKeepsSettings() {
        helper.createDatabase(DB_NAME_5_6, 1).use { db -> insertVersion1Rows(db) }
        helper.runMigrationsAndValidate(
            DB_NAME_5_6,
            5,
            true,
            AppDatabase.MIGRATION_1_2,
            AppDatabase.MIGRATION_2_3,
            AppDatabase.MIGRATION_3_4,
            AppDatabase.MIGRATION_4_5,
        ).close()

        val db = helper.runMigrationsAndValidate(DB_NAME_5_6, 6, true, AppDatabase.MIGRATION_5_6)

        db.query("SELECT limitationFlagKeys, methodologyKey FROM user_settings WHERE id = 'default'").use { cursor ->
            cursor.moveToFirst()
            assertEquals("", cursor.getString(0))
            assertEquals("strength", cursor.getString(1))
        }
        db.query("SELECT loadText FROM slot_results WHERE id = 'sr1'").use { cursor ->
            cursor.moveToFirst()
            assertEquals("3×5 @ 185 lb", cursor.getString(0))
        }
        db.close()
    }

    @Test
    fun migrate6To7AddsWarmUpColumns() {
        helper.createDatabase(DB_NAME_6_7, 1).use { db -> insertVersion1Rows(db) }
        helper.runMigrationsAndValidate(
            DB_NAME_6_7,
            6,
            true,
            AppDatabase.MIGRATION_1_2,
            AppDatabase.MIGRATION_2_3,
            AppDatabase.MIGRATION_3_4,
            AppDatabase.MIGRATION_4_5,
            AppDatabase.MIGRATION_5_6,
        ).close()

        val db = helper.runMigrationsAndValidate(DB_NAME_6_7, 7, true, AppDatabase.MIGRATION_6_7)

        db.query("SELECT warmUpJson FROM workouts WHERE id = 'w1'").use { cursor ->
            cursor.moveToFirst()
            assertTrue(cursor.isNull(0))
        }
        db.query("SELECT warmUpStatus, warmUpJson FROM session_results WHERE id = 'r1'").use { cursor ->
            cursor.moveToFirst()
            assertTrue(cursor.isNull(0))
            assertTrue(cursor.isNull(1))
        }
        db.close()
    }

    @Test
    fun migrate7To8AddsConditioningColumns() {
        helper.createDatabase(DB_NAME_7_8, 1).use { db -> insertVersion1Rows(db) }
        helper.runMigrationsAndValidate(
            DB_NAME_7_8,
            7,
            true,
            AppDatabase.MIGRATION_1_2,
            AppDatabase.MIGRATION_2_3,
            AppDatabase.MIGRATION_3_4,
            AppDatabase.MIGRATION_4_5,
            AppDatabase.MIGRATION_5_6,
            AppDatabase.MIGRATION_6_7,
        ).close()

        val db = helper.runMigrationsAndValidate(DB_NAME_7_8, 8, true, AppDatabase.MIGRATION_7_8)
        db.query("SELECT conditioningMode, conditioningScore, conditioningJson FROM session_results WHERE id = 'r1'").use { cursor ->
            cursor.moveToFirst()
            assertTrue(cursor.isNull(0))
            assertTrue(cursor.isNull(1))
            assertTrue(cursor.isNull(2))
        }
        db.close()
    }

    @Test
    fun migrate8To9AddsScalingPresetMemory() {
        helper.createDatabase(DB_NAME_8_9, 1).use { db -> insertVersion1Rows(db) }
        helper.runMigrationsAndValidate(
            DB_NAME_8_9,
            8,
            true,
            AppDatabase.MIGRATION_1_2,
            AppDatabase.MIGRATION_2_3,
            AppDatabase.MIGRATION_3_4,
            AppDatabase.MIGRATION_4_5,
            AppDatabase.MIGRATION_5_6,
            AppDatabase.MIGRATION_6_7,
            AppDatabase.MIGRATION_7_8,
        ).close()

        val db = helper.runMigrationsAndValidate(DB_NAME_8_9, 9, true, AppDatabase.MIGRATION_8_9)
        db.query("SELECT scalingPresetByGym FROM user_settings WHERE id = 'default'").use { cursor ->
            cursor.moveToFirst()
            assertEquals("", cursor.getString(0))
        }
        db.close()
    }

    @Test
    fun migrate9To10AddsTimerCueDefaults() {
        helper.createDatabase(DB_NAME_9_10, 1).use { db -> insertVersion1Rows(db) }
        helper.runMigrationsAndValidate(
            DB_NAME_9_10,
            9,
            true,
            AppDatabase.MIGRATION_1_2,
            AppDatabase.MIGRATION_2_3,
            AppDatabase.MIGRATION_3_4,
            AppDatabase.MIGRATION_4_5,
            AppDatabase.MIGRATION_5_6,
            AppDatabase.MIGRATION_6_7,
            AppDatabase.MIGRATION_7_8,
            AppDatabase.MIGRATION_8_9,
        ).close()

        val db = helper.runMigrationsAndValidate(DB_NAME_9_10, 10, true, AppDatabase.MIGRATION_9_10)
        db.query(
            "SELECT timerCountdownEnabled, timerCountdownSeconds, timerBeepsEnabled, timerVoiceEnabled, timerRespectSilentSwitch FROM user_settings WHERE id = 'default'",
        ).use { cursor ->
            cursor.moveToFirst()
            assertEquals(1, cursor.getInt(0))
            assertEquals(10, cursor.getInt(1))
            assertEquals(1, cursor.getInt(2))
            assertEquals(1, cursor.getInt(3))
            assertEquals(0, cursor.getInt(4))
        }
        db.close()
    }

    @Test
    fun version1DatabaseOpensOnLatestThroughAllMigrations() {
        helper.createDatabase(LATEST_DB_NAME, 1).use { db -> insertVersion1Rows(db) }

        val database = Room.databaseBuilder(
            ApplicationProvider.getApplicationContext(),
            AppDatabase::class.java,
            LATEST_DB_NAME,
        )
            .addMigrations(*AppDatabase.ALL_MIGRATIONS)
            .allowMainThreadQueries()
            .build()
        try {
            val dao = database.dao()
            runBlocking {
                val workout = dao.workout("w1")
                assertEquals("Lower strength", workout?.title)
                assertEquals(40, workout?.baseEstimatedMinutes)
                assertNull(workout?.startedAt)
                assertEquals(emptyList<String>(), workout?.unavailableEquipmentKeys)
                assertEquals(listOf("3×5 @ 185 lb"), dao.slotResultsFor("r1").map { it.loadText })
                assertEquals("gym-home", dao.result("r1")?.gymId)
                assertEquals("Home Garage", dao.gyms().single().name)
                assertTrue("Existing users skip onboarding", dao.settings()!!.hasCompletedOnboarding)
                assertEquals("rir", dao.settings()?.effortScaleKey)
                assertEquals("", dao.settings()?.limitationFlagKeys)
                assertEquals("", dao.settings()?.scalingPresetByGym)
                assertNull(dao.slotResultsFor("r1").single().plannedMovementKey)
                assertEquals(emptyList<SetResultEntity>(), database.setLogDao().setsFor("sr1"))
                assertNull(database.setLogDao().draft("w1"))
            }
        } finally {
            database.close()
        }
    }

    private fun insertVersion1Rows(db: SupportSQLiteDatabase) {
        db.execSQL("INSERT INTO user_settings (id, methodologyKey, activeGymId, healthSyncEnabled, updatedAt) VALUES ('default', 'strength', 'gym-home', 0, 0)")
        db.execSQL("INSERT INTO gyms (id, name, templateKey, isDefault, createdAt, updatedAt) VALUES ('gym-home', 'Home Garage', 'full_garage_gym', 1, 0, 0)")
        db.execSQL("INSERT INTO workouts (id, title, scheduledDate, estimatedMinutes, methodologyKey, isCompleted, completedAt, createdAt) VALUES ('w1', 'Lower strength', 0, 40, 'strength', 1, 1000, 0)")
        db.execSQL("INSERT INTO workout_slots (id, workoutId, position, movementKey, movementName, pattern, prescription, notes) VALUES ('s1', 'w1', 1, 'back_squat', 'Back squat', 'squat', '5×5 @ RPE 7', '')")
        db.execSQL("INSERT INTO session_results (id, workoutId, score, loggedAt, notes, gymId, healthConnectRecordId) VALUES ('r1', 'w1', 90, 2000, '', 'gym-home', NULL)")
        db.execSQL("INSERT INTO slot_results (id, sessionResultId, position, movementKey, movementName, pattern, loadText, notes) VALUES ('sr1', 'r1', 1, 'back_squat', 'Back squat', 'squat', '3×5 @ 185 lb', 'solid')")
    }

    private companion object {
        const val DB_NAME_1_2 = "migration-1-2-test.db"
        const val DB_NAME = "migration-test.db"
        const val DB_NAME_2_3 = "migration-2-3-test.db"
        const val DB_NAME_4_5 = "migration-4-5-test.db"
        const val DB_NAME_5_6 = "migration-5-6-test.db"
        const val DB_NAME_6_7 = "migration-6-7-test.db"
        const val DB_NAME_7_8 = "migration-7-8-test.db"
        const val DB_NAME_8_9 = "migration-8-9-test.db"
        const val DB_NAME_9_10 = "migration-9-10-test.db"
        const val LATEST_DB_NAME = "migration-latest-test.db"
    }
}
