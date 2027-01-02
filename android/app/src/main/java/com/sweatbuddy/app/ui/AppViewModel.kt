package com.sweatbuddy.app.ui

import android.app.Application
import android.net.Uri
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.sweatbuddy.app.SweatBuddyApp
import com.sweatbuddy.app.data.GenerateApplyResult
import com.sweatbuddy.app.data.GeneratePreview
import com.sweatbuddy.app.data.GymSnapshot
import com.sweatbuddy.app.data.SlotLogDraft
import com.sweatbuddy.app.data.TodayState
import com.sweatbuddy.app.data.WeekDayState
import com.sweatbuddy.app.data.WorkoutSnapshot
import com.sweatbuddy.app.domain.CoachImportDocument
import com.sweatbuddy.app.domain.ConflictPolicy
import com.sweatbuddy.app.domain.EffortScale
import com.sweatbuddy.app.domain.GymTemplateKey
import com.sweatbuddy.app.domain.ImportApplyResult
import com.sweatbuddy.app.domain.ImportPreview
import com.sweatbuddy.app.domain.FitnessLevel
import com.sweatbuddy.app.domain.LoadBias
import com.sweatbuddy.app.domain.ScalingPreset
import com.sweatbuddy.app.domain.TimeBias
import com.sweatbuddy.app.domain.TrainingMethodology
import com.sweatbuddy.app.health.HealthUiState
import com.sweatbuddy.app.health.HealthWritePhase
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class AppUiState(
    val ready: Boolean = false,
    val today: TodayState? = null,
    val week: List<WeekDayState> = emptyList(),
    val gyms: List<GymSnapshot> = emptyList(),
    val health: HealthUiState = HealthUiState(),
    val healthRequested: Boolean = false,
    val showLoggedCard: Boolean = false,
    val showScalingResult: Boolean = false,
    val scalingLine: String? = null,
    val generatePreview: GeneratePreview? = null,
    val generateResult: GenerateApplyResult? = null,
    val generateError: String? = null,
    val importText: String = "",
    val importPolicy: ConflictPolicy = ConflictPolicy.SKIP,
    val importPreview: ImportPreview? = null,
    val importResult: ImportApplyResult? = null,
    val importError: String? = null,
    val logWorkout: WorkoutSnapshot? = null,
    val message: String? = null,
)

class AppViewModel(application: Application) : AndroidViewModel(application) {
    private val app = application as SweatBuddyApp
    private val repo = app.repository
    private val health = app.health
    private val busyGym = app.busyGym

    private val _state = MutableStateFlow(AppUiState())
    val state: StateFlow<AppUiState> = _state

    init {
        viewModelScope.launch {
            repo.seedIfNeeded()
            refresh()
            _state.update { it.copy(ready = true) }
        }
    }

    fun refresh() {
        viewModelScope.launch {
            val today = repo.todayState()
            val week = repo.weekDays()
            val gyms = repo.gymSnapshots().sortedWith(
                compareByDescending<GymSnapshot> { it.gym.isDefault }.thenBy { it.gym.name.lowercase() },
            )
            var healthState = health.refresh()
            if (_state.value.healthRequested &&
                healthState.writePhase != HealthWritePhase.AUTHORIZED &&
                healthState.availability == com.sweatbuddy.app.health.HealthAvailability.AVAILABLE
            ) {
                healthState = healthState.copy(writePhase = HealthWritePhase.DENIED)
            }
            _state.update {
                it.copy(today = today, week = week, gyms = gyms, health = healthState)
            }
        }
    }

    fun selectGym(id: String) {
        viewModelScope.launch {
            repo.setActiveGym(id)
            refresh()
        }
    }

    fun setMethodology(methodology: TrainingMethodology) {
        viewModelScope.launch {
            repo.setMethodology(methodology)
            refresh()
        }
    }

    fun setFitnessLevel(level: FitnessLevel) {
        viewModelScope.launch {
            repo.setFitnessLevel(level)
            refresh()
        }
    }

    fun setLimitationFlags(flags: Set<com.sweatbuddy.app.domain.LimitationFlag>) {
        viewModelScope.launch {
            repo.setLimitationFlags(flags)
            refresh()
        }
    }

    fun setTimeBias(workoutId: String, bias: TimeBias) {
        viewModelScope.launch {
            repo.setTimeBias(workoutId, bias)
            refresh()
        }
    }

    fun setLoadBias(workoutId: String, bias: LoadBias) {
        viewModelScope.launch {
            repo.setLoadBias(workoutId, bias)
            refresh()
        }
    }

    fun setScalingPreset(preset: ScalingPreset) {
        val gymId = _state.value.today?.activeGym?.gym?.id ?: return
        val workoutId = _state.value.today?.workout?.workout?.id
        viewModelScope.launch {
            repo.setScalingPreset(gymId, preset)
            if (workoutId != null) app.setLog.reconcileSavedDraft(workoutId)
            refresh()
        }
    }

    fun setMethodologyOverride(workoutId: String, methodology: TrainingMethodology?) {
        viewModelScope.launch {
            repo.setMethodologyOverride(workoutId, methodology)
            refresh()
        }
    }

    fun setTakenEquipment(workoutId: String, listedKeys: List<String>, taken: Set<String>) {
        val gymKeys = _state.value.today?.activeGym?.profile()?.enabledKeys ?: return
        viewModelScope.launch {
            busyGym.update(workoutId, listedKeys, taken, gymKeys)
            app.setLog.reconcileSavedDraft(workoutId)
            refresh()
        }
    }

    /** Start session: records the start once, like Log, so scale and methodology lock for the day. */
    fun saveWarmUp(workoutId: String, json: String?) {
        viewModelScope.launch {
            repo.saveWarmUp(workoutId, json)
            refresh()
        }
    }

    fun startSession(workoutId: String) {
        viewModelScope.launch {
            repo.markStarted(workoutId)
            refresh()
        }
    }

    fun openLog(workoutId: String) {
        viewModelScope.launch {
            repo.markStarted(workoutId)
            val workout = repo.workoutSnapshot(workoutId) ?: return@launch
            _state.update { it.copy(logWorkout = workout) }
        }
    }

    fun closeLog() {
        _state.update { it.copy(logWorkout = null) }
    }

    /** Score is optional: blank saves as 0, which means not scored. */
    fun saveLog(scoreText: String, skip: Boolean, drafts: List<SlotLogDraft>) {
        val workout = _state.value.logWorkout ?: return
        val score = scoreText.filter { it.isDigit() }.toIntOrNull()?.coerceIn(0, 100) ?: 0
        viewModelScope.launch {
            app.guided.stop()
            val (result, healthError) = repo.completeSession(
                workoutId = workout.workout.id,
                score = score,
                skipDetails = skip,
                drafts = drafts,
            )
            _state.update {
                it.copy(
                    logWorkout = null,
                    showLoggedCard = true,
                    showScalingResult = false,
                    scalingLine = result.scalingLine,
                    message = healthError,
                )
            }
            refresh()
        }
    }

    fun dismissLoggedCard() {
        _state.update { it.copy(showLoggedCard = false, showScalingResult = !it.scalingLine.isNullOrBlank()) }
    }

    fun dismissScalingResult() {
        _state.update { it.copy(showScalingResult = false, scalingLine = null) }
    }

    fun previewGenerate() {
        viewModelScope.launch {
            try {
                val preview = repo.previewGenerate()
                _state.update { it.copy(generatePreview = preview, generateError = null, generateResult = null) }
            } catch (error: Exception) {
                _state.update { it.copy(generateError = error.message, generatePreview = null) }
            }
        }
    }

    fun confirmGenerate() {
        viewModelScope.launch {
            try {
                val result = repo.generateCurrentWeek()
                val preview = repo.previewGenerate()
                _state.update { it.copy(generateResult = result, generatePreview = preview, generateError = null) }
                refresh()
            } catch (error: Exception) {
                _state.update { it.copy(generateError = error.message) }
            }
        }
    }

    fun clearGeneratePreview() {
        _state.update { it.copy(generatePreview = null) }
    }

    fun setImportText(text: String) {
        _state.update { it.copy(importText = text, importPreview = null, importResult = null, importError = null) }
    }

    fun setImportPolicy(policy: ConflictPolicy) {
        _state.update { it.copy(importPolicy = policy, importPreview = null, importResult = null) }
    }

    fun loadSampleImport() {
        val text = getApplication<Application>().assets.open("coach-import-sample.json")
            .bufferedReader().use { it.readText() }
        setImportText(text)
    }

    fun loadImportUri(uri: Uri) {
        viewModelScope.launch {
            try {
                val text = getApplication<Application>().contentResolver.openInputStream(uri)
                    ?.bufferedReader()?.use { it.readText() }
                    ?: throw IllegalStateException("Could not read the file as UTF-8 text.")
                setImportText(text)
                previewImport()
            } catch (error: Exception) {
                _state.update { it.copy(importError = error.message) }
            }
        }
    }

    fun previewImport() {
        viewModelScope.launch {
            try {
                val document = repo.parseCoachImport(_state.value.importText)
                val preview = repo.previewImport(document, _state.value.importPolicy)
                _state.update { it.copy(importPreview = preview, importError = null, importResult = null) }
            } catch (error: Exception) {
                _state.update { it.copy(importPreview = null, importError = error.message) }
            }
        }
    }

    fun confirmImport() {
        val preview = _state.value.importPreview ?: return
        viewModelScope.launch {
            try {
                val result = repo.applyImport(preview.document, _state.value.importPolicy)
                val next = repo.previewImport(preview.document, _state.value.importPolicy)
                _state.update { it.copy(importResult = result, importPreview = next, importError = null) }
                refresh()
            } catch (error: Exception) {
                _state.update { it.copy(importError = error.message) }
            }
        }
    }

    fun onHealthPermissionResult(granted: Set<String>) {
        viewModelScope.launch {
            _state.update { it.copy(healthRequested = true) }
            val writeGranted = granted.contains(health.writePermission)
            if (writeGranted) {
                repo.setHealthSync(true)
            }
            refresh()
        }
    }

    fun setEffortScale(scale: EffortScale) {
        viewModelScope.launch {
            app.setLog.setEffortScale(scale)
            refresh()
        }
    }

    fun setTimerCueSettings(settings: com.sweatbuddy.app.domain.TimerCueSettings) {
        viewModelScope.launch {
            repo.setTimerCueSettings(settings)
            refresh()
        }
    }

    fun setHealthSync(enabled: Boolean) {
        viewModelScope.launch {
            repo.setHealthSync(enabled)
            refresh()
        }
    }

    fun createGym(name: String, template: GymTemplateKey, onCreated: (String) -> Unit) {
        viewModelScope.launch {
            val gym = repo.createGym(name, template)
            refresh()
            onCreated(gym.id)
        }
    }

    fun renameGym(id: String, name: String) {
        viewModelScope.launch { repo.renameGym(id, name) }
    }

    fun deleteGym(id: String) {
        viewModelScope.launch {
            repo.deleteGym(id)
            refresh()
        }
    }

    fun setDefaultGym(id: String) {
        viewModelScope.launch {
            repo.setDefaultGym(id)
            refresh()
        }
    }

    fun prepareGymEditor(id: String) {
        viewModelScope.launch {
            repo.ensureCatalogCoverage(id)
            refresh()
        }
    }

    fun updateEquipment(row: com.sweatbuddy.app.data.GymEquipmentEntity) {
        viewModelScope.launch {
            repo.updateEquipment(row)
            refresh()
        }
    }
}
