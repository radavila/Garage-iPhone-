package com.sweatbuddy.app.data

import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

@RunWith(AndroidJUnit4::class)
@Config(sdk = [35])
class BusyGymRepositoryTest {
    private lateinit var db: AppDatabase
    private lateinit var repo: BusyGymRepository
    private val gymKeys = setOf("barbell", "plates", "bench", "dumbbells", "rower", "floor_space")

    @Before
    fun setUp() {
        db = Room.inMemoryDatabaseBuilder(ApplicationProvider.getApplicationContext(), AppDatabase::class.java)
            .allowMainThreadQueries()
            .build()
        repo = BusyGymRepository(db)
        runBlocking {
            val dao = db.dao()
            dao.upsertGym(GymEntity(id = "gym-home", name = "Home Garage"))
            dao.upsertGymEquipment(gymKeys.map { GymEquipmentEntity(id = "eq-$it", gymId = "gym-home", equipmentKey = it) })
            dao.upsertWorkout(WorkoutEntity(id = "w1", title = "Upper strength", scheduledDate = 0, estimatedMinutes = 40, methodologyKey = "strength"))
        }
    }

    @After
    fun tearDown() {
        db.close()
    }

    @Test
    fun overlayIsSavedOnTheWorkoutAndNeverChangesTheGym() = runBlocking {
        val dao = db.dao()
        val before = dao.equipmentForGym("gym-home").map { it.equipmentKey to it.enabled }.toSet()

        repo.setUnavailable("w1", listOf("bench", "floor_space", "not_in_gym"), gymKeys)
        assertEquals(listOf("bench"), dao.workout("w1")?.unavailableEquipmentKeys)
        assertEquals(before, dao.equipmentForGym("gym-home").map { it.equipmentKey to it.enabled }.toSet())

        repo.update("w1", listOf("rower"), setOf("rower"), gymKeys)
        assertEquals(listOf("bench", "rower"), dao.workout("w1")?.unavailableEquipmentKeys)

        repo.update("w1", listOf("bench"), emptySet(), gymKeys)
        assertEquals(listOf("rower"), dao.workout("w1")?.unavailableEquipmentKeys)
    }

    @Test
    fun completedSessionKeepsItsOverlay() = runBlocking {
        val dao = db.dao()
        repo.setUnavailable("w1", listOf("bench"), gymKeys)
        dao.updateWorkout(dao.workout("w1")!!.copy(isCompleted = true, completedAt = 1000))

        repo.setUnavailable("w1", emptyList(), gymKeys)
        assertEquals(listOf("bench"), dao.workout("w1")?.unavailableEquipmentKeys)
    }
}
