package com.sweatbuddy.app.data

import android.content.Context
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.sweatbuddy.app.domain.ProgressFilter
import com.sweatbuddy.app.domain.ProgressGymFilter
import com.sweatbuddy.app.domain.ProgressRange
import com.sweatbuddy.app.domain.ProgressService
import com.sweatbuddy.app.domain.SetEntry
import com.sweatbuddy.app.health.HealthConnectService
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import java.time.ZoneId

@RunWith(AndroidJUnit4::class)
@Config(sdk = [35])
class ProgressRepositoryTest {
    private lateinit var db: AppDatabase
    private lateinit var training: TrainingRepository
    private lateinit var progress: ProgressRepository

    @Before
    fun setUp() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        db = Room.inMemoryDatabaseBuilder(context, AppDatabase::class.java).allowMainThreadQueries().build()
        training = TrainingRepository(db, HealthConnectService(context))
        progress = ProgressRepository(db)
    }

    @After
    fun tearDown() {
        db.close()
    }

    @Test
    fun snapshotReadsSetRowsLegacyTextAndGoneGyms() = runBlocking {
        training.seedIfNeeded()
        training.skipOnboarding()
        val dao = db.dao()
        val home = dao.gyms().first { it.name == "Home Garage" }
        val day = 86_400_000L
        val now = System.currentTimeMillis()

        dao.upsertResult(SessionResultEntity(id = "r1", workoutId = "w-missing", score = 0, loggedAt = now - day, gymId = home.id))
        dao.upsertSlotResults(listOf(
            SlotResultEntity(id = "sr1", sessionResultId = "r1", position = 1, movementKey = "goblet_squat", movementName = "Goblet squat",
                pattern = "squat", loadText = "3×10 @ 50 lb", plannedMovementKey = "back_squat"),
        ))
        db.setLogDao().insertSets(List(3) { SetResultEntity.from(SetEntry(reps = 10, loadValue = 50.0, isCompleted = true), "sr1", it) })

        dao.upsertResult(SessionResultEntity(id = "r2", workoutId = "w2", score = 0, loggedAt = now - 2 * day, gymId = null))
        dao.upsertSlotResults(listOf(
            SlotResultEntity(id = "sr2", sessionResultId = "r2", position = 1, movementKey = "back_squat", movementName = "Back squat",
                pattern = "squat", loadText = "3×5 @ 185 lb"),
        ))
        dao.upsertResult(SessionResultEntity(id = "r3", workoutId = "w3", score = 0, loggedAt = now - 3 * day, gymId = "deleted"))

        val snapshot = progress.snapshot(progress.observeResults().first())
        assertEquals(listOf("r1", "r2", "r3"), snapshot.sessions.map { it.id })
        assertEquals("Session", snapshot.sessions[0].title)
        val goblet = snapshot.sessions[0].slots.single()
        assertEquals(3, goblet.sets.size)
        assertTrue(goblet.isAdapted)
        assertEquals("Back squat", goblet.plannedMovementName)
        assertTrue(snapshot.sessions[1].slots.single().isFromNotes)
        assertTrue("back_squat" in snapshot.barbellKeys)
        assertTrue("goblet_squat" !in snapshot.barbellKeys)

        val zone = ZoneId.systemDefault()
        fun ids(gym: ProgressGymFilter) =
            ProgressService.apply(ProgressFilter(gym, ProgressRange.ALL), snapshot.sessions, snapshot.gymNames.keys, now, zone).map { it.id }
        assertEquals(listOf("r1"), ids(ProgressGymFilter.Gym(home.id)))
        assertEquals(listOf("r2"), ids(ProgressGymFilter.Unknown))
        assertEquals(listOf("r3"), ids(ProgressGymFilter.Deleted))

        val squat = ProgressService.board(snapshot.sessions, snapshot.barbellKeys).first { it.movementKey == "back_squat" }
        assertEquals("216 lb", squat.bestOneRepMax?.text)
        assertEquals(true, squat.bestOneRepMax?.isEstimated)
    }
}
