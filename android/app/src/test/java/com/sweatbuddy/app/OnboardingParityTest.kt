package com.sweatbuddy.app

import com.sweatbuddy.app.domain.GymTemplateKey
import com.sweatbuddy.app.domain.OnboardingChoices
import com.sweatbuddy.app.domain.TimeBias
import com.sweatbuddy.app.domain.TrainingDaySchedule
import com.sweatbuddy.app.domain.TrainingMethodology
import com.sweatbuddy.app.domain.WeekPlanBlueprints
import com.sweatbuddy.app.domain.goalSummary
import com.sweatbuddy.app.domain.sessionLengthDetail
import com.sweatbuddy.app.domain.sessionLengthLabel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

/** Same tables as iPhone `OnboardingTests`. */
class OnboardingParityTest {
    @Test
    fun daysPerWeekProducesThatManyTrainingDaysForEveryMethodology() {
        TrainingMethodology.entries.forEach { methodology ->
            listOf(2, 3, 4, 5, 6).forEach { days ->
                val titles = WeekPlanBlueprints.scheduledDayTitles(methodology, days)
                val training = titles.filter { it != "Rest" }
                assertEquals(7, titles.size)
                assertEquals("$methodology at $days days", days, training.size)
                assertEquals("No blueprint day repeats", days, training.toSet().size)
            }
        }
    }

    @Test
    fun zeroDaysKeepsTheBuiltInWeekExactly() {
        TrainingMethodology.entries.forEach { methodology ->
            (0 until 7).forEach { offset ->
                assertEquals(offset, TrainingDaySchedule.blueprintIndex(offset, 0, methodology))
            }
            assertEquals(
                "Six days is the built-in week",
                WeekPlanBlueprints.scheduledDayTitles(methodology, 6),
                WeekPlanBlueprints.scheduledDayTitles(methodology, 0),
            )
        }
        assertEquals(
            listOf("Full Body Mix", "Upper Push", "Engine", "Full Body", "Pull Focus", "Rest", "Easy Aerobic"),
            WeekPlanBlueprints.scheduledDayTitles(TrainingMethodology.GENERAL_CONDITIONING, 0),
        )
    }

    @Test
    fun scheduleTableMatchesIphone() {
        assertEquals(listOf(0, 3), TrainingDaySchedule.trainingOffsets(2))
        assertEquals(listOf(0, 2, 4), TrainingDaySchedule.trainingOffsets(3))
        assertEquals(listOf(0, 1, 3, 4), TrainingDaySchedule.trainingOffsets(4))
        assertEquals(listOf(0, 1, 3, 4, 6), TrainingDaySchedule.trainingOffsets(5))
        assertEquals(listOf(0, 1, 2, 3, 4, 6), TrainingDaySchedule.trainingOffsets(6))
        assertEquals(2, TrainingDaySchedule.clamp(1))
        assertEquals(6, TrainingDaySchedule.clamp(9))
        assertEquals(
            listOf("Lower Strength", "Rest", "Upper Strength", "Rest", "Lower Volume", "Rest", "Rest"),
            WeekPlanBlueprints.scheduledDayTitles(TrainingMethodology.STRENGTH, 3),
        )
        assertEquals(
            listOf("Full Body Mix", "Rest", "Rest", "Engine", "Rest", "Rest", "Rest"),
            WeekPlanBlueprints.scheduledDayTitles(TrainingMethodology.GENERAL_CONDITIONING, 2),
        )
        assertEquals(
            listOf("Long Aerobic", "Strength Support", "Rest", "Threshold Mix", "Aerobic + Core", "Rest", "Long Easy"),
            WeekPlanBlueprints.scheduledDayTitles(TrainingMethodology.ENDURANCE, 5),
        )
    }

    @Test
    fun templateSelectionResetsEquipmentAndBlankNameFallsBack() {
        val choices = OnboardingChoices().withTemplate(GymTemplateKey.HOTEL_GYM)
        assertEquals(GymTemplateKey.HOTEL_GYM.equipmentKeys.toSet(), choices.equipmentKeys)
        assertEquals("Hotel gym", choices.copy(gymName = "   ").resolvedGymName)
        assertEquals("Basement", choices.copy(gymName = "  Basement ").resolvedGymName)
        val toggled = choices.toggleEquipment("dumbbells").toggleEquipment("rower")
        assertFalse("dumbbells" in toggled.equipmentKeys)
        assertEquals(true, "rower" in toggled.equipmentKeys)
    }

    @Test
    fun setupCopyUsesDescriptiveLabelsOnly() {
        val copy = TrainingMethodology.entries.map { it.goalSummary } +
            TimeBias.entries.flatMap { listOf(it.sessionLengthLabel, it.sessionLengthDetail) }
        copy.forEach { assertFalse(it, it.lowercase().contains("crossfit")) }
        assertEquals(listOf("Shorter sessions", "As planned", "Longer sessions"), TimeBias.entries.map { it.sessionLengthLabel })
    }
}
