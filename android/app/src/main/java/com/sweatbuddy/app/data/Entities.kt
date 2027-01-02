package com.sweatbuddy.app.data

import androidx.room.Entity
import androidx.room.ForeignKey
import androidx.room.Index
import androidx.room.PrimaryKey
import com.sweatbuddy.app.domain.EffortScale
import com.sweatbuddy.app.domain.EquipmentAttributeDefaults
import com.sweatbuddy.app.domain.EquipmentAttributeKind
import com.sweatbuddy.app.domain.EquipmentAttributeUnit
import com.sweatbuddy.app.domain.GymTemplateKey
import com.sweatbuddy.app.domain.MovementPattern
import com.sweatbuddy.app.domain.FitnessLevel
import com.sweatbuddy.app.domain.LoadBias
import com.sweatbuddy.app.domain.LoadFit
import com.sweatbuddy.app.domain.MethodologySource
import com.sweatbuddy.app.domain.TimeBias
import com.sweatbuddy.app.domain.TimeFit
import com.sweatbuddy.app.domain.TrainingMethodology
import com.sweatbuddy.app.domain.SetEntry
import com.sweatbuddy.app.domain.SetKind
import com.sweatbuddy.app.domain.WeightUnit
import org.json.JSONArray
import java.util.UUID

@Entity(tableName = "equipment_catalog")
data class EquipmentCatalogEntity(
    @PrimaryKey val key: String,
    val name: String,
    val category: String,
    val sortOrder: Int,
    val attributeKind: String,
    val defaultUnit: String,
)

@Entity(tableName = "movements")
data class MovementEntity(
    @PrimaryKey val key: String,
    val name: String,
    val pattern: String,
    val requiredEquipmentKeys: String,
    val sortOrder: Int,
) {
    fun equipmentList(): List<String> =
        if (requiredEquipmentKeys.isBlank()) emptyList() else requiredEquipmentKeys.split(",")

    fun isEquipped(inventory: Set<String>): Boolean =
        equipmentList().all { inventory.contains(it) }
}

@Entity(tableName = "user_settings")
data class UserSettingsEntity(
    @PrimaryKey val id: String = "default",
    val methodologyKey: String = TrainingMethodology.DEFAULT.key,
    val fitnessLevelKey: String = FitnessLevel.DEFAULT.key,
    val activeGymId: String? = null,
    val healthSyncEnabled: Boolean = false,
    val updatedAt: Long = System.currentTimeMillis(),
    /** Set when first-run setup finishes or is skipped. Null means onboarding still shows. */
    val onboardingCompletedAt: Long? = null,
    /** Training days per week chosen in setup (2–6). 0 keeps the methodology's built-in week. */
    val trainingDaysPerWeek: Int = 0,
    /** Time bias applied to newly generated days. */
    val defaultTimeBias: String = TimeBias.PLANNED.key,
    /** `rir` / `rpe` / `off` — how Log shows effort. Stored effort is always RPE. */
    val effortScaleKey: String = EffortScale.DEFAULT.key,
    /** Comma-separated limitation flag keys. Empty means none. */
    val limitationFlagKeys: String = "",
    /** Last-used Today scaling preset per gym (`gymId=preset` pairs). Empty means Rx. */
    val scalingPresetByGym: String = "",
    val timerCountdownEnabled: Boolean = true,
    val timerCountdownSeconds: Int = 10,
    val timerBeepsEnabled: Boolean = true,
    val timerVoiceEnabled: Boolean = true,
    val timerVoiceRate: Double = 1.0,
    val timerRespectSilentSwitch: Boolean = false,
) {
    val methodology: TrainingMethodology get() = TrainingMethodology.from(methodologyKey)
    val fitnessLevel: FitnessLevel get() = FitnessLevel.from(fitnessLevelKey)
    val defaultTimeBiasValue: TimeBias get() = TimeBias.from(defaultTimeBias)
    val hasCompletedOnboarding: Boolean get() = onboardingCompletedAt != null
    val effortScale: EffortScale get() = EffortScale.from(effortScaleKey)
    val limitationFlags: Set<com.sweatbuddy.app.domain.LimitationFlag>
        get() = com.sweatbuddy.app.domain.LimitationFlag.parse(limitationFlagKeys)
    val timerCueSettings: com.sweatbuddy.app.domain.TimerCueSettings
        get() = com.sweatbuddy.app.domain.TimerCueSettings(
            countdownEnabled = timerCountdownEnabled,
            countdownSeconds = timerCountdownSeconds,
            beepsEnabled = timerBeepsEnabled,
            voiceEnabled = timerVoiceEnabled,
            voiceRate = timerVoiceRate,
            respectSilentSwitch = timerRespectSilentSwitch,
        ).clamped()
}

@Entity(tableName = "workouts")
data class WorkoutEntity(
    @PrimaryKey val id: String,
    val title: String,
    val scheduledDate: Long,
    val estimatedMinutes: Int,
    val methodologyKey: String,
    val methodologySource: String = MethodologySource.SETTINGS.key,
    val timeBias: String = TimeBias.PLANNED.key,
    val loadBias: String = LoadBias.PRESCRIBED.key,
    val baseEstimatedMinutes: Int = 0,
    val fitnessLevelKey: String = FitnessLevel.DEFAULT.key,
    val isCompleted: Boolean = false,
    val completedAt: Long? = null,
    val startedAt: Long? = null,
    val createdAt: Long = System.currentTimeMillis(),
    /** JSON array of gym equipment keys taken for this session only (Equipment taken / Busy gym). */
    val unavailableEquipmentJson: String = "[]",
    /** Autosaved Log draft (`LogDraft` JSON). Written only through `SetLogDao`; cleared on Save or Skip. */
    val logDraftJson: String? = null,
    /** Warm-up check-off (`WarmUpLog` JSON). Independent of workout completion. */
    val warmUpJson: String? = null,
) {
    val unavailableEquipmentKeys: List<String> get() = decodeKeys(unavailableEquipmentJson)
    val isRestDay: Boolean get() = title.equals("Rest", ignoreCase = true)
    val methodology: TrainingMethodology get() = TrainingMethodology.from(methodologyKey)
    val methodologySourceValue: MethodologySource get() = MethodologySource.from(methodologySource)
    val timeBiasValue: TimeBias get() = TimeBias.from(timeBias)
    val loadBiasValue: LoadBias get() = LoadBias.from(loadBias)
    val fitnessLevel: FitnessLevel get() = FitnessLevel.from(fitnessLevelKey)
    val canEditScale: Boolean get() = !isCompleted && !isRestDay && startedAt == null
    val canSwapEquipment: Boolean get() = !isCompleted && !isRestDay

    companion object {
        fun encodeKeys(keys: List<String>): String {
            val array = JSONArray()
            keys.forEach { array.put(it) }
            return array.toString()
        }

        fun decodeKeys(json: String): List<String> = try {
            val array = JSONArray(json)
            (0 until array.length()).mapNotNull { array.optString(it).takeIf(String::isNotBlank) }
        } catch (_: Exception) {
            emptyList()
        }
    }
}

@Entity(
    tableName = "workout_slots",
    foreignKeys = [
        ForeignKey(
            entity = WorkoutEntity::class,
            parentColumns = ["id"],
            childColumns = ["workoutId"],
            onDelete = ForeignKey.CASCADE,
        ),
    ],
    indices = [Index("workoutId")],
)
data class WorkoutSlotEntity(
    @PrimaryKey val id: String,
    val workoutId: String,
    val position: Int,
    val movementKey: String,
    val movementName: String,
    val pattern: String,
    val prescription: String,
    val basePrescription: String = "",
    val notes: String = "",
)

@Entity(tableName = "session_results")
data class SessionResultEntity(
    @PrimaryKey val id: String,
    val workoutId: String,
    val score: Int,
    val loggedAt: Long,
    val notes: String = "",
    val gymId: String? = null,
    val healthConnectRecordId: String? = null,
    val startedAt: Long? = null,
    val endedAt: Long? = null,
    val durationSeconds: Int? = null,
    val timeDomain: String? = null,
    val plannedMinutes: Int? = null,
    val timeBias: String? = null,
    val loadBias: String? = null,
    val fitnessLevelKey: String? = null,
    val methodologyKey: String? = null,
    val timeFit: String? = null,
    val loadFit: String? = null,
    /** `none` / `partial` / `completed` / `skipped`. Missing warm-up is never a missed workout. */
    val warmUpStatus: String? = null,
    val warmUpJson: String? = null,
    /** `intervals` / `asManyRounds` / `forTime` when a conditioning timer finished. */
    val conditioningMode: String? = null,
    val conditioningScore: String? = null,
    val conditioningJson: String? = null,
) {
    val scalingLine: String
        get() = "Time: ${TimeFit.from(timeFit).label} · Load: ${LoadFit.from(loadFit).label}"
}

@Entity(
    tableName = "slot_results",
    foreignKeys = [
        ForeignKey(
            entity = SessionResultEntity::class,
            parentColumns = ["id"],
            childColumns = ["sessionResultId"],
            onDelete = ForeignKey.CASCADE,
        ),
    ],
    indices = [Index("sessionResultId"), Index("movementKey")],
)
data class SlotResultEntity(
    @PrimaryKey val id: String,
    val sessionResultId: String,
    val position: Int,
    /** Movement the person performed (the adapted render). Older rows may hold the planned movement. */
    val movementKey: String,
    val movementName: String,
    val pattern: String,
    /** Summary generated from `set_results` for new logs; free text on older ones. */
    val loadText: String = "",
    val notes: String = "",
    val plannedMovementKey: String? = null,
    val plannedPrescription: String? = null,
)

@Entity(
    tableName = "set_results",
    foreignKeys = [
        ForeignKey(
            entity = SlotResultEntity::class,
            parentColumns = ["id"],
            childColumns = ["slotResultId"],
            onDelete = ForeignKey.CASCADE,
        ),
    ],
    indices = [Index("slotResultId")],
)
data class SetResultEntity(
    @PrimaryKey val id: String,
    val slotResultId: String,
    val setIndex: Int,
    val kind: String = SetKind.REPS.key,
    val reps: Int? = null,
    val loadValue: Double? = null,
    val loadUnit: String = WeightUnit.LB.raw,
    val durationSeconds: Int? = null,
    val distanceMeters: Double? = null,
    val rpe: Double? = null,
    val isCompleted: Boolean = true,
) {
    fun toEntry(): SetEntry = SetEntry(
        id = id,
        kind = SetKind.from(kind),
        reps = reps,
        loadValue = loadValue,
        loadUnit = loadUnit,
        durationSeconds = durationSeconds,
        distanceMeters = distanceMeters,
        rpe = rpe,
        isCompleted = isCompleted,
    )

    companion object {
        fun from(entry: SetEntry, slotResultId: String, index: Int) = SetResultEntity(
            id = UUID.randomUUID().toString(),
            slotResultId = slotResultId,
            setIndex = index,
            kind = entry.kind.key,
            reps = entry.reps,
            loadValue = entry.loadValue,
            loadUnit = entry.loadUnit,
            durationSeconds = entry.durationSeconds,
            distanceMeters = entry.distanceMeters,
            rpe = entry.rpe,
            isCompleted = entry.isCompleted,
        )
    }
}

@Entity(tableName = "gyms")
data class GymEntity(
    @PrimaryKey val id: String,
    val name: String,
    val templateKey: String? = null,
    val isDefault: Boolean = false,
    val createdAt: Long = System.currentTimeMillis(),
    val updatedAt: Long = System.currentTimeMillis(),
) {
    val template: GymTemplateKey? get() = GymTemplateKey.from(templateKey)
}

@Entity(
    tableName = "gym_equipment",
    foreignKeys = [
        ForeignKey(
            entity = GymEntity::class,
            parentColumns = ["id"],
            childColumns = ["gymId"],
            onDelete = ForeignKey.CASCADE,
        ),
    ],
    indices = [Index("gymId")],
)
data class GymEquipmentEntity(
    @PrimaryKey val id: String,
    val gymId: String,
    val equipmentKey: String,
    val quantity: Int = 1,
    val enabled: Boolean = true,
    val attributeUnit: String = EquipmentAttributeUnit.LB.raw,
    val attributeValuesJson: String = "[]",
) {
    val attributeKind: EquipmentAttributeKind
        get() = EquipmentAttributeDefaults.kind(equipmentKey)

    fun attributeValues(): List<Double> = decodeValues(attributeValuesJson)

    fun attributeSummary(): String? =
        EquipmentAttributeDefaults.formatSummary(
            attributeValues(),
            EquipmentAttributeUnit.from(attributeUnit) ?: EquipmentAttributeDefaults.unit(equipmentKey),
        )

    /** Bar weights stay empty, which plate math reads as the default bar for the gym's plate unit. */
    fun withDefaultsIfNeeded(): GymEquipmentEntity {
        if (attributeKind == EquipmentAttributeKind.NONE || attributeValues().isNotEmpty()) return this
        if (equipmentKey == EquipmentAttributeDefaults.BARBELL_KEY) return this
        return copy(
            attributeUnit = EquipmentAttributeDefaults.unit(equipmentKey).raw,
            attributeValuesJson = encodeValues(EquipmentAttributeDefaults.suggestedValues(equipmentKey)),
        )
    }

    companion object {
        fun encodeValues(values: List<Double>): String {
            val unique = values.filter { it > 0 }.distinct().sorted()
            val array = JSONArray()
            unique.forEach { array.put(it) }
            return array.toString()
        }

        fun decodeValues(json: String): List<Double> {
            return try {
                val array = JSONArray(json)
                buildList {
                    for (i in 0 until array.length()) {
                        val value = array.optDouble(i, Double.NaN)
                        if (!value.isNaN() && value > 0) add(value)
                    }
                }.distinct().sorted()
            } catch (_: Exception) {
                emptyList()
            }
        }
    }
}

@Entity(tableName = "substitutions")
data class SubstitutionEntity(
    @PrimaryKey val id: String,
    val fromMovementKey: String,
    val toMovementKey: String,
    val priority: Int,
    val notes: String,
)

fun MovementPattern.stored(): String = key
