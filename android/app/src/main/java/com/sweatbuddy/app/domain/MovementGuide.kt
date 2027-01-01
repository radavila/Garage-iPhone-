package com.sweatbuddy.app.domain

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** Bundled, read-only movement guide content from the shared `content/movement-guides.json`. */
@Serializable
data class MovementGuideDocument(
    val version: Int,
    val movements: List<MovementGuide>,
    val glossary: List<GlossaryTerm>,
) {
    companion object {
        val EMPTY = MovementGuideDocument(0, emptyList(), emptyList())
    }
}

@Serializable
data class MovementGuide(
    val key: String,
    val patternArt: String,
    val summary: String,
    val cues: List<String>,
    val faults: List<MovementGuideFault>,
    val easier: List<MovementGuideOption>,
    val harder: List<MovementGuideOption>,
) {
    val artPattern: MovementPattern get() = MovementPattern.from(patternArt)
}

@Serializable
data class MovementGuideFault(val fault: String, val fix: String)

/** Either a catalog movement ([movementKey]) or plain [text] with the equipment it [needs]. */
@Serializable
data class MovementGuideOption(
    val movementKey: String? = null,
    val text: String? = null,
    val needs: List<String>? = null,
)

@Serializable
data class GlossaryTerm(val key: String, val term: String, val definition: String)

class MovementGuideCatalog(val document: MovementGuideDocument) {
    private val guidesByKey = document.movements.associateBy { it.key }
    private val termsByKey = document.glossary.associateBy { it.key }

    val glossary: List<GlossaryTerm> get() = document.glossary

    fun guide(movementKey: String): MovementGuide? = guidesByKey[movementKey]

    fun term(key: String): GlossaryTerm? = termsByKey[key]

    fun firstCue(movementKey: String): String? = guidesByKey[movementKey]?.cues?.firstOrNull()

    companion object {
        const val ASSET_NAME = "movement-guides.json"

        private val json = Json { ignoreUnknownKeys = true }

        fun parse(text: String): MovementGuideCatalog =
            MovementGuideCatalog(json.decodeFromString(MovementGuideDocument.serializer(), text))
    }
}

/** An easier or harder option checked against the active gym. Information only; it never swaps a slot. */
data class ResolvedGuideOption(
    val title: String,
    val movementKey: String?,
    val needs: List<String>,
    val missing: List<String>,
) {
    val isAvailable: Boolean get() = missing.isEmpty()

    fun availabilityLabel(equipmentName: (String) -> String = SeedCatalog::equipmentName): String =
        if (isAvailable) "Available here" else "Needs: " + missing.joinToString(", ") { equipmentName(it) }
}

object GuideOptionResolver {
    fun resolve(option: MovementGuideOption, movements: Map<String, MovementRef>, inventory: Set<String>): ResolvedGuideOption? {
        option.movementKey?.let { key ->
            val movement = movements[key] ?: return null
            return ResolvedGuideOption(
                title = movement.name,
                movementKey = key,
                needs = movement.requiredEquipmentKeys,
                missing = movement.requiredEquipmentKeys.filterNot { it in inventory },
            )
        }
        val text = option.text?.takeIf { it.isNotEmpty() } ?: return null
        val needs = option.needs.orEmpty()
        return ResolvedGuideOption(text, null, needs, needs.filterNot { it in inventory })
    }

    fun resolve(options: List<MovementGuideOption>, movements: Map<String, MovementRef>, inventory: Set<String>): List<ResolvedGuideOption> =
        options.mapNotNull { resolve(it, movements, inventory) }
}

/** Plain-language reason for an Adapted swap, built from the pattern and the gym's missing equipment. */
object AdaptationExplanation {
    fun sentence(
        renderedName: String,
        pattern: MovementPattern,
        originalRequiredEquipment: List<String>,
        inventory: Set<String>,
        substitutionNotes: String? = null,
        equipmentName: (String) -> String = SeedCatalog::equipmentName,
    ): String {
        val first = "$renderedName keeps the ${pattern.key} pattern."
        val missing = originalRequiredEquipment
            .filterNot { it in inventory }
            .map { lowercasedName(equipmentName(it)) }
        if (missing.isNotEmpty()) return "$first This gym has no ${joinedWithOr(missing)}."
        val notes = substitutionNotes?.trim().orEmpty()
        if (notes.isNotEmpty()) return "$first $notes."
        return first
    }

    /** Explanation for an adapted Today slot, or null when the planned movement is kept. */
    fun note(slot: AdaptedSlot, movements: Map<String, MovementRef>, inventory: Set<String>): String? {
        if (!slot.wasAdapted) return null
        if (slot.reason == AdaptationReason.TAKEN_THIS_SESSION) {
            return "${slot.renderedMovementName} keeps the ${slot.pattern} pattern. Taken this session: ${SessionOverlay.takenPhrase(slot.takenEquipmentKeys)}."
        }
        if (slot.reason == AdaptationReason.LIMITATION_FLAGS) {
            return "${slot.renderedMovementName} keeps the ${slot.pattern} pattern. Your flags asked to train around this movement. Slots are never dropped."
        }
        val notes = SeedCatalog.substitutions
            .filter { it.from == slot.originalMovementKey && it.to == slot.renderedMovementKey }
            .minByOrNull { it.priority }
            ?.notes
        return sentence(
            renderedName = slot.renderedMovementName,
            pattern = MovementPattern.from(slot.pattern),
            originalRequiredEquipment = movements[slot.originalMovementKey]?.requiredEquipmentKeys.orEmpty(),
            inventory = inventory,
            substitutionNotes = notes,
        )
    }

    fun joinedWithOr(items: List<String>): String = when (items.size) {
        0 -> ""
        1 -> items[0]
        2 -> "${items[0]} or ${items[1]}"
        else -> items.dropLast(1).joinToString(", ") + ", or " + items.last()
    }

    private fun lowercasedName(name: String): String =
        if (name == name.uppercase()) name else name.lowercase()
}
