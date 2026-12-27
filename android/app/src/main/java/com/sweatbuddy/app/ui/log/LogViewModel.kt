package com.sweatbuddy.app.ui.log

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.sweatbuddy.app.SweatBuddyApp
import com.sweatbuddy.app.data.LogDraft
import com.sweatbuddy.app.data.LogSession
import com.sweatbuddy.app.data.SlotLogDraft
import com.sweatbuddy.app.domain.SetEntry
import com.sweatbuddy.app.domain.SetKind
import com.sweatbuddy.app.domain.WeightUnit
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/** Log results state: set rows per slot, autosaved as a draft on the workout while the person types. */
class LogViewModel(application: Application) : AndroidViewModel(application) {
    private val setLog = (application as SweatBuddyApp).setLog

    private val _session = MutableStateFlow<LogSession?>(null)
    val session: StateFlow<LogSession?> = _session

    private var autosave: Job? = null

    fun open(workoutId: String) {
        if (_session.value?.workoutId == workoutId) return
        viewModelScope.launch {
            _session.value = setLog.openSession(workoutId)
        }
    }

    /** Stops pending autosaves; called before Save or Skip so a late write cannot follow the completion. */
    fun finish(): LogDraft? {
        autosave?.cancel()
        val draft = _session.value?.draft
        _session.value = null
        return draft
    }

    /** Close keeps the draft: write it now instead of waiting for the debounce. */
    fun close() {
        autosave?.cancel()
        val current = _session.value ?: return
        _session.value = null
        viewModelScope.launch { setLog.saveDraft(current.workoutId, current.draft) }
    }

    fun setScore(text: String) = edit { it.copy(scoreText = text.filter(Char::isDigit).take(3)) }

    fun setNotes(position: Int, notes: String) = editSlot(position) { it.copy(notes = notes) }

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

    fun copyLastSet(position: Int) = editSlot(position) { slot ->
        val last = slot.sets.lastOrNull() ?: return@editSlot slot
        slot.copy(sets = slot.sets + last.duplicated(completed = last.isCompleted))
    }

    fun toggleAllDone(position: Int) = editSlot(position) { slot ->
        val target = !(slot.sets.isNotEmpty() && slot.sets.all { it.isCompleted })
        slot.copy(sets = slot.sets.map { if (it.hasValue || !target) it.copy(isCompleted = target) else it })
    }

    fun fillFromLastTime(position: Int) {
        val hint = _session.value?.hints?.get(position) ?: return
        editSlot(position) { slot ->
            val unit = hint.sets.firstOrNull { it.loadValue != null }?.loadUnit ?: slot.loadUnit
            slot.copy(loadUnit = unit, sets = hint.sets.map { it.duplicated() })
        }
    }

    fun setUnit(position: Int, unit: WeightUnit) = editSlot(position) { slot ->
        slot.copy(loadUnit = unit.raw, sets = slot.sets.map { it.copy(loadUnit = unit.raw) })
    }

    private fun editSlot(position: Int, transform: (SlotLogDraft) -> SlotLogDraft) = edit { draft ->
        draft.copy(slots = draft.slots.map { if (it.position == position) transform(it) else it })
    }

    private fun edit(transform: (LogDraft) -> LogDraft) {
        val current = _session.value ?: return
        val next = current.copy(draft = transform(current.draft))
        _session.value = next
        autosave?.cancel()
        autosave = viewModelScope.launch {
            delay(AUTOSAVE_DELAY_MS)
            setLog.saveDraft(next.workoutId, next.draft)
        }
    }

    private companion object {
        const val AUTOSAVE_DELAY_MS = 300L
    }
}
