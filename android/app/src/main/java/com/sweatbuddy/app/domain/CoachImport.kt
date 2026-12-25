package com.sweatbuddy.app.domain

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

@Serializable
data class CoachImportDocument(
    val format: String,
    val version: Int,
    val exportedAt: String? = null,
    val sourceLabel: String? = null,
    val workouts: List<CoachImportWorkout> = emptyList(),
    val gyms: List<CoachImportGym> = emptyList(),
) {
    companion object {
        const val EXPECTED_FORMAT = "garage.coach.import"
        const val SUPPORTED_VERSION = 1
    }
}

@Serializable
data class CoachImportWorkout(
    val id: String? = null,
    val title: String,
    val scheduledDate: String,
    val estimatedMinutes: Int,
    val methodologyKey: String? = null,
    val slots: List<CoachImportSlot> = emptyList(),
)

@Serializable
data class CoachImportSlot(
    val id: String? = null,
    val position: Int? = null,
    val movementKey: String,
    val movementName: String? = null,
    val pattern: String? = null,
    val prescription: String,
    val notes: String? = null,
)

@Serializable
data class CoachImportGym(
    val id: String? = null,
    val name: String,
    val templateKey: String? = null,
    val isDefault: Boolean? = null,
    val equipment: List<CoachImportEquipment>? = null,
)

@Serializable
data class CoachImportEquipment(
    val equipmentKey: String,
    val quantity: Int? = null,
    val enabled: Boolean? = null,
    val attributeUnit: String? = null,
    val attributeValues: List<Double>? = null,
)

enum class ConflictPolicy(val label: String, val detail: String) {
    SKIP(
        "Skip conflicts",
        "Keep your local workout/gym when it already exists. Only add new items.",
    ),
    REPLACE(
        "Replace conflicts",
        "Overwrite matching local workouts (same id or day) and gyms (same id or name). Completed sessions can be replaced too.",
    ),
}

data class ImportPreviewItem(
    val id: String,
    val title: String,
    val detail: String,
    val outcome: String,
)

data class ImportPreview(
    val document: CoachImportDocument,
    val items: List<ImportPreviewItem>,
    val warnings: List<String>,
    val insertWorkoutCount: Int,
    val replaceWorkoutCount: Int,
    val skipWorkoutCount: Int,
    val insertGymCount: Int,
    val replaceGymCount: Int,
    val skipGymCount: Int,
)

data class ImportApplyResult(
    val insertedWorkouts: Int,
    val replacedWorkouts: Int,
    val skippedWorkouts: Int,
    val insertedGyms: Int,
    val replacedGyms: Int,
    val skippedGyms: Int,
    val warnings: List<String>,
)

class CoachImportException(message: String) : Exception(message)

object CoachImportParser {
    private val json = Json {
        ignoreUnknownKeys = true
        isLenient = true
    }

    fun parse(raw: String): CoachImportDocument {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) {
            throw CoachImportException("Paste or choose a Sweat Buddy coach import JSON file.")
        }
        val document = try {
            json.decodeFromString(CoachImportDocument.serializer(), trimmed)
        } catch (error: Exception) {
            throw CoachImportException("Invalid JSON: ${error.message ?: "could not parse"}")
        }
        if (document.format != CoachImportDocument.EXPECTED_FORMAT) {
            throw CoachImportException(
                "Unsupported format “${document.format}”. Expected ${CoachImportDocument.EXPECTED_FORMAT}.",
            )
        }
        if (document.version != CoachImportDocument.SUPPORTED_VERSION) {
            throw CoachImportException(
                "Unsupported version ${document.version}. This build reads version ${CoachImportDocument.SUPPORTED_VERSION}.",
            )
        }
        return document
    }
}
