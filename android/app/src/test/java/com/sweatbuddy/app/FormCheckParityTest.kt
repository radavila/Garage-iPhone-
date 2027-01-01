package com.sweatbuddy.app

import com.sweatbuddy.app.domain.FormCheckRules
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Same table as the iPhone `FormCheckRulesTests`. */
class FormCheckParityTest {
    @Test
    fun cueCyclesAndWraps() {
        val cues = listOf("Brace.", "Sit.", "Stand.")
        assertEquals("Brace.", FormCheckRules.cue(0, cues))
        assertEquals(1, FormCheckRules.nextCueIndex(0, 3))
        assertEquals(2, FormCheckRules.nextCueIndex(1, 3))
        assertEquals(0, FormCheckRules.nextCueIndex(2, 3))
        assertEquals("Brace.", FormCheckRules.cue(3, cues))
        assertEquals("1 of 3", FormCheckRules.cueLabel(0, 3))
        assertEquals("3 of 3", FormCheckRules.cueLabel(2, 3))
        assertNull(FormCheckRules.cue(0, emptyList()))
        assertEquals(0, FormCheckRules.nextCueIndex(0, 0))
    }

    @Test
    fun initialMovementPrefersSessionThenCatalog() {
        assertEquals(
            "goblet_squat",
            FormCheckRules.initialMovementKey("goblet_squat", listOf("back_squat"), listOf("back_squat", "goblet_squat")),
        )
        assertEquals(
            "back_squat",
            FormCheckRules.initialMovementKey("missing", listOf("back_squat", "row"), listOf("back_squat", "goblet_squat")),
        )
        assertEquals(
            "air_squat",
            FormCheckRules.initialMovementKey(null, emptyList(), listOf("air_squat", "back_squat")),
        )
        assertNull(FormCheckRules.initialMovementKey(null, emptyList(), emptyList()))
    }
}
