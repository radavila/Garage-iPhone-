package com.sweatbuddy.app.ui.progress

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.sweatbuddy.app.SweatBuddyApp
import com.sweatbuddy.app.data.ProgressSnapshot
import com.sweatbuddy.app.domain.EffortScale
import com.sweatbuddy.app.domain.ProgressBoardRow
import com.sweatbuddy.app.domain.ProgressFilter
import com.sweatbuddy.app.domain.ProgressGymOption
import com.sweatbuddy.app.domain.ProgressMovementDetail
import com.sweatbuddy.app.domain.ProgressService
import com.sweatbuddy.app.domain.ProgressSession
import com.sweatbuddy.app.domain.ProgressRPEMovement
import com.sweatbuddy.app.domain.ProgressRPEWeek
import com.sweatbuddy.app.domain.ProgressVolumeWeek
import com.sweatbuddy.app.domain.ProgressWeekGroup
import com.sweatbuddy.app.domain.ProgressWeekSummary
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import java.time.ZoneId

data class ProgressUiState(
    val loaded: Boolean = false,
    val hasLogs: Boolean = false,
    val filter: ProgressFilter = ProgressFilter(),
    val gymNames: Map<String, String> = emptyMap(),
    val effortScale: EffortScale = EffortScale.DEFAULT,
    val gymOptions: List<ProgressGymOption> = emptyList(),
    val summary: ProgressWeekSummary? = null,
    val filtered: List<ProgressSession> = emptyList(),
    val board: List<ProgressBoardRow> = emptyList(),
    val volume: List<ProgressVolumeWeek> = emptyList(),
    val rpeWeeks: List<ProgressRPEWeek> = emptyList(),
    val rpeMovements: List<ProgressRPEMovement> = emptyList(),
    val history: List<ProgressWeekGroup> = emptyList(),
) {
    val filterLabel: String
        get() {
            val gym = gymOptions.firstOrNull { it.filter == filter.gym }?.label ?: "All gyms"
            return listOfNotNull(gym, filter.range.label, filter.pattern?.label).joinToString(" · ")
        }
}

/** Progress tab state. Read-only: rebuilds from Room whenever a session result is saved. */
class ProgressViewModel(application: Application) : AndroidViewModel(application) {
    private val repo = (application as SweatBuddyApp).progress
    private val snapshot = MutableStateFlow<ProgressSnapshot?>(null)
    private val filter = MutableStateFlow(ProgressFilter())

    val state: StateFlow<ProgressUiState> = combine(snapshot, filter, ::build)
        .stateIn(viewModelScope, SharingStarted.Eagerly, ProgressUiState())

    init {
        viewModelScope.launch {
            repo.observeResults().collectLatest { snapshot.value = repo.snapshot(it) }
        }
    }

    fun setFilter(next: ProgressFilter) {
        filter.value = next
    }

    fun session(id: String): ProgressSession? = snapshot.value?.sessions?.firstOrNull { it.id == id }

    /** Uses the filtered logs first, so the chart follows the gym filter, then all logs. */
    fun detail(movementKey: String): ProgressMovementDetail? {
        val snap = snapshot.value ?: return null
        return ProgressService.detail(movementKey, state.value.filtered, snap.barbellKeys)
            ?: ProgressService.detail(movementKey, snap.sessions, snap.barbellKeys)
    }

    private fun build(snap: ProgressSnapshot?, filter: ProgressFilter): ProgressUiState {
        if (snap == null) return ProgressUiState(filter = filter)
        val now = System.currentTimeMillis()
        val zone = ZoneId.systemDefault()
        val filtered = ProgressService.apply(filter, snap.sessions, snap.gymNames.keys, now, zone)
        return ProgressUiState(
            loaded = true,
            hasLogs = snap.sessions.isNotEmpty(),
            filter = filter,
            gymNames = snap.gymNames,
            effortScale = snap.effortScale,
            gymOptions = ProgressService.gymOptions(snap.sessions, snap.gymNames),
            summary = ProgressService.weekSummary(snap.sessions, snap.planned, now, zone),
            filtered = filtered,
            board = ProgressService.board(filtered, snap.barbellKeys),
            volume = ProgressService.weeklyVolume(filtered, filter.range.start(now, zone), now, zone),
            rpeWeeks = ProgressService.weeklyRPE(filtered, filter.range.start(now, zone), now, zone),
            rpeMovements = ProgressService.rpeByMovement(filtered),
            history = ProgressService.history(filtered, zone),
        )
    }
}
