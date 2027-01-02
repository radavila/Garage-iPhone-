import Foundation

/// Persisted timer-cue preferences. Defaults match the approved issue: countdown 10s on, beeps on, voice on.
struct TimerCueSettings: Equatable, Sendable {
    var countdownEnabled: Bool = true
    /// 5 or 10. Other stored values snap to 10.
    var countdownSeconds: Int = 10
    var beepsEnabled: Bool = true
    var voiceEnabled: Bool = true
    /// Speech rate from 0.4 (slow) to 0.6 (fast). 0.5 is the system default.
    var voiceRate: Double = 0.5
    /// When true, cues stay quiet while the silent switch is on.
    var respectSilentSwitch: Bool = false

    static let `default` = TimerCueSettings()

    var resolvedCountdownSeconds: Int {
        guard countdownEnabled else { return 0 }
        return countdownSeconds == 5 ? 5 : 10
    }

    func clamped() -> TimerCueSettings {
        var next = self
        next.countdownSeconds = countdownSeconds == 5 ? 5 : 10
        next.voiceRate = min(max(voiceRate, 0.4), 0.6)
        return next
    }
}

extension UserSettings {
    var timerCueSettings: TimerCueSettings {
        get {
            TimerCueSettings(
                countdownEnabled: timerCountdownEnabled,
                countdownSeconds: timerCountdownSeconds,
                beepsEnabled: timerBeepsEnabled,
                voiceEnabled: timerVoiceEnabled,
                voiceRate: timerVoiceRate,
                respectSilentSwitch: timerRespectSilentSwitch
            ).clamped()
        }
        set {
            let value = newValue.clamped()
            timerCountdownEnabled = value.countdownEnabled
            timerCountdownSeconds = value.countdownSeconds
            timerBeepsEnabled = value.beepsEnabled
            timerVoiceEnabled = value.voiceEnabled
            timerVoiceRate = value.voiceRate
            timerRespectSilentSwitch = value.respectSilentSwitch
            updatedAt = .now
        }
    }
}
