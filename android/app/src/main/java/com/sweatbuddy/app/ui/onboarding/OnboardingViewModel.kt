package com.sweatbuddy.app.ui.onboarding

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.sweatbuddy.app.SweatBuddyApp
import com.sweatbuddy.app.data.EquipmentCatalogEntity
import com.sweatbuddy.app.data.GymSnapshot
import com.sweatbuddy.app.domain.FitnessLevel
import com.sweatbuddy.app.domain.GymTemplateKey
import com.sweatbuddy.app.domain.OnboardingChoices
import com.sweatbuddy.app.domain.TimeBias
import com.sweatbuddy.app.domain.TrainingMethodology
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

enum class OnboardingStep(val title: String) {
    GOAL("Goal"),
    EXPERIENCE("Experience"),
    GYM("Where you train"),
    SCHEDULE("Schedule"),
    FLAGS("Train around"),
}

data class OnboardingUiState(
    /** Null until the settings row loads; true while first-run setup has not finished or been skipped. */
    val needsOnboarding: Boolean? = null,
    val rerun: Boolean = false,
    val step: OnboardingStep = OnboardingStep.GOAL,
    val choices: OnboardingChoices = OnboardingChoices(),
    val catalog: List<EquipmentCatalogEntity> = emptyList(),
    val existingGyms: List<GymSnapshot> = emptyList(),
    val showEquipment: Boolean = false,
    val saving: Boolean = false,
    val error: String? = null,
) {
    val visible: Boolean get() = needsOnboarding == true || rerun
}

class OnboardingViewModel(application: Application) : AndroidViewModel(application) {
    private val app = application as SweatBuddyApp
    private val training = app.repository
    private val onboarding = app.onboarding

    private val _state = MutableStateFlow(OnboardingUiState())
    val state: StateFlow<OnboardingUiState> = _state

    init {
        viewModelScope.launch {
            training.settings.collect { settings ->
                if (settings != null) {
                    _state.update { it.copy(needsOnboarding = !settings.hasCompletedOnboarding) }
                }
            }
        }
        viewModelScope.launch {
            training.catalog.collect { rows -> _state.update { it.copy(catalog = rows) } }
        }
    }

    fun selectGoal(methodology: TrainingMethodology) = updateChoices { it.copy(methodology = methodology) }

    fun selectFitness(level: FitnessLevel) = updateChoices { it.copy(fitnessLevel = level) }

    fun setGymName(name: String) = updateChoices { it.copy(gymName = name) }

    fun selectTemplate(template: GymTemplateKey) = updateChoices { it.withTemplate(template) }

    fun toggleEquipment(key: String) = updateChoices { it.toggleEquipment(key) }

    fun selectExistingGym(id: String?) = updateChoices { it.copy(existingGymId = id) }

    fun setDays(days: Int) = updateChoices { it.copy(trainingDaysPerWeek = days) }

    fun setTimeBias(bias: TimeBias) = updateChoices { it.copy(timeBias = bias) }

    fun setLimitationFlags(flags: Set<com.sweatbuddy.app.domain.LimitationFlag>) =
        updateChoices { it.copy(limitationFlags = flags) }

    fun toggleEquipmentCheck() = _state.update { it.copy(showEquipment = !it.showEquipment) }

    fun next() = move(1)

    fun back() = move(-1)

    private fun move(delta: Int) {
        _state.update { current ->
            val index = (current.step.ordinal + delta).coerceIn(0, OnboardingStep.entries.lastIndex)
            current.copy(step = OnboardingStep.entries[index], error = null)
        }
    }

    /** More → Run setup again: prefill from current settings and the active gym. */
    fun startRerun() {
        viewModelScope.launch {
            val gyms = training.gymSnapshots().sortedBy { it.gym.name.lowercase() }
            val today = training.todayState()
            val current = today.settings
            _state.update {
                it.copy(
                    rerun = true,
                    step = OnboardingStep.GOAL,
                    existingGyms = gyms,
                    showEquipment = false,
                    error = null,
                    choices = OnboardingChoices(
                        methodology = current.methodology,
                        fitnessLevel = current.fitnessLevel,
                        timeBias = current.defaultTimeBiasValue,
                        trainingDaysPerWeek = if (current.trainingDaysPerWeek > 0) current.trainingDaysPerWeek else 3,
                        existingGymId = today.activeGym?.gym?.id,
                        limitationFlags = current.limitationFlags,
                    ),
                )
            }
        }
    }

    fun cancelRerun() = _state.update { OnboardingUiState(needsOnboarding = it.needsOnboarding, catalog = it.catalog) }

    fun skip(onDone: () -> Unit) {
        viewModelScope.launch {
            onboarding.skip()
            reset()
            onDone()
        }
    }

    fun finish(onDone: () -> Unit) {
        if (_state.value.saving) return
        _state.update { it.copy(saving = true, error = null) }
        viewModelScope.launch {
            try {
                onboarding.finish(_state.value.choices)
                reset()
                onDone()
            } catch (error: Exception) {
                _state.update { it.copy(saving = false, error = error.message) }
            }
        }
    }

    private fun reset() = _state.update {
        OnboardingUiState(needsOnboarding = false, catalog = it.catalog)
    }

    private fun updateChoices(transform: (OnboardingChoices) -> OnboardingChoices) {
        _state.update { it.copy(choices = transform(it.choices)) }
    }
}
