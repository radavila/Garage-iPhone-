package com.sweatbuddy.app.ui.session

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.speech.tts.TextToSpeech
import com.sweatbuddy.app.domain.ScheduledTimerCue
import com.sweatbuddy.app.domain.TimerCueClock
import com.sweatbuddy.app.domain.TimerCueScheduler
import com.sweatbuddy.app.domain.TimerCueSettings
import com.sweatbuddy.app.domain.TimerTone
import java.util.Locale

internal enum class TimerCueLane { CONDITIONING, TIMED_SET }

/** Plays scheduled cues from a monotonic clock and ducks other audio. */
internal class TimerCuePlayer(context: Context) {
    private data class LaneState(
        var schedule: List<ScheduledTimerCue> = emptyList(),
        val fired: MutableSet<String> = mutableSetOf(),
        var origin: Double = 0.0,
        var running: Boolean = false,
    )

    private val appContext = context.applicationContext
    private val audio = appContext.getSystemService(AudioManager::class.java)
    private val handler = Handler(Looper.getMainLooper())
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private val pendingSpeech = mutableListOf<Pair<String, String>>()
    private val lanes = mutableMapOf<TimerCueLane, LaneState>()
    private var clock: TimerCueClock = TimerCueClock { SystemClock.elapsedRealtime() / 1000.0 }
    private var settings = TimerCueSettings.DEFAULT
    private var focusRequest: AudioFocusRequest? = null

    private val tick = object : Runnable {
        override fun run() {
            if (lanes.values.none { it.running }) return
            pump()
            handler.postDelayed(this, 100)
        }
    }

    fun start(
        schedule: List<ScheduledTimerCue>,
        settings: TimerCueSettings,
        clock: TimerCueClock? = null,
        lane: TimerCueLane = TimerCueLane.CONDITIONING,
    ) {
        stop(lane)
        val ready = settings.clamped()
        this.settings = ready
        this.clock = clock ?: TimerCueClock { SystemClock.elapsedRealtime() / 1000.0 }
        lanes[lane] = LaneState(schedule = schedule, origin = this.clock.monotonicNow(), running = true)
        if (ready.beepsEnabled || ready.voiceEnabled) {
            requestFocus()
            ensureTts()
        }
        handler.removeCallbacks(tick)
        handler.post(tick)
    }

    fun stop(lane: TimerCueLane) {
        lanes.remove(lane)
        if (lanes.values.any { it.running }) return
        stopAll()
    }

    fun stop() {
        lanes.clear()
        stopAll()
    }

    fun release() {
        stop()
        tts?.shutdown()
        tts = null
        ttsReady = false
        pendingSpeech.clear()
    }

    private fun stopAll() {
        handler.removeCallbacks(tick)
        tts?.stop()
        pendingSpeech.clear()
        abandonFocus()
    }

    private fun ensureTts() {
        if (tts != null) return
        tts = TextToSpeech(appContext) { status ->
            if (status == TextToSpeech.SUCCESS) {
                tts?.language = Locale.US
                tts?.setSpeechRate(settings.voiceRate.toFloat())
                ttsReady = true
                pendingSpeech.forEach { (text, id) ->
                    tts?.speak(text, TextToSpeech.QUEUE_ADD, null, id)
                }
                pendingSpeech.clear()
            }
        }
    }

    private fun pump() {
        val finished = mutableListOf<TimerCueLane>()
        lanes.forEach { (lane, state) ->
            if (!state.running) return@forEach
            val elapsed = clock.monotonicNow() - state.origin
            val due = TimerCueScheduler.due(state.schedule, elapsed, state.fired)
            val playable = TimerCueScheduler.playable(due, elapsed).map { it.id }.toSet()
            due.forEach { cue ->
                state.fired += cue.id
                if (cue.id in playable) play(cue)
            }
            val last = state.schedule.lastOrNull()
            if (last != null && elapsed > last.offset + 1.5) finished += lane
        }
        finished.forEach { lanes.remove(it) }
        if (lanes.values.none { it.running }) stopAll()
    }

    private fun play(cue: ScheduledTimerCue) {
        if (mutedBySilentSwitch()) return
        cue.tone?.let { playTone(it) }
        if (settings.voiceEnabled) {
            cue.speech?.takeIf { it.isNotBlank() }?.let { text ->
                if (ttsReady) {
                    tts?.speak(text, TextToSpeech.QUEUE_ADD, null, cue.id)
                } else {
                    pendingSpeech += text to cue.id
                }
            }
        }
    }

    private fun mutedBySilentSwitch(): Boolean {
        if (!settings.respectSilentSwitch) return false
        return audio.ringerMode != AudioManager.RINGER_MODE_NORMAL
    }

    private fun playTone(tone: TimerTone) {
        val (kind, ms) = when (tone) {
            TimerTone.COUNTDOWN_BEEP -> ToneGenerator.TONE_PROP_BEEP to 90
            TimerTone.GO -> ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD to 220
            TimerTone.WORK -> ToneGenerator.TONE_PROP_BEEP2 to 140
            TimerTone.REST -> ToneGenerator.TONE_PROP_ACK to 180
            TimerTone.WARNING -> ToneGenerator.TONE_PROP_BEEP to 80
            TimerTone.BUZZER -> ToneGenerator.TONE_CDMA_ABBR_ALERT to 400
        }
        runCatching {
            val generator = ToneGenerator(AudioManager.STREAM_MUSIC, 90)
            generator.startTone(kind, ms)
            handler.postDelayed({ generator.release() }, ms + 80L)
        }
    }

    private fun requestFocus() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                .build()
            focusRequest = request
            audio.requestAudioFocus(request)
        } else {
            @Suppress("DEPRECATION")
            audio.requestAudioFocus(null, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
        }
    }

    private fun abandonFocus() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focusRequest?.let { audio.abandonAudioFocusRequest(it) }
        } else {
            @Suppress("DEPRECATION")
            audio.abandonAudioFocus(null)
        }
        focusRequest = null
    }
}
