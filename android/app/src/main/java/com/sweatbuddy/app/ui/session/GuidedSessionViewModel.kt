package com.sweatbuddy.app.ui.session

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.sweatbuddy.app.SweatBuddyApp
import com.sweatbuddy.app.data.GuidedEvent
import com.sweatbuddy.app.data.GuidedSessionState
import com.sweatbuddy.app.data.LogDraft
import com.sweatbuddy.app.data.SlotLogDraft
import com.sweatbuddy.app.domain.EffortScale
import com.sweatbuddy.app.domain.GymInventoryProfile
import com.sweatbuddy.app.domain.LastTimeHint
import com.sweatbuddy.app.domain.SetEntry
import com.sweatbuddy.app.domain.SetKind
import com.sweatbuddy.app.domain.TrainingMethodology
import com.sweatbuddy.app.domain.ConditioningEvent
import com.sweatbuddy.app.domain.ConditioningRun
import com.sweatbuddy.app.domain.ConditioningTimer
import com.sweatbuddy.app.domain.PaidFeature
import com.sweatbuddy.app.domain.WeightUnit
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

data class GuidedUiState(
    val workoutId: String,
    val title: String,
    val methodology: TrainingMethodology,
    val draft: LogDraft,
    val hints: Map<Int, LastTimeHint>,
    val effortScale: EffortScale,
    val plateProfiles: Map<String, GymInventoryProfile>,
)

/** Guided session state on top of the Log draft, with a ticker for the rest and work timers. */
class GuidedSessionViewModel(application: Application) : AndroidViewModel(application) {
    private val app = application as SweatBuddyApp
    private val setLog = app.setLog
    private val repo = app.repository

    private val _state = MutableStateFlow<GuidedUiState?>(null)
    val state: StateFlow<GuidedUiState?> = _state

    private val _now = MutableStateFlow(nowSeconds())
    val now: StateFlow<Double> = _now

    private val _events = MutableSharedFlow<GuidedEvent>(extraBufferCapacity = 4)
    val events: SharedFlow<GuidedEvent> = _events

    private val _conditioningEvents = MutableSharedFlow<ConditioningEvent>(extraBufferCapacity = 4)
    val conditioningEvents: SharedFlow<ConditioningEvent> = _conditioningEvents

    private var ticker: Job? = null
    private var autosave: Job? = null
    private var published: GuidedNotificationContent? = null

    init {
        viewModelScope.launch {
            app.guided.changes.collect { workoutId ->
                if (_state.value?.workoutId == workoutId) load(workoutId)
            }
        }
    }

    fun open(workoutId: String) {
        viewModelScope.launch { load(workoutId) }
        if (ticker?.isActive != true) {
            ticker = viewModelScope.launch {
                while (isActive) {
                    tick()
                    delay(TICK_MS)
                }
            }
        }
    }

    /** Re-reads the draft after Equipment taken rewrote it, keeping guided progress. */
    fun reload() {
        val id = _state.value?.workoutId ?: return
        viewModelScope.launch { load(id) }
    }

    /** Writes the draft now; call before another screen reads it (Log, Equipment taken). */
    fun flush() {
        autosave?.cancel()
        val current = _state.value ?: return
        viewModelScope.launch { setLog.saveDraft(current.workoutId, current.draft) }
    }

    fun close() {
        flush()
        ticker?.cancel()
        ticker = null
        published = null
        cues?.release()
        cues = null
        _state.value = null
    }

    /** After notification permission is granted, show the ongoing notification for the current state. */
    fun republish() {
        published = null
        _state.value?.let { publishIfChanged(it) }
    }

    fun primaryAction() {
        val current = _state.value ?: return
        val draft = current.draft
        if (GuidedSessionState.isFinished(draft)) return
        val slotIndex = GuidedSessionState.currentSlotIndex(draft)
        val setIndex = GuidedSessionState.currentSetIndex(draft)
        val set = if (slotIndex != null && setIndex != null) draft.slots[slotIndex].sets[setIndex] else null
        val timed = set != null && set.kind == SetKind.TIME && (set.durationSeconds ?: 0) > 0
        val progress = GuidedSessionState.progress(draft)
        if (timed && progress.workEndsAt == null && progress.workCountdownEndsAt == null) {
            val cueSettings = timerCues()
            edit { GuidedSessionState.startWork(it, nowSeconds(), cueSettings.resolvedCountdownSeconds) }
            startTimedCues(set.durationSeconds ?: 0, cueSettings)
        } else {
            if (progress.workEndsAt != null || progress.workCountdownEndsAt != null) {
                cues?.stop(TimerCueLane.TIMED_SET)
            }
            edit { GuidedSessionState.completeSet(it, current.methodology, nowSeconds()) }
        }
    }

    fun toggleSet(slotId: String, setId: String) {
        val draft = _state.value?.draft
        val progress = draft?.let { GuidedSessionState.progress(it) }
        val completingCurrent = draft?.slots?.firstOrNull { it.id == slotId }?.sets?.firstOrNull { it.id == setId }?.isCompleted == false
        if (completingCurrent && (progress?.workEndsAt != null || progress?.workCountdownEndsAt != null)) {
            cues?.stop(TimerCueLane.TIMED_SET)
        }
        edit { GuidedSessionState.toggleSet(it, slotId, setId, methodology(), nowSeconds()) }
    }

    fun skipRest() = edit { GuidedSessionState.skipRest(it) }

    fun adjustRest(delta: Int) = edit { GuidedSessionState.adjustRest(it, delta, methodology(), nowSeconds()) }

    fun stopWork() {
        cues?.stop(TimerCueLane.TIMED_SET)
        edit { GuidedSessionState.stopWork(it) }
    }

    fun skipWorkCountdown() {
        val cueSettings = timerCues()
        edit { GuidedSessionState.skipWorkCountdown(it, nowSeconds()) }
        val seconds = currentTimedSeconds()
        if (seconds > 0) startTimedCues(seconds, cueSettings, countdownSeconds = 0)
    }

    fun skipConditioningCountdown() {
        val current = _state.value ?: return
        val run = current.draft.conditioning ?: return
        if (run.phase != com.sweatbuddy.app.domain.ConditioningPhase.COUNTDOWN) return
        val started = ConditioningTimer.skipCountdown(run, nowSeconds())
        edit { it.copy(conditioning = started) }
        val cueSettings = timerCues()
        player().start(
            com.sweatbuddy.app.domain.TimerCueScheduler.conditioningSchedule(started, cueSettings, 0),
            cueSettings,
            lane = TimerCueLane.CONDITIONING,
        )
    }

    fun goTo(index: Int) {
        cues?.stop(TimerCueLane.TIMED_SET)
        edit { GuidedSessionState.goTo(it, index) }
    }

    fun setConditioning(run: ConditioningRun) = edit { it.copy(conditioning = run.copy(phase = com.sweatbuddy.app.domain.ConditioningPhase.IDLE)) }

    fun startConditioning() {
        if (!app.entitlements.canUse(PaidFeature.CONDITIONING_TIMERS)) {
            app.entitlements.request(PaidFeature.CONDITIONING_TIMERS)
            return
        }
        val current = _state.value ?: return
        var run = current.draft.conditioning ?: ConditioningRun()
        if (run.mode == com.sweatbuddy.app.domain.ConditioningMode.STATION_ROTATION) {
            run = run.copy(
                stationNames = current.draft.slots.map { it.movementName },
                workSeconds = ConditioningTimer.STATION_WORK_SECONDS,
                restSeconds = ConditioningTimer.STATION_REST_SECONDS,
            )
        }
        val cueSettings = timerCues()
        val started = ConditioningTimer.begin(run, nowSeconds(), cueSettings.resolvedCountdownSeconds)
        edit { it.copy(conditioning = started) }
        player().start(
            com.sweatbuddy.app.domain.TimerCueScheduler.conditioningSchedule(
                started,
                cueSettings,
                cueSettings.resolvedCountdownSeconds,
            ),
            cueSettings,
            lane = TimerCueLane.CONDITIONING,
        )
    }

    fun roundDone() = edit { draft ->
        val run = draft.conditioning ?: return@edit draft
        val (next, applied) = ConditioningTimer.roundDone(run, run.completedRounds)
        if (applied) draft.copy(conditioning = next) else draft
    }

    fun finishConditioning() = edit { draft ->
        val run = draft.conditioning ?: return@edit draft
        cues?.stop(TimerCueLane.CONDITIONING)
        draft.copy(conditioning = ConditioningTimer.finishForTime(run, nowSeconds()))
    }

    fun savePartialReps(reps: Int) = edit { draft ->
        val run = draft.conditioning ?: return@edit draft
        draft.copy(conditioning = ConditioningTimer.savePartialReps(run, reps, nowSeconds()))
    }

    fun stopConditioning() = edit { draft ->
        val run = draft.conditioning ?: return@edit draft
        cues?.stop(TimerCueLane.CONDITIONING)
        draft.copy(conditioning = ConditioningTimer.stop(run, nowSeconds()))
    }

    fun updateSet(position: Int, setId: String, transform: (SetEntry) -> SetEntry) = editSlot(position) { slot ->
        slot.copy(sets = slot.sets.map { if (it.id == setId) transform(it) else it })
    }

    fun deleteSet(position: Int, setId: String) = editSlot(position) { slot ->
        slot.copy(sets = slot.sets.filterNot { it.id == setId })
    }

    fun addSet(position: Int) = editSlot(position) { slot ->
        val last = slot.sets.lastOrNull()
        val next = last?.duplicated()?.copy(reps = if (last.kind == SetKind.REPS) last.reps else null)
            ?: SetEntry(kind = SetKind.REPS, loadUnit = slot.loadUnit)
        slot.copy(sets = slot.sets + next)
    }

    fun setUnit(position: Int, unit: WeightUnit) = editSlot(position) { slot ->
        slot.copy(loadUnit = unit.raw, sets = slot.sets.map { it.copy(loadUnit = unit.raw) })
    }

    private suspend fun load(workoutId: String) {
        val session = setLog.openSession(workoutId) ?: return
        val workout = repo.workoutSnapshot(workoutId) ?: return
        val draft = GuidedSessionState.start(session.draft)
        _state.value = GuidedUiState(
            workoutId = workoutId,
            title = workout.workout.title,
            methodology = workout.workout.methodology,
            draft = draft,
            hints = session.hints,
            effortScale = session.effortScale,
            plateProfiles = session.plateProfiles,
        )
        setLog.saveDraft(workoutId, draft)
        publishIfChanged(_state.value ?: return)
    }

    private fun tick() {
        val now = nowSeconds()
        _now.value = now
        val current = _state.value ?: return
        val (next, event) = GuidedSessionState.tick(current.draft, current.methodology, now)
        var draft = if (event == GuidedEvent.NONE) current.draft else next
        if (event != GuidedEvent.NONE) {
            replace(current.copy(draft = draft), debounce = false)
            _events.tryEmit(event)
        }
        val run = draft.conditioning ?: return
        val conditioning = ConditioningTimer.tick(run, now)
        if (conditioning.event == ConditioningEvent.NONE) return
        draft = draft.copy(conditioning = conditioning.run)
        replace((_state.value ?: current).copy(draft = draft), debounce = false)
        if (conditioning.event != ConditioningEvent.NONE) _conditioningEvents.tryEmit(conditioning.event)
    }

    private var cues: TimerCuePlayer? = null

    private fun player(): TimerCuePlayer = cues ?: TimerCuePlayer(getApplication()).also { cues = it }

    private fun timerCues(): com.sweatbuddy.app.domain.TimerCueSettings =
        // Settings are read from the last Today refresh stored on the app repository cache if present.
        cueSettings

    var cueSettings: com.sweatbuddy.app.domain.TimerCueSettings = com.sweatbuddy.app.domain.TimerCueSettings.DEFAULT

    private fun currentTimedSeconds(): Int {
        val draft = _state.value?.draft ?: return 0
        val slotIndex = GuidedSessionState.currentSlotIndex(draft) ?: return 0
        val setIndex = GuidedSessionState.currentSetIndex(draft) ?: return 0
        return draft.slots[slotIndex].sets[setIndex].durationSeconds ?: 0
    }

    private fun startTimedCues(
        workSeconds: Int,
        settings: com.sweatbuddy.app.domain.TimerCueSettings,
        countdownSeconds: Int = settings.resolvedCountdownSeconds,
    ) {
        player().start(
            com.sweatbuddy.app.domain.TimerCueScheduler.timedSetSchedule(workSeconds, settings, countdownSeconds),
            settings,
            lane = TimerCueLane.TIMED_SET,
        )
    }

    private fun methodology(): TrainingMethodology = _state.value?.methodology ?: TrainingMethodology.DEFAULT

    private fun editSlot(position: Int, transform: (SlotLogDraft) -> SlotLogDraft) = edit { draft ->
        draft.copy(slots = draft.slots.map { if (it.position == position) transform(it) else it })
    }

    private fun edit(transform: (LogDraft) -> LogDraft) {
        val current = _state.value ?: return
        replace(current.copy(draft = transform(current.draft)), debounce = true)
    }

    private fun replace(next: GuidedUiState, debounce: Boolean) {
        _state.value = next
        publishIfChanged(next)
        autosave?.cancel()
        autosave = viewModelScope.launch {
            if (debounce) delay(AUTOSAVE_DELAY_MS)
            setLog.saveDraft(next.workoutId, next.draft)
        }
    }

    /** Ongoing notification and rest alarm, only when what they show changed (not on every keystroke). */
    private fun publishIfChanged(state: GuidedUiState) {
        val content = GuidedNotificationContent.from(state.title, state.draft)
        if (content == published) return
        published = content
        app.guided.publish(state.workoutId, state.title, state.draft)
    }

    private companion object {
        const val TICK_MS = 500L
        const val AUTOSAVE_DELAY_MS = 300L

        fun nowSeconds(): Double = System.currentTimeMillis() / 1000.0
    }
}
