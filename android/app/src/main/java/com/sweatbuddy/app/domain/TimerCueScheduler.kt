package com.sweatbuddy.app.domain

/** Injected monotonic clock. Production uses `SystemClock.elapsedRealtime`. */
fun interface TimerCueClock {
    fun monotonicNow(): Double
}

enum class TimerTone { COUNTDOWN_BEEP, GO, WORK, REST, WARNING, BUZZER }

data class ScheduledTimerCue(
    val offset: Double,
    val tone: TimerTone?,
    val speech: String?,
    val announce: String,
    val id: String,
)

data class TimerCueSettings(
    val countdownEnabled: Boolean = true,
    val countdownSeconds: Int = 10,
    val beepsEnabled: Boolean = true,
    val voiceEnabled: Boolean = true,
    val voiceRate: Double = 1.0,
    val respectSilentSwitch: Boolean = false,
) {
    val resolvedCountdownSeconds: Int
        get() = if (!countdownEnabled) 0 else if (countdownSeconds == 5) 5 else 10

    fun clamped(): TimerCueSettings = copy(
        countdownSeconds = if (countdownSeconds == 5) 5 else 10,
        voiceRate = voiceRate.coerceIn(0.5, 1.5),
    )

    companion object {
        val DEFAULT = TimerCueSettings()
    }
}

/** Pure cue schedule. Same table as iPhone `TimerCueScheduler`. */
object TimerCueScheduler {
    const val LATE_GRACE = 0.75

    fun conditioningSchedule(run: ConditioningRun, settings: TimerCueSettings, countdownSeconds: Int): List<ScheduledTimerCue> {
        val cues = mutableListOf<ScheduledTimerCue>()
        var t = 0.0
        val ready = settings.clamped()
        if (countdownSeconds > 0) {
            cues += countdownCues(countdownSeconds, ready, 0.0)
            t = countdownSeconds.toDouble()
            cues += goCue(t, ready)
        } else {
            cues += goCue(0.0, ready)
        }
        when (run.mode) {
            ConditioningMode.INTERVALS -> cues += intervalBody(run, ready, t)
            ConditioningMode.STATION_ROTATION -> cues += stationBody(run, ready, t)
            ConditioningMode.AS_MANY_ROUNDS -> cues += countdownClockBody(run.capSeconds, ready, t, speakWork = false)
            ConditioningMode.FOR_TIME -> Unit
        }
        return cues.sortedBy { it.offset }
    }

    fun timedSetSchedule(workSeconds: Int, settings: TimerCueSettings, countdownSeconds: Int): List<ScheduledTimerCue> {
        val ready = settings.clamped()
        val cues = mutableListOf<ScheduledTimerCue>()
        var t = 0.0
        if (countdownSeconds > 0) {
            cues += countdownCues(countdownSeconds, ready, 0.0)
            t = countdownSeconds.toDouble()
        }
        cues += goCue(t, ready)
        cues += countdownClockBody(workSeconds, ready, t, speakWork = true)
        return cues.sortedBy { it.offset }
    }

    fun due(schedule: List<ScheduledTimerCue>, elapsed: Double, fired: Set<String>): List<ScheduledTimerCue> =
        schedule.filter { it.id !in fired && it.offset <= elapsed + 0.02 }

    fun playable(cues: List<ScheduledTimerCue>, elapsed: Double): List<ScheduledTimerCue> =
        cues.filter {
            elapsed - it.offset <= LATE_GRACE ||
                it.tone == TimerTone.GO || it.tone == TimerTone.WORK || it.tone == TimerTone.REST ||
                it.tone == TimerTone.BUZZER || it.speech != null
        }

    private fun countdownCues(length: Int, settings: TimerCueSettings, origin: Double): List<ScheduledTimerCue> =
        listOf(3, 2, 1).filter { it < length }.map { remaining ->
            val offset = origin + (length - remaining)
            ScheduledTimerCue(
                offset = offset,
                tone = if (settings.beepsEnabled) TimerTone.COUNTDOWN_BEEP else null,
                speech = if (settings.voiceEnabled) "$remaining" else null,
                announce = "$remaining",
                id = "countdown-$remaining-$offset",
            )
        }

    private fun goCue(offset: Double, settings: TimerCueSettings) = ScheduledTimerCue(
        offset = offset,
        tone = if (settings.beepsEnabled) TimerTone.GO else null,
        speech = if (settings.voiceEnabled) "Go" else null,
        announce = "Go",
        id = "go-$offset",
    )

    private fun intervalBody(run: ConditioningRun, settings: TimerCueSettings, start: Double): List<ScheduledTimerCue> {
        val cues = mutableListOf<ScheduledTimerCue>()
        var t = start
        val voice = settings.voiceEnabled
        for (round in 1..maxOf(run.rounds, 1)) {
            cues += phaseStart(t, work = true, round = round, last = round == run.rounds, settings, voice, station = null)
            cues += phaseWarnings(run.workSeconds, t, settings, voice)
            t += run.workSeconds
            if (round == run.rounds) {
                cues += finishCue(t, settings)
                break
            }
            cues += phaseStart(t, work = false, round = round, last = false, settings, voice, station = null)
            cues += phaseWarnings(run.restSeconds, t, settings, voice)
            t += run.restSeconds
        }
        return cues
    }

    private fun stationBody(run: ConditioningRun, settings: TimerCueSettings, start: Double): List<ScheduledTimerCue> {
        val cues = mutableListOf<ScheduledTimerCue>()
        var t = start
        val names = ConditioningTimer.sanitizedStations(run.stationNames)
        val voice = settings.voiceEnabled
        for (round in 1..maxOf(run.rounds, 1)) {
            if (voice) {
                val speech = if (round == run.rounds) "Last round" else "Round $round"
                cues += ScheduledTimerCue(t, null, speech, speech, "station-round-$round-$t")
            }
            names.forEachIndexed { index, name ->
                cues += phaseStart(t, work = true, round = round, last = false, settings, voice, station = name)
                if (run.workSeconds >= 10) {
                    val next = when {
                        index + 1 < names.size -> names[index + 1]
                        round < run.rounds -> "Rest"
                        else -> "Time"
                    }
                    val warnAt = t + (run.workSeconds - 10)
                    cues += ScheduledTimerCue(
                        warnAt,
                        if (settings.beepsEnabled) TimerTone.WARNING else null,
                        if (voice) "10 seconds. Next: $next" else null,
                        "10 seconds. Next: $next",
                        "station-warn-$round-$index-$warnAt",
                    )
                }
                cues += phaseWarnings(run.workSeconds, t, settings, voice = false)
                t += run.workSeconds
            }
            if (round == run.rounds) {
                cues += finishCue(t, settings)
                break
            }
            cues += phaseStart(t, work = false, round = round, last = false, settings, voice, station = "Rest")
            cues += phaseWarnings(run.restSeconds, t, settings, voice = false)
            t += run.restSeconds
        }
        return cues
    }

    private fun countdownClockBody(seconds: Int, settings: TimerCueSettings, start: Double, speakWork: Boolean): List<ScheduledTimerCue> {
        val cues = mutableListOf<ScheduledTimerCue>()
        if (speakWork) {
            cues += phaseStart(start, work = true, round = 1, last = true, settings, settings.voiceEnabled, station = null)
        }
        cues += phaseWarnings(seconds, start, settings, settings.voiceEnabled)
        cues += finishCue(start + seconds, settings)
        return cues
    }

    private fun phaseStart(
        offset: Double,
        work: Boolean,
        round: Int,
        last: Boolean,
        settings: TimerCueSettings,
        speak: Boolean,
        station: String?,
    ): ScheduledTimerCue {
        val speech: String?
        val announce: String
        when {
            station != null -> {
                speech = if (speak) station else null
                announce = station
            }
            work && speak && last && round > 1 -> {
                speech = "Last round"
                announce = "Last round"
            }
            work && speak && round > 1 -> {
                speech = "Round $round. Work"
                announce = "Round $round. Work"
            }
            work -> {
                speech = if (speak) "Work" else null
                announce = "Work"
            }
            else -> {
                speech = if (speak) "Rest" else null
                announce = "Rest"
            }
        }
        return ScheduledTimerCue(
            offset = offset,
            tone = if (settings.beepsEnabled) if (work) TimerTone.WORK else TimerTone.REST else null,
            speech = speech,
            announce = announce,
            id = "phase-${if (work) "work" else "rest"}-$round-$offset",
        )
    }

    private fun phaseWarnings(length: Int, start: Double, settings: TimerCueSettings, voice: Boolean): List<ScheduledTimerCue> {
        val cues = mutableListOf<ScheduledTimerCue>()
        if (voice && length > 35) {
            val offset = start + (length - 30)
            cues += ScheduledTimerCue(offset, null, "30 seconds left", "30 seconds left", "halfway-$offset")
        }
        for (remaining in listOf(3, 2, 1)) {
            if (remaining >= length) continue
            val offset = start + (length - remaining)
            cues += ScheduledTimerCue(
                offset,
                if (settings.beepsEnabled) TimerTone.WARNING else null,
                null,
                "$remaining",
                "warn-$remaining-$offset",
            )
        }
        return cues
    }

    private fun finishCue(offset: Double, settings: TimerCueSettings) = ScheduledTimerCue(
        offset = offset,
        tone = if (settings.beepsEnabled) TimerTone.BUZZER else null,
        speech = if (settings.voiceEnabled) "Time" else null,
        announce = "Time",
        id = "time-$offset",
    )
}
