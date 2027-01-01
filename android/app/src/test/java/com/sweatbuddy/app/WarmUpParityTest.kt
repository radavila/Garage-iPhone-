package com.sweatbuddy.app

import com.sweatbuddy.app.domain.LimitationFlag
import com.sweatbuddy.app.domain.WarmUpCardPresentation
import com.sweatbuddy.app.domain.WarmUpGenerator
import com.sweatbuddy.app.domain.WarmUpLog
import com.sweatbuddy.app.domain.WarmUpStatus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Same tables as iPhone `WarmUpGeneratorTests`. */
class WarmUpParityTest {
    private val home = setOf(
        "barbell", "plates", "rack", "dumbbells", "kettlebells", "rower", "bike",
        "box", "bands", "bench", "pull_up_bar", "floor_space",
    )

    @Test
    fun squatDayUsesHipOpenersSquatsAndBridges() {
        val log = WarmUpGenerator.generate(WarmUpGenerator.Input(listOf("squat", "hinge"), home, emptySet()))
        val keys = log.items.map { it.key }
        assertTrue(keys.contains("hip_openers"))
        assertTrue(keys.contains("air_squat") || keys.contains("box_squat_target"))
        assertTrue(keys.contains("glute_bridge"))
        assertEquals("Bodyweight squat", log.items.first { it.key == "air_squat" }.name)
    }

    @Test
    fun pressDayUsesBandPullApartsAndScapPushUps() {
        val keys = WarmUpGenerator.generate(WarmUpGenerator.Input(listOf("press"), home, emptySet())).items.map { it.key }.toSet()
        assertTrue(keys.contains("band_pull_apart"))
        assertTrue(keys.contains("scap_push_up"))
    }

    @Test
    fun pressDayWithoutBandsDropsBandPullApart() {
        val keys = WarmUpGenerator.generate(WarmUpGenerator.Input(listOf("press"), home - "bands", emptySet())).items.map { it.key }
        assertFalse(keys.contains("band_pull_apart"))
        assertTrue(keys.contains("arm_circles"))
    }

    @Test
    fun differentPatternsProduceDifferentWarmUps() {
        val squat = WarmUpGenerator.generate(WarmUpGenerator.Input(listOf("squat"), home, emptySet())).items.map { it.key }.toSet()
        val press = WarmUpGenerator.generate(WarmUpGenerator.Input(listOf("press"), home, emptySet())).items.map { it.key }.toSet()
        assertNotEquals(squat, press)
    }

    @Test
    fun durationStaysFiveToEightMinutes() {
        val cases = listOf(
            listOf("squat"),
            listOf("press"),
            listOf("hinge"),
            listOf("pull"),
            listOf("core"),
            listOf("monostructural"),
            listOf("squat", "hinge", "core"),
            listOf("press", "pull", "monostructural", "core"),
        )
        cases.forEach { patterns ->
            val log = WarmUpGenerator.generate(WarmUpGenerator.Input(patterns, home, emptySet()))
            assertTrue(patterns.toString(), log.estimatedSeconds >= WarmUpGenerator.MIN_SECONDS)
            assertTrue(patterns.toString(), log.estimatedSeconds <= WarmUpGenerator.MAX_SECONDS)
            assertTrue(log.estimatedMinutes in 5..8)
        }
    }

    @Test
    fun kneesFlagReplacesBodyweightSquat() {
        val keys = WarmUpGenerator.generate(
            WarmUpGenerator.Input(listOf("squat"), home, setOf(LimitationFlag.KNEES)),
        ).items.map { it.key }
        assertFalse(keys.contains("air_squat"))
        assertTrue(keys.any { it == "box_squat_target" || it == "sit_to_stand" || it == "glute_bridge_hold" })
        assertTrue(keys.contains("glute_bridge"))
    }

    @Test
    fun wristsFlagDropsScapPushUp() {
        val keys = WarmUpGenerator.generate(
            WarmUpGenerator.Input(listOf("press"), home, setOf(LimitationFlag.WRISTS_ELBOWS)),
        ).items.map { it.key }
        assertFalse(keys.contains("scap_push_up"))
        assertTrue(keys.contains("shoulder_blade_squeeze"))
    }

    @Test
    fun skipNeverCountsAsAMissedWorkout() {
        assertFalse(WarmUpGenerator.countsAsMissedWorkout(WarmUpStatus.SKIPPED))
        val skipped = WarmUpGenerator.skipping(
            WarmUpGenerator.generate(WarmUpGenerator.Input(listOf("squat"), home, emptySet())),
        )
        assertEquals(WarmUpStatus.SKIPPED.key, skipped.status)
    }

    @Test
    fun checkOffCompletesTheWarmUp() {
        var log = WarmUpGenerator.generate(WarmUpGenerator.Input(listOf("press"), home, emptySet()))
        log.items.forEach { log = WarmUpGenerator.toggling(log, it.id) }
        assertEquals(WarmUpStatus.COMPLETED.key, log.status)
        assertEquals(log.items.size, log.doneCount)
    }

    @Test
    fun roundTripJson() {
        val log = WarmUpGenerator.generate(WarmUpGenerator.Input(listOf("press", "pull"), home, emptySet()))
        val decoded = WarmUpLog.decode(log.encode())!!
        assertEquals(log.items.map { it.key }, decoded.items.map { it.key })
        assertEquals(log.estimatedSeconds, decoded.estimatedSeconds)
    }

    @Test
    fun warmUpCardStartsCollapsedWhenNothingChecked() {
        val log = WarmUpGenerator.generate(WarmUpGenerator.Input(listOf("squat"), home, emptySet()))
        assertEquals(WarmUpStatus.NONE.key, log.status)
        assertEquals(0, log.doneCount)
        assertFalse(WarmUpCardPresentation.startsExpanded(log))
        assertTrue(WarmUpCardPresentation.collapsedSubtitle(log).contains("pieces"))
        assertTrue(WarmUpCardPresentation.collapsedSubtitle(log).contains("~${log.estimatedMinutes} min"))
    }

    @Test
    fun warmUpCardStartsExpandedWhenPartiallyChecked() {
        var log = WarmUpGenerator.generate(WarmUpGenerator.Input(listOf("press"), home, emptySet()))
        log = WarmUpGenerator.toggling(log, log.items[0].id)
        assertEquals(WarmUpStatus.PARTIAL.key, log.status)
        assertTrue(log.doneCount > 0)
        assertTrue(WarmUpCardPresentation.startsExpanded(log))
        assertEquals("${log.doneCount}/${log.items.size}", WarmUpCardPresentation.progressLabel(log))
    }

    @Test
    fun skipStillNeverMarksWorkoutMissed() {
        assertFalse(WarmUpGenerator.countsAsMissedWorkout(WarmUpStatus.SKIPPED))
        val skipped = WarmUpGenerator.skipping(
            WarmUpGenerator.generate(WarmUpGenerator.Input(listOf("hinge"), home, emptySet())),
        )
        assertEquals(WarmUpStatus.SKIPPED.key, skipped.status)
        assertFalse(WarmUpGenerator.countsAsMissedWorkout(skipped.statusValue))
    }
}
