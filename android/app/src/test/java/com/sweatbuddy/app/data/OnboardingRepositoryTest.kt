package com.sweatbuddy.app.data

import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.sweatbuddy.app.domain.Dates
import com.sweatbuddy.app.domain.FitnessLevel
import com.sweatbuddy.app.domain.GymTemplateKey
import com.sweatbuddy.app.domain.OnboardingChoices
import com.sweatbuddy.app.domain.TimeBias
import com.sweatbuddy.app.domain.TrainingMethodology
import com.sweatbuddy.app.health.HealthConnectService
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/** Same cases as iPhone `OnboardingTests`, against an in-memory Room database. */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [35])
class OnboardingRepositoryTest {
    private lateinit var db: AppDatabase
    private lateinit var training: TrainingRepository
    private lateinit var onboarding: OnboardingRepository

    @Before
    fun setUp() {
        val context = ApplicationProvider.getApplicationContext<android.content.Context>()
        db = Room.inMemoryDatabaseBuilder(context, AppDatabase::class.java).allowMainThreadQueries().build()
        training = TrainingRepository(db, HealthConnectService(context))
        onboarding = OnboardingRepository(db, training)
    }

    @After
    fun tearDown() {
        db.close()
    }

    @Test
    fun freshInstallSeedsCatalogButWaitsForSetupBeforeGymsAndWeek() = runBlocking {
        training.seedIfNeeded()
        val dao = db.dao()
        assertEquals(24, dao.catalog().size)
        assertEquals(46, dao.movements().size)
        assertEquals(45, dao.substitutions().size)
        assertEquals(0, dao.gyms().size)
        assertEquals(0, dao.workouts().size)
        assertFalse(dao.settings()!!.hasCompletedOnboarding)

        training.todayState()
        assertEquals("No week before setup finishes", 0, dao.workouts().size)
    }

    @Test
    fun skipSeedsSampleGymsAndTheDefaultWeek() = runBlocking {
        training.seedIfNeeded()
        onboarding.skip()
        val dao = db.dao()
        val gyms = dao.gyms()
        assertEquals(setOf("Home Garage", "Hotel Downtown", "Travel Box"), gyms.map { it.name }.toSet())
        val settings = dao.settings()!!
        assertTrue(settings.hasCompletedOnboarding)
        assertEquals("Home Garage", gyms.first { it.id == settings.activeGymId }.name)
        assertEquals(TrainingMethodology.GENERAL_CONDITIONING, settings.methodology)
        assertEquals(0, settings.trainingDaysPerWeek)
        assertEquals(7, currentWeek().size)
    }

    @Test
    fun existingUsersAreMarkedCompleteOnUpgrade() = runBlocking {
        training.seedIfNeeded()
        onboarding.skip()
        val dao = db.dao()
        dao.upsertSettings(dao.settings()!!.copy(onboardingCompletedAt = null))

        training.seedIfNeeded()

        assertTrue(dao.settings()!!.hasCompletedOnboarding)
        assertEquals("Upgrade never adds gyms", 3, dao.gyms().size)
    }

    @Test
    fun emptyStoreIsNotMarkedComplete() = runBlocking {
        training.seedIfNeeded()
        assertFalse(training.markExistingUsersComplete())
        assertFalse(db.dao().settings()!!.hasCompletedOnboarding)
    }

    @Test
    fun finishCreatesExactlyOneActiveGymAndGeneratesTheWeek() = runBlocking {
        training.seedIfNeeded()
        val choices = OnboardingChoices(
            methodology = TrainingMethodology.STRENGTH,
            fitnessLevel = FitnessLevel.STARTING,
            gymName = "  Basement  ",
            trainingDaysPerWeek = 3,
            timeBias = TimeBias.SHORTER,
        ).withTemplate(GymTemplateKey.HOTEL_GYM)

        val gym = onboarding.finish(choices)

        val dao = db.dao()
        assertEquals(1, dao.gyms().size)
        assertEquals("Basement", gym.name)
        assertTrue(gym.isDefault)
        val settings = dao.settings()!!
        assertEquals(gym.id, settings.activeGymId)
        assertNotNull(settings.onboardingCompletedAt)
        assertEquals(TrainingMethodology.STRENGTH, settings.methodology)
        assertEquals(FitnessLevel.STARTING, settings.fitnessLevel)
        assertEquals(3, settings.trainingDaysPerWeek)
        assertEquals(TimeBias.SHORTER, settings.defaultTimeBiasValue)

        val week = currentWeek()
        assertEquals(7, week.size)
        val trainingDays = week.filter { !it.workout.isRestDay }
        assertEquals(3, trainingDays.size)
        assertTrue(trainingDays.all { it.slots.isNotEmpty() })
        assertTrue(week.all { it.workout.timeBiasValue == TimeBias.SHORTER && it.workout.fitnessLevel == FitnessLevel.STARTING })
        assertEquals(
            listOf("Lower Strength", "Rest", "Upper Strength", "Rest", "Lower Volume", "Rest", "Rest"),
            week.map { it.workout.title },
        )
    }

    @Test
    fun equipmentCheckDecidesTheGymInventory() = runBlocking {
        training.seedIfNeeded()
        val choices = OnboardingChoices().withTemplate(GymTemplateKey.FULL_GARAGE_GYM)
            .toggleEquipment("rower")
            .toggleEquipment("barbell")
            .toggleEquipment("ski_erg")

        val gym = onboarding.finish(choices)

        val enabled = training.gymSnapshot(gym.id)!!.profile().enabledKeys
        assertEquals(choices.equipmentKeys, enabled)
        assertFalse("rower" in enabled)
        assertTrue("ski_erg" in enabled)
    }

    @Test
    fun runSetupAgainReusesAnExistingGym() = runBlocking {
        training.seedIfNeeded()
        onboarding.skip()
        val hotel = db.dao().gyms().first { it.name == "Hotel Downtown" }

        onboarding.finish(OnboardingChoices(existingGymId = hotel.id, trainingDaysPerWeek = 4))

        assertEquals(3, db.dao().gyms().size)
        assertEquals(hotel.id, db.dao().settings()!!.activeGymId)
        assertEquals(4, currentWeek().count { !it.workout.isRestDay })
    }

    private suspend fun currentWeek(): List<WorkoutSnapshot> {
        val start = Dates.mondayStart(Dates.today())
        return (0 until 7).mapNotNull { offset ->
            val day = start.plusDays(offset.toLong())
            db.dao().workoutOn(Dates.startOfDayMillis(day), Dates.startOfDayMillis(day.plusDays(1)))
                ?.let { WorkoutSnapshot(it, db.dao().slotsFor(it.id)) }
        }
    }
}
