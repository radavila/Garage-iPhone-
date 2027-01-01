package com.sweatbuddy.app.data

import com.sweatbuddy.app.domain.OnboardingChoices
import com.sweatbuddy.app.domain.TrainingDaySchedule
import java.util.UUID

/** First-run setup writes. Shared rule with iPhone `OnboardingService`. */
class OnboardingRepository(
    db: AppDatabase,
    private val training: TrainingRepository,
) {
    private val dao = db.dao()

    /** Skip keeps the pre-onboarding behavior: sample gyms and the General conditioning week. */
    suspend fun skip() = training.skipOnboarding()

    /** Saves the answers, creates (or reuses) the gym and makes it active, then generates the week. */
    suspend fun finish(choices: OnboardingChoices): GymEntity {
        val gyms = dao.gyms()
        val gym = choices.existingGymId?.let { id -> gyms.firstOrNull { it.id == id } }
            ?: insertGym(choices, makeDefault = gyms.isEmpty())
        val now = System.currentTimeMillis()
        val settings = dao.settings() ?: UserSettingsEntity()
        dao.upsertSettings(
            settings.copy(
                methodologyKey = choices.methodology.key,
                fitnessLevelKey = choices.fitnessLevel.key,
                trainingDaysPerWeek = TrainingDaySchedule.clamp(choices.trainingDaysPerWeek),
                defaultTimeBias = choices.timeBias.key,
                limitationFlagKeys = if (com.sweatbuddy.app.domain.LimitationAccess.isEnabled) {
                    com.sweatbuddy.app.domain.LimitationFlag.store(choices.limitationFlags)
                } else {
                    settings.limitationFlagKeys
                },
                activeGymId = gym.id,
                onboardingCompletedAt = now,
                updatedAt = now,
            ),
        )
        training.generateCurrentWeek()
        return gym
    }

    /** Template rows outside the selection stay as disabled rows; extra picks become enabled rows. */
    private suspend fun insertGym(choices: OnboardingChoices, makeDefault: Boolean): GymEntity {
        val gym = GymEntity(
            id = UUID.randomUUID().toString(),
            name = choices.resolvedGymName,
            templateKey = choices.template.key,
            isDefault = makeDefault,
        )
        val templateKeys = choices.template.equipmentKeys
        val keys = templateKeys + choices.equipmentKeys.filterNot { it in templateKeys }.sorted()
        val rows = keys.map { key ->
            GymEquipmentEntity(
                id = UUID.randomUUID().toString(),
                gymId = gym.id,
                equipmentKey = key,
                quantity = 1,
                enabled = key in choices.equipmentKeys,
            ).withDefaultsIfNeeded()
        }
        dao.upsertGym(gym)
        dao.upsertGymEquipment(rows)
        return gym
    }
}
