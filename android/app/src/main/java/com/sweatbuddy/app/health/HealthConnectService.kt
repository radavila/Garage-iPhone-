package com.sweatbuddy.app.health

import android.content.Context
import android.os.Build
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.ActiveCaloriesBurnedRecord
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import com.sweatbuddy.app.domain.TrainingMethodology
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit

enum class HealthAvailability {
    UNAVAILABLE,
    AVAILABLE,
}

enum class HealthWritePhase {
    NOT_CONNECTED,
    DENIED,
    AUTHORIZED,
}

data class RecentHealthWorkout(
    val id: String,
    val name: String,
    val activityLabel: String,
    val durationMinutes: Int,
    val sourceName: String,
)

data class HealthSnapshot(
    val exerciseMinutesToday: Int? = null,
    val activeEnergyKcalToday: Double? = null,
    val recentWorkouts: List<RecentHealthWorkout> = emptyList(),
)

data class HealthUiState(
    val availability: HealthAvailability = HealthAvailability.UNAVAILABLE,
    val writePhase: HealthWritePhase = HealthWritePhase.NOT_CONNECTED,
    val unavailableDetail: String = "",
    val lastError: String? = null,
    val snapshot: HealthSnapshot = HealthSnapshot(),
)

class HealthConnectService(private val context: Context) {
    val writePermission: String = HealthPermission.getWritePermission(ExerciseSessionRecord::class)
    val readExercisePermission: String = HealthPermission.getReadPermission(ExerciseSessionRecord::class)
    val readCaloriesPermission: String = HealthPermission.getReadPermission(ActiveCaloriesBurnedRecord::class)

    val requestedPermissions: Set<String> = setOf(
        writePermission,
        readExercisePermission,
        readCaloriesPermission,
    )

    fun sdkStatus(): Int = HealthConnectClient.getSdkStatus(context)

    fun availability(): HealthAvailability {
        if (Build.VERSION.SDK_INT < 28) return HealthAvailability.UNAVAILABLE
        return if (sdkStatus() == HealthConnectClient.SDK_AVAILABLE) {
            HealthAvailability.AVAILABLE
        } else {
            HealthAvailability.UNAVAILABLE
        }
    }

    fun unavailableDetail(): String {
        return when {
            Build.VERSION.SDK_INT < 28 ->
                "Health Connect isn’t available on this device. Training and logging still work."
            sdkStatus() == HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED ->
                "Health Connect isn’t available on this device. On Android 9 through 13, install or update the Health Connect app."
            else ->
                "Health Connect isn’t available on this device. On Android 9 through 13, install or update the Health Connect app."
        }
    }

    private fun clientOrNull(): HealthConnectClient? {
        if (availability() != HealthAvailability.AVAILABLE) return null
        return try {
            HealthConnectClient.getOrCreate(context)
        } catch (_: Exception) {
            null
        }
    }

    suspend fun refresh(): HealthUiState {
        val available = availability()
        if (available != HealthAvailability.AVAILABLE) {
            return HealthUiState(
                availability = HealthAvailability.UNAVAILABLE,
                writePhase = HealthWritePhase.DENIED,
                unavailableDetail = unavailableDetail(),
            )
        }
        val client = clientOrNull()
            ?: return HealthUiState(
                availability = HealthAvailability.UNAVAILABLE,
                writePhase = HealthWritePhase.DENIED,
                unavailableDetail = unavailableDetail(),
            )
        val granted = try {
            client.permissionController.getGrantedPermissions()
        } catch (error: Exception) {
            return HealthUiState(
                availability = HealthAvailability.AVAILABLE,
                writePhase = HealthWritePhase.NOT_CONNECTED,
                lastError = error.message,
            )
        }
        val writeGranted = granted.contains(writePermission)
        val phase = if (writeGranted) HealthWritePhase.AUTHORIZED else HealthWritePhase.NOT_CONNECTED
        val snapshot = if (granted.contains(readExercisePermission) || granted.contains(readCaloriesPermission)) {
            readSnapshot(client, granted)
        } else {
            HealthSnapshot()
        }
        return HealthUiState(
            availability = HealthAvailability.AVAILABLE,
            writePhase = phase,
            snapshot = snapshot,
        )
    }

    suspend fun markDeniedIfNeeded(granted: Set<String>, previouslyRequested: Boolean): HealthWritePhase {
        if (granted.contains(writePermission)) return HealthWritePhase.AUTHORIZED
        return if (previouslyRequested) HealthWritePhase.DENIED else HealthWritePhase.NOT_CONNECTED
    }

    suspend fun saveCompletedSession(
        workoutTitle: String,
        methodology: TrainingMethodology,
        estimatedMinutes: Int,
        completedAtMillis: Long,
        sessionResultId: String,
        existingRecordId: String?,
    ): Pair<String?, String?> {
        if (!existingRecordId.isNullOrBlank()) return existingRecordId to null
        val client = clientOrNull() ?: return null to null
        val granted = try {
            client.permissionController.getGrantedPermissions()
        } catch (error: Exception) {
            return null to error.message
        }
        if (!granted.contains(writePermission)) return null to null

        val end = Instant.ofEpochMilli(completedAtMillis)
        val durationMinutes = maxOf(estimatedMinutes, 1).toLong()
        val start = end.minus(durationMinutes, ChronoUnit.MINUTES)
        val zone = ZoneId.systemDefault().rules.getOffset(end)
        val record = ExerciseSessionRecord(
            startTime = start,
            startZoneOffset = zone,
            endTime = end,
            endZoneOffset = zone,
            metadata = Metadata.manualEntry(clientRecordId = sessionResultId),
            exerciseType = exerciseType(methodology),
            title = workoutTitle,
        )
        return try {
            val response = client.insertRecords(listOf(record))
            val id = response.recordIdsList.firstOrNull()
            id to null
        } catch (error: Exception) {
            null to (error.message ?: "Could not save the workout to Health Connect.")
        }
    }

    private suspend fun readSnapshot(client: HealthConnectClient, granted: Set<String>): HealthSnapshot {
        val zone = ZoneId.systemDefault()
        val startOfDay = LocalDate.now(zone).atStartOfDay(zone).toInstant()
        val now = Instant.now()
        var exerciseMinutes: Int? = null
        var calories: Double? = null
        var recent = emptyList<RecentHealthWorkout>()

        if (granted.contains(readExercisePermission)) {
            try {
                val aggregate = client.aggregate(
                    AggregateRequest(
                        metrics = setOf(ExerciseSessionRecord.EXERCISE_DURATION_TOTAL),
                        timeRangeFilter = TimeRangeFilter.between(startOfDay, now),
                    ),
                )
                exerciseMinutes = aggregate[ExerciseSessionRecord.EXERCISE_DURATION_TOTAL]?.toMinutes()?.toInt()
            } catch (_: Exception) {
                exerciseMinutes = null
            }
            try {
                val from = now.minus(14, ChronoUnit.DAYS)
                val response = client.readRecords(
                    ReadRecordsRequest(
                        recordType = ExerciseSessionRecord::class,
                        timeRangeFilter = TimeRangeFilter.between(from, now),
                    ),
                )
                recent = response.records
                    .sortedByDescending { it.endTime }
                    .take(8)
                    .map { record ->
                        val minutes = ChronoUnit.MINUTES.between(record.startTime, record.endTime).toInt().coerceAtLeast(1)
                        RecentHealthWorkout(
                            id = record.metadata.id,
                            name = record.title ?: activityLabel(record.exerciseType),
                            activityLabel = activityLabel(record.exerciseType),
                            durationMinutes = minutes,
                            sourceName = record.metadata.dataOrigin.packageName,
                        )
                    }
            } catch (_: Exception) {
                recent = emptyList()
            }
        }

        if (granted.contains(readCaloriesPermission)) {
            try {
                val aggregate = client.aggregate(
                    AggregateRequest(
                        metrics = setOf(ActiveCaloriesBurnedRecord.ACTIVE_CALORIES_TOTAL),
                        timeRangeFilter = TimeRangeFilter.between(startOfDay, now),
                    ),
                )
                calories = aggregate[ActiveCaloriesBurnedRecord.ACTIVE_CALORIES_TOTAL]?.inKilocalories
            } catch (_: Exception) {
                calories = null
            }
        }

        return HealthSnapshot(exerciseMinutes, calories, recent)
    }

    companion object {
        fun exerciseType(methodology: TrainingMethodology): Int = when (methodology) {
            TrainingMethodology.STRENGTH,
            TrainingMethodology.HYPERTROPHY,
            TrainingMethodology.POWER,
            TrainingMethodology.GENERAL_CONDITIONING,
            -> ExerciseSessionRecord.EXERCISE_TYPE_STRENGTH_TRAINING
            TrainingMethodology.ENDURANCE -> ExerciseSessionRecord.EXERCISE_TYPE_OTHER_WORKOUT
            TrainingMethodology.HIIT_FAT_LOSS ->
                ExerciseSessionRecord.EXERCISE_TYPE_HIGH_INTENSITY_INTERVAL_TRAINING
        }

        fun activityLabel(type: Int): String = when (type) {
            ExerciseSessionRecord.EXERCISE_TYPE_STRENGTH_TRAINING -> "Strength"
            ExerciseSessionRecord.EXERCISE_TYPE_HIGH_INTENSITY_INTERVAL_TRAINING -> "HIIT"
            ExerciseSessionRecord.EXERCISE_TYPE_RUNNING -> "Run"
            ExerciseSessionRecord.EXERCISE_TYPE_BIKING -> "Bike"
            ExerciseSessionRecord.EXERCISE_TYPE_ROWING_MACHINE,
            ExerciseSessionRecord.EXERCISE_TYPE_ROWING,
            -> "Row"
            else -> "Workout"
        }
    }
}
