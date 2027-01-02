import AVFoundation
import Foundation
import UIKit

enum TimerCueLane: Hashable {
    case conditioning
    case timedSet
}

/// Plays scheduled timer cues from a monotonic clock. Ducks other audio instead of pausing it.
@MainActor
final class TimerCuePlayer {
    static let shared = TimerCuePlayer()

    private struct LaneState {
        var schedule: [ScheduledTimerCue] = []
        var fired: Set<String> = []
        var origin: TimeInterval = 0
        var running = false
    }

    private var lanes: [TimerCueLane: LaneState] = [:]
    private var clock: TimerCueClock = SystemTimerCueClock()
    private var settings = TimerCueSettings.default
    private var timer: DispatchSourceTimer?
    private var players: [AVAudioPlayer] = []
    private let speech = AVSpeechSynthesizer()
    private var keepAlive: AVAudioPlayer?

    func start(
        schedule: [ScheduledTimerCue],
        settings: TimerCueSettings,
        clock: TimerCueClock = SystemTimerCueClock(),
        lane: TimerCueLane = .conditioning
    ) {
        stop(lane)
        let ready = settings.clamped()
        guard ready.beepsEnabled || ready.voiceEnabled else { return }
        self.settings = ready
        self.clock = clock
        lanes[lane] = LaneState(schedule: schedule, fired: [], origin: clock.monotonicNow, running: true)
        activateSession()
        startKeepAlive()
        ensureTimer()
        tick()
    }

    func stop(_ lane: TimerCueLane) {
        lanes[lane] = nil
        if lanes.values.contains(where: \.running) { return }
        stopAll()
    }

    func stop() {
        lanes.removeAll()
        stopAll()
    }

    private func stopAll() {
        timer?.cancel()
        timer = nil
        speech.stopSpeaking(at: .immediate)
        keepAlive?.stop()
        keepAlive = nil
        players.removeAll()
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    private func ensureTimer() {
        guard timer == nil else { return }
        let source = DispatchSource.makeTimerSource(queue: .main)
        source.schedule(deadline: .now(), repeating: 0.1)
        source.setEventHandler { [weak self] in
            self?.tick()
        }
        timer = source
        source.resume()
    }

    private func tick() {
        for lane in Array(lanes.keys) {
            guard var state = lanes[lane], state.running else { continue }
            let elapsed = clock.monotonicNow - state.origin
            let due = TimerCueScheduler.due(schedule: state.schedule, elapsed: elapsed, fired: state.fired)
            let playable = Set(TimerCueScheduler.playable(due, elapsed: elapsed).map(\.id))
            for cue in due {
                state.fired.insert(cue.id)
                if playable.contains(cue.id) { play(cue) }
            }
            if let last = state.schedule.last, elapsed > last.offset + 1.5 {
                lanes[lane] = nil
            } else {
                lanes[lane] = state
            }
        }
        if lanes.isEmpty { stopAll() }
    }

    private func play(_ cue: ScheduledTimerCue) {
        if mutedBySilentSwitch() { return }
        if let tone = cue.tone {
            playTone(tone)
        }
        if settings.voiceEnabled, let speechText = cue.speech, !speechText.isEmpty {
            let utterance = AVSpeechUtterance(string: speechText)
            utterance.rate = Float(settings.voiceRate)
            utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
            speech.speak(utterance)
        }
        UIAccessibility.post(notification: .announcement, argument: cue.announce)
    }

    private func mutedBySilentSwitch() -> Bool {
        settings.respectSilentSwitch && AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint
    }

    private func activateSession() {
        let session = AVAudioSession.sharedInstance()
        // Playback keeps cues alive after the screen locks. The silent-switch setting mutes playback instead.
        try? session.setCategory(.playback, mode: .default, options: [.duckOthers, .mixWithOthers])
        try? session.setActive(true)
    }

    private func startKeepAlive() {
        guard let data = Self.toneWAV(frequency: 20, duration: 0.4, volume: 0.0001) else { return }
        keepAlive = try? AVAudioPlayer(data: data)
        keepAlive?.numberOfLoops = -1
        keepAlive?.volume = 0.01
        keepAlive?.play()
    }

    private func playTone(_ tone: TimerTone) {
        let spec: (Double, TimeInterval)
        switch tone {
        case .countdownBeep: spec = (880, 0.09)
        case .go: spec = (1320, 0.22)
        case .work: spec = (980, 0.14)
        case .rest: spec = (420, 0.18)
        case .warning: spec = (740, 0.08)
        case .buzzer: spec = (220, 0.4)
        }
        guard let data = Self.toneWAV(frequency: spec.0, duration: spec.1, volume: 0.7),
              let player = try? AVAudioPlayer(data: data) else { return }
        players.append(player)
        player.play()
        players.removeAll { !$0.isPlaying && $0 !== player }
    }

    /// 16-bit mono PCM WAV so cues need no bundled audio files.
    static func toneWAV(frequency: Double, duration: TimeInterval, volume: Double) -> Data? {
        let sampleRate = 22050.0
        let count = Int(sampleRate * duration)
        var samples = [Int16](repeating: 0, count: count)
        for i in 0..<count {
            let fade = min(1, Double(min(i, count - i)) / 80)
            let value = sin(2 * Double.pi * frequency * Double(i) / sampleRate) * volume * fade
            samples[i] = Int16(max(-1, min(1, value)) * Double(Int16.max))
        }
        var data = Data()
        func append(_ value: UInt32) {
            var little = value.littleEndian
            data.append(Data(bytes: &little, count: 4))
        }
        func append16(_ value: UInt16) {
            var little = value.littleEndian
            data.append(Data(bytes: &little, count: 2))
        }
        data.append(contentsOf: Array("RIFF".utf8))
        append(UInt32(36 + count * 2))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        append(16)
        append16(1)
        append16(1)
        append(UInt32(sampleRate))
        append(UInt32(sampleRate * 2))
        append16(2)
        append16(16)
        data.append(contentsOf: Array("data".utf8))
        append(UInt32(count * 2))
        samples.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }
}
