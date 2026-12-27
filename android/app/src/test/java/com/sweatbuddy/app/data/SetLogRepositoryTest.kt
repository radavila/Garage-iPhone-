package com.sweatbuddy.app.data

import android.content.Context
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.sweatbuddy.app.domain.SetEntry
import com.sweatbuddy.app.domain.SetKind
import com.sweatbuddy.app.health.HealthConnectService
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

@RunWith(AndroidJUnit4::class)
@Config(sdk = [35])
class SetLogRepositoryTest {
    private lateinit var db: AppDatabase
    private lateinit var training: TrainingRepository
    private lateinit var setLog: SetLogRepository

    @Before
    fun setUp() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        db = Room.inMemoryDatabaseBuilder(context, AppDatabase::class.java).allowMainThreadQueries().build()
        training = TrainingRepository(db, HealthConnectService(context))
        setLog = SetLogRepository(db, training)
    }

    /** Sample gyms and the default week, which a fresh install seeds when first-run setup is skipped. */
    private suspend fun seedSamples() {
        training.seedIfNeeded()
        training.skipOnboarding()
    }

    @After
    fun tearDown() {
        db.close()
    }

    @Test
    fun resavingResultsAndSlotsKeepsTheirSetRows() = runBlocking {
        val dao = db.dao()
        val result = SessionResultEntity(id = "r1", workoutId = "w1", score = 0, loggedAt = 1000)
        val slot = SlotResultEntity(id = "sr1", sessionResultId = "r1", position = 1, movementKey = "back_squat", movementName = "Back squat", pattern = "squat")
        dao.upsertResult(result)
        dao.upsertSlotResults(listOf(slot))
        db.setLogDao().insertSets(
            List(3) { index -> SetResultEntity.from(SetEntry(reps = 5, loadValue = 185.0, isCompleted = true), "sr1", index) },
        )

        dao.upsertSlotResults(listOf(slot.copy(notes = "edited")))
        dao.upsertResult(result.copy(score = 80))

        assertEquals(3, db.setLogDao().setsFor("sr1").size)
        assertEquals("edited", dao.slotResultsFor("r1").single().notes)
        assertEquals(80, dao.result("r1")?.score)
    }

    @Test
    fun completeSessionRecordsTheRenderedMovementWithThePlanAndSets() = runBlocking {
        seedSamples()
        val hotel = db.dao().gyms().first { it.name == "Hotel Downtown" }
        training.setActiveGym(hotel.id)
        val today = training.todayState()
        val workoutId = today.workout!!.workout.id

        val session = setLog.openSession(workoutId)!!
        val rowCard = session.draft.slots.first { it.plannedMovementKey == "row" }
        assertEquals("run", rowCard.movementKey)
        assertEquals("Adapted · was Row", rowCard.adaptedLabel)
        assertEquals(SetKind.DISTANCE, rowCard.sets.single().kind)

        val slots = session.draft.slots.map { slot ->
            slot.copy(
                sets = slot.sets.map { set ->
                    when (set.kind) {
                        SetKind.DISTANCE -> set.copy(durationSeconds = 150, isCompleted = true)
                        else -> set.copy(reps = set.reps ?: 10, isCompleted = true)
                    }
                },
            )
        }
        setLog.saveDraft(workoutId, session.draft.copy(slots = slots))
        val (result, _) = training.completeSession(workoutId, score = 0, skipDetails = false, drafts = slots)

        val saved = db.dao().slotResultsFor(result.id)
        val run = saved.first { it.plannedMovementKey == "row" }
        assertEquals("run", run.movementKey)
        assertEquals("500 m in 2:30", run.loadText)
        assertEquals("500 m", run.plannedPrescription)
        assertEquals(150, db.setLogDao().setsFor(run.id).single().durationSeconds)
        saved.forEach { row -> assertTrue(db.setLogDao().setsFor(row.id).isNotEmpty()) }
        assertNull(db.setLogDao().draft(workoutId))
        assertEquals(0, result.score)
    }

    @Test
    fun draftAutosavesReopensAndStaysClearedAfterCompletion() = runBlocking {
        seedSamples()
        val workoutId = training.todayState().workout!!.workout.id
        val session = setLog.openSession(workoutId)!!
        val edited = session.draft.copy(
            scoreText = "72",
            slots = session.draft.slots.mapIndexed { index, slot ->
                if (index == 0) slot.copy(notes = "felt quick") else slot
            },
        )
        setLog.saveDraft(workoutId, edited)
        assertEquals(edited, setLog.openSession(workoutId)!!.draft)

        training.completeSession(workoutId, score = 0, skipDetails = true, drafts = emptyList())
        setLog.saveDraft(workoutId, edited)
        assertNull("A late autosave must not bring back a cleared draft", db.setLogDao().draft(workoutId))
    }

    @Test
    fun lastTimeReadsSavedSetsFromAnEarlierWorkout() = runBlocking {
        seedSamples()
        val dao = db.dao()
        dao.upsertResult(SessionResultEntity(id = "old", workoutId = "old-workout", score = 0, loggedAt = 1000, gymId = null))
        dao.upsertSlotResults(
            listOf(SlotResultEntity(id = "old-slot", sessionResultId = "old", position = 1, movementKey = "goblet_squat", movementName = "Goblet squat", pattern = "squat", loadText = "3×8 @ 35 lb")),
        )
        db.setLogDao().insertSets(
            List(3) { index -> SetResultEntity.from(SetEntry(reps = 8, loadValue = 35.0, isCompleted = true), "old-slot", index) },
        )
        val workoutId = training.todayState().workout!!.workout.id
        val session = setLog.openSession(workoutId)!!
        val goblet = session.draft.slots.first { it.movementKey == "goblet_squat" }
        val hint = session.hints[goblet.position]
        assertNotNull(hint)
        assertEquals("3×8 @ 35 lb", hint!!.summary)
    }

    @Test
    fun equipmentTakenSwapClearsOnlyThatSlotsDraftSets() = runBlocking {
        seedSamples()
        val today = training.todayState()
        val workoutId = today.workout!!.workout.id
        val session = setLog.openSession(workoutId)!!
        val filled = session.draft.copy(
            scoreText = "70",
            slots = session.draft.slots.map { slot ->
                slot.copy(notes = "kept", sets = slot.sets.map { it.copy(reps = it.reps ?: 1, isCompleted = true) })
            },
        )
        setLog.saveDraft(workoutId, filled)
        assertEquals("row", filled.slots.first { it.plannedMovementKey == "row" }.movementKey)

        BusyGymRepository(db).update(workoutId, listOf("rower"), setOf("rower"), today.activeGym!!.profile().enabledKeys)
        setLog.reconcileSavedDraft(workoutId)

        val saved = LogDraft.decode(db.setLogDao().draft(workoutId))!!
        val swapped = saved.slots.first { it.plannedMovementKey == "row" }
        assertEquals("run", swapped.movementKey)
        assertEquals("", swapped.notes)
        assertTrue(swapped.sets.none { it.isCompleted })
        assertEquals(filled.slots.filter { it.plannedMovementKey != "row" }, saved.slots.filter { it.plannedMovementKey != "row" })
        assertEquals("70", saved.scoreText)
    }

    @Test
    fun effortScaleIsStoredOnSettings() = runBlocking {
        seedSamples()
        setLog.setEffortScale(com.sweatbuddy.app.domain.EffortScale.RPE)
        assertEquals("rpe", db.dao().settings()?.effortScaleKey)
    }
}
