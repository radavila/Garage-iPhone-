package com.sweatbuddy.app

import com.sweatbuddy.app.domain.AdaptationExplanation
import com.sweatbuddy.app.domain.GuideOptionResolver
import com.sweatbuddy.app.domain.GymTemplateKey
import com.sweatbuddy.app.domain.MovementGuideCatalog
import com.sweatbuddy.app.domain.MovementPattern
import com.sweatbuddy.app.domain.MovementRef
import com.sweatbuddy.app.domain.SeedCatalog
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** Same file, lists, and tables as the iPhone `MovementGuideContentTests` and `GuideOptionResolverTests`. */
class MovementGuideParityTest {
    private val raw: String = File("../../content/movement-guides.json").readText()
    private val catalog = MovementGuideCatalog.parse(raw)
    private val movements = SeedCatalog.movements.associate {
        it.key to MovementRef(it.key, it.name, it.pattern.key, it.equipment)
    }
    private val homeGarage = GymTemplateKey.FULL_GARAGE_GYM.equipmentKeys.toSet()
    private val hotel = GymTemplateKey.HOTEL_GYM.equipmentKeys.toSet()

    private val requiredGlossaryKeys = listOf(
        "score", "rpe", "rir", "sets_reps", "at_rpe", "time_domain", "estimated_1rm", "adapted",
    )

    private val bannedTerms = listOf(
        "crossfit", "cross fit", "wod", "wods", "starting strength", "stronglifts", "5/3/1", "wendler",
        "p90x", "orangetheory", "f45", "les mills", "bodypump", "hyrox", "tabata", "murph", "beachbody",
        "insanity workout",
    )

    private val medicalTerms = listOf(
        "diagnose", "diagnosis", "injury", "injuries", "injured", "rehab", "rehabilitation", "therapy",
        "therapist", "physio", "treat", "treatment", "cure", "heal", "pain", "painful", "medical",
        "doctor", "physician", "sciatica", "hernia", "arthritis", "disc",
    )

    @Test
    fun everyCatalogMovementHasExactlyOneGuide() {
        val guideKeys = catalog.document.movements.map { it.key }
        assertEquals(41, SeedCatalog.movements.size)
        assertEquals("duplicate guide keys", guideKeys.size, guideKeys.toSet().size)
        assertEquals(SeedCatalog.movements.map { it.key }.toSet(), guideKeys.toSet())
        SeedCatalog.movements.forEach { assertNotNull("missing guide for ${it.key}", catalog.guide(it.key)) }
    }

    @Test
    fun everyGuideHasSummaryThreeCuesAndOneOrTwoFaults() {
        catalog.document.movements.forEach { guide ->
            val sentences = guide.summary.split('.', '!', '?').map { it.trim() }.filter { it.isNotEmpty() }
            assertTrue("${guide.key} summary has ${sentences.size} sentences", sentences.size in 2..3)
            assertEquals("${guide.key} cues", 3, guide.cues.size)
            assertTrue(guide.key, guide.cues.all { it.isNotBlank() })
            assertTrue("${guide.key} faults", guide.faults.size in 1..2)
            guide.faults.forEach {
                assertTrue(guide.key, it.fault.isNotBlank())
                assertTrue(guide.key, it.fix.isNotBlank())
            }
        }
    }

    @Test
    fun patternArtMatchesCatalogPattern() {
        val patterns = SeedCatalog.movements.associate { it.key to it.pattern }
        catalog.document.movements.forEach { guide ->
            assertTrue("${guide.key} patternArt", MovementPattern.entries.any { it.key == guide.patternArt })
            assertEquals(guide.key, patterns[guide.key], guide.artPattern)
        }
    }

    @Test
    fun easierAndHarderOptionsUseCatalogKeysAndEquipment() {
        val equipmentKeys = SeedCatalog.equipment.map { it.key }.toSet()
        catalog.document.movements.forEach { guide ->
            assertFalse("${guide.key} easier", guide.easier.isEmpty())
            assertFalse("${guide.key} harder", guide.harder.isEmpty())
            (guide.easier + guide.harder).forEach { option ->
                val hasKey = option.movementKey != null
                val hasText = !option.text.isNullOrEmpty()
                assertTrue("${guide.key} option needs exactly one of movementKey or text", hasKey != hasText)
                val key = option.movementKey
                if (key != null) {
                    assertTrue("${guide.key} → unknown movement $key", movements.containsKey(key))
                    assertNotEquals("${guide.key} points at itself", guide.key, key)
                    assertNull("${guide.key} → $key takes needs from the catalog", option.needs)
                } else {
                    val needs = option.needs.orEmpty()
                    assertFalse("${guide.key} text option needs equipment", needs.isEmpty())
                    needs.forEach { assertTrue("${guide.key} → unknown equipment $it", it in equipmentKeys) }
                }
            }
        }
    }

    @Test
    fun glossaryCoversRequiredTerms() {
        val keys = catalog.glossary.map { it.key }.toSet()
        requiredGlossaryKeys.forEach { assertTrue("glossary missing $it", it in keys) }
        assertTrue(catalog.glossary.all { it.term.isNotBlank() && it.definition.isNotBlank() })
    }

    @Test
    fun noBrandedMethodologyNames() {
        bannedTerms.forEach { assertFalse("banned term: $it", containsWord(it)) }
    }

    @Test
    fun noDiagnosticOrMedicalWording() {
        medicalTerms.forEach { assertFalse("medical term: $it", containsWord(it)) }
    }

    @Test
    fun availabilityLabelsHomeGarageVersusHotel() {
        data class Row(val guide: String, val section: String, val title: String, val home: String, val hotel: String)
        val table = listOf(
            Row("back_squat", "easier", "Goblet squat", "Available here", "Available here"),
            Row("back_squat", "easier", "Box squat", "Available here", "Needs: Barbell, Plates, Squat / power rack, Plyo box"),
            Row("pull_up", "easier", "Banded pull-up", "Available here", "Available here"),
            Row("ring_dip", "easier", "Banded ring dip", "Available here", "Needs: Gymnastic rings"),
            Row("row", "harder", "Ski erg", "Needs: Ski erg", "Needs: Ski erg"),
            Row("ghd_sit_up", "harder", "GHD sit-up holding a medicine ball at the chest", "Needs: GHD, Medicine ball", "Needs: GHD"),
        )
        table.forEach { row ->
            val guide = catalog.guide(row.guide)!!
            val options = if (row.section == "easier") guide.easier else guide.harder
            val atHome = GuideOptionResolver.resolve(options, movements, homeGarage).first { it.title == row.title }
            val atHotel = GuideOptionResolver.resolve(options, movements, hotel).first { it.title == row.title }
            assertEquals("${row.guide} home", row.home, atHome.availabilityLabel())
            assertEquals("${row.guide} hotel", row.hotel, atHotel.availabilityLabel())
        }
    }

    @Test
    fun adaptationExplanationNamesPatternAndMissingEquipment() {
        data class Row(val rendered: String, val pattern: MovementPattern, val original: List<String>, val gym: Set<String>, val notes: String?, val expected: String)
        val table = listOf(
            Row("Goblet squat", MovementPattern.SQUAT, listOf("barbell", "plates", "rack"), hotel, "No barbell/rack → goblet",
                "Goblet squat keeps the squat pattern. This gym has no barbell, plates, or squat / power rack."),
            Row("Push-up", MovementPattern.PRESS, listOf("rings"), hotel, "No rings → push-up",
                "Push-up keeps the press pattern. This gym has no gymnastic rings."),
            Row("V-up", MovementPattern.CORE, listOf("ghd"), homeGarage, "No GHD → V-up",
                "V-up keeps the core pattern. This gym has no GHD."),
            Row("Run", MovementPattern.MONOSTRUCTURAL, listOf("rower"), setOf("floor_space", "rower"), "Cardio fallback",
                "Run keeps the monostructural pattern. Cardio fallback."),
            Row("Run", MovementPattern.MONOSTRUCTURAL, emptyList(), emptySet(), null,
                "Run keeps the monostructural pattern."),
        )
        table.forEach { row ->
            assertEquals(row.expected, AdaptationExplanation.sentence(row.rendered, row.pattern, row.original, row.gym, row.notes))
        }
    }

    @Test
    fun firstCueMatchesIphone() {
        assertEquals(
            "Set the bar on the upper back, grip tight, and brace your trunk before each rep.",
            catalog.firstCue("back_squat"),
        )
        assertNull(catalog.firstCue("not_a_movement"))
    }

    private fun containsWord(term: String): Boolean =
        Regex("(?<![A-Za-z0-9])" + Regex.escape(term) + "(?![A-Za-z0-9])", RegexOption.IGNORE_CASE).containsMatchIn(raw)
}
