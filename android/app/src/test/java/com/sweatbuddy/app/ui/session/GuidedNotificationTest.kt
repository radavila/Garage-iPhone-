package com.sweatbuddy.app.ui.session

import android.Manifest
import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.sweatbuddy.app.data.AppDatabase
import com.sweatbuddy.app.data.GuidedPhase
import com.sweatbuddy.app.data.GuidedSessionState
import com.sweatbuddy.app.data.LogDraft
import com.sweatbuddy.app.data.SetLogRepository
import com.sweatbuddy.app.data.SlotLogDraft
import com.sweatbuddy.app.data.TrainingRepository
import com.sweatbuddy.app.data.WorkoutEntity
import com.sweatbuddy.app.domain.PrescriptionParser
import com.sweatbuddy.app.domain.TrainingMethodology
import com.sweatbuddy.app.health.HealthConnectService
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** Ongoing guided notification content, its action intents, and notification actions applied to the saved draft. */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [35])
class GuidedNotificationTest {
    private lateinit var context: Context
    private lateinit var db: AppDatabase
    private lateinit var setLog: SetLogRepository
    private lateinit var controller: GuidedSessionController
    private var now = 1_800_000_000.0

    private val draft = GuidedSessionState.start(
        LogDraft(
            slots = listOf(
                slot(1, "back_squat", "squat", "2×5 @ 185 lb"),
                slot(2, "row", "monostructural", "1×45 s"),
            ),
        ),
    )

    @Before
    fun setUp() {
        context = ApplicationProvider.getApplicationContext()
        shadowOf(context as Application).grantPermissions(Manifest.permission.POST_NOTIFICATIONS)
        db = Room.inMemoryDatabaseBuilder(context, AppDatabase::class.java).allowMainThreadQueries().build()
        val training = TrainingRepository(db, HealthConnectService(context))
        setLog = SetLogRepository(db, training)
        controller = GuidedSessionController(context, setLog, training) { now }
    }

    @After
    fun tearDown() {
        db.close()
    }

    @Test
    fun contentFollowsTheDraft() {
        val working = GuidedNotificationContent.from("Lower Strength", draft)!!
        assertEquals("1. back_squat", working.title)
        assertEquals("Set 1 of 2 · 185 lb × 5 · Lower Strength", working.text)
        assertEquals(draft.slots[0].sets[0].id, working.setId)
        assertNull(working.restEndsAtMillis)

        val resting = GuidedNotificationContent.from(
            "Lower Strength",
            GuidedSessionState.completeSet(draft, TrainingMethodology.STRENGTH, now),
        )!!
        assertEquals("Set 2 of 2 · 185 lb × 5 · Lower Strength", resting.text)
        assertEquals(((now + 180) * 1000).toLong(), resting.restEndsAtMillis)

        assertNull(GuidedNotificationContent.from("Lower Strength", LogDraft(slots = draft.slots)))
    }

    @Test
    fun restingNotificationCountsDownWithSetDoneAndSkipRest() {
        val resting = GuidedSessionState.completeSet(draft, TrainingMethodology.STRENGTH, now)
        val content = GuidedNotificationContent.from("Lower Strength", resting)!!
        val notification = GuidedNotifier.build(context, "w1", content)

        assertTrue(notification.flags and Notification.FLAG_ONGOING_EVENT != 0)
        assertEquals(content.restEndsAtMillis, notification.`when`)
        assertTrue(notification.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER))
        assertTrue(notification.extras.getBoolean(Notification.EXTRA_CHRONOMETER_COUNT_DOWN))
        assertEquals(listOf("Set done", "Skip rest"), notification.actions.map { it.title.toString() })

        val setDone = shadowOf(notification.actions[0].actionIntent).savedIntent
        assertEquals(GuidedNotifier.ACTION_SET_DONE, setDone.action)
        assertEquals("w1", setDone.getStringExtra(GuidedNotifier.EXTRA_WORKOUT_ID))
        assertEquals(resting.slots[0].sets[1].id, setDone.getStringExtra(GuidedNotifier.EXTRA_SET_ID))
        assertEquals(GuidedActionReceiver::class.java.name, setDone.component?.className)

        val skip = shadowOf(notification.actions[1].actionIntent).savedIntent
        assertEquals(GuidedNotifier.ACTION_SKIP_REST, skip.action)
    }

    @Test
    fun workingNotificationHasOnlySetDone() {
        val notification = GuidedNotifier.build(context, "w1", GuidedNotificationContent.from("T", draft)!!)
        assertEquals(listOf("Set done"), notification.actions.map { it.title.toString() })
        assertFalse(notification.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER))
    }

    @Test
    fun setDoneActionAppliesOnceToTheSavedDraft() = runBlocking {
        saveWorkout(draft)
        val firstSet = draft.slots[0].sets[0].id

        assertTrue(controller.handle(GuidedNotifier.ACTION_SET_DONE, "w1", firstSet))
        assertFalse("A repeated tap is ignored", controller.handle(GuidedNotifier.ACTION_SET_DONE, "w1", firstSet))

        val saved = setLog.savedDraft("w1")!!
        assertEquals(listOf(true, false), saved.slots[0].sets.map { it.isCompleted })
        assertEquals(GuidedPhase.REST, saved.guided?.phase)
        assertEquals(now + 180, saved.guided?.restEndsAt)
        assertNotNull(activeNotification(GuidedNotifier.NOTIFICATION_ID))
    }

    @Test
    fun skipRestAndRestEndAlarmMoveToWork() = runBlocking {
        saveWorkout(GuidedSessionState.completeSet(draft, TrainingMethodology.STRENGTH, now))

        assertFalse("Rest is not over yet", controller.handle(GuidedNotifier.ACTION_REST_END, "w1", null))
        now += 180
        assertTrue(controller.handle(GuidedNotifier.ACTION_REST_END, "w1", null))
        assertEquals(GuidedPhase.WORK, setLog.savedDraft("w1")?.guided?.phase)
        assertEquals("Rest done", activeNotification(GuidedNotifier.REST_DONE_ID)?.extras?.getString(Notification.EXTRA_TITLE))

        saveWorkout(GuidedSessionState.completeSet(setLog.savedDraft("w1")!!, TrainingMethodology.STRENGTH, now))
        assertTrue(controller.handle(GuidedNotifier.ACTION_SKIP_REST, "w1", null))
        assertEquals(GuidedPhase.WORK, setLog.savedDraft("w1")?.guided?.phase)
    }

    @Test
    fun completedWorkoutsIgnoreActionsAndStopTheNotification() = runBlocking {
        saveWorkout(draft)
        controller.publish("w1", "Lower Strength", draft)
        assertNotNull(activeNotification(GuidedNotifier.NOTIFICATION_ID))

        db.dao().updateWorkout(db.dao().workout("w1")!!.copy(isCompleted = true))
        assertFalse(controller.handle(GuidedNotifier.ACTION_SET_DONE, "w1", draft.slots[0].sets[0].id))
        assertNull(activeNotification(GuidedNotifier.NOTIFICATION_ID))
    }

    private suspend fun saveWorkout(draft: LogDraft) {
        if (db.dao().workout("w1") == null) {
            db.dao().upsertWorkout(
                WorkoutEntity(id = "w1", title = "Lower Strength", scheduledDate = 0, estimatedMinutes = 55, methodologyKey = "strength"),
            )
        }
        setLog.saveDraft("w1", draft)
    }

    private fun activeNotification(id: Int): Notification? =
        shadowOf(context.getSystemService(NotificationManager::class.java)).getNotification(id)

    private fun slot(position: Int, key: String, pattern: String, prescription: String) = SlotLogDraft(
        id = "slot-$position",
        position = position,
        movementKey = key,
        movementName = key,
        pattern = pattern,
        plannedMovementKey = key,
        plannedPrescription = prescription,
        loadUnit = "lb",
        sets = PrescriptionParser.plannedSets(prescription),
    )
}
