import Foundation

/// Injected monotonic clock. Production uses `systemUptime`; tests advance a fake.
protocol TimerCueClock: Sendable {
    var monotonicNow: TimeInterval { get }
}

struct SystemTimerCueClock: TimerCueClock {
    var monotonicNow: TimeInterval { ProcessInfo.processInfo.systemUptime }
}

enum TimerTone: String, Equatable, Sendable {
    case countdownBeep
    case go
    case work
    case rest
    case warning
    case buzzer
}

/// One scheduled cue. `offset` is seconds from the timeline origin on the monotonic clock.
struct ScheduledTimerCue: Equatable, Sendable {
    var offset: TimeInterval
    var tone: TimerTone?
    var speech: String?
    var announce: String
    var id: String
}

/// Pure cue schedule. Times come from the injected clock, not from a UI timer.
enum TimerCueScheduler {
    static let lateGrace: TimeInterval = 0.75

    static func conditioningSchedule(
        run: ConditioningRun,
        settings: TimerCueSettings,
        countdownSeconds: Int
    ) -> [ScheduledTimerCue] {
        let settings = settings.clamped()
        var cues: [ScheduledTimerCue] = []
        var t: TimeInterval = 0
        if countdownSeconds > 0 {
            cues.append(contentsOf: countdownCues(length: countdownSeconds, settings: settings, origin: 0))
            t = TimeInterval(countdownSeconds)
            cues.append(goCue(at: t, settings: settings))
        } else {
            cues.append(goCue(at: 0, settings: settings))
        }

        switch run.mode {
        case .intervals:
            cues.append(contentsOf: intervalBody(run: run, settings: settings, start: t))
        case .stationRotation:
            cues.append(contentsOf: stationBody(run: run, settings: settings, start: t))
        case .asManyRounds:
            cues.append(contentsOf: countdownClockBody(seconds: run.capSeconds, settings: settings, start: t, speakWork: false))
        case .forTime:
            break
        }
        return cues.sorted { $0.offset < $1.offset }
    }

    static func timedSetSchedule(
        workSeconds: Int,
        settings: TimerCueSettings,
        countdownSeconds: Int
    ) -> [ScheduledTimerCue] {
        let settings = settings.clamped()
        var cues: [ScheduledTimerCue] = []
        var t: TimeInterval = 0
        if countdownSeconds > 0 {
            cues.append(contentsOf: countdownCues(length: countdownSeconds, settings: settings, origin: 0))
            t = TimeInterval(countdownSeconds)
        }
        cues.append(goCue(at: t, settings: settings))
        cues.append(contentsOf: countdownClockBody(seconds: workSeconds, settings: settings, start: t, speakWork: true))
        return cues.sorted { $0.offset < $1.offset }
    }

    /// Cues whose offset is due at `elapsed`, skipping ones already fired.
    static func due(
        schedule: [ScheduledTimerCue],
        elapsed: TimeInterval,
        fired: Set<String>
    ) -> [ScheduledTimerCue] {
        schedule.filter { cue in
            !fired.contains(cue.id) && cue.offset <= elapsed + 0.02
        }
    }

    /// Late cues older than the grace window are dropped so a resume does not dump every missed beep.
    static func playable(_ cues: [ScheduledTimerCue], elapsed: TimeInterval) -> [ScheduledTimerCue] {
        cues.filter { elapsed - $0.offset <= lateGrace || $0.tone == .go || $0.tone == .work || $0.tone == .rest || $0.tone == .buzzer || $0.speech != nil }
    }

    private static func countdownCues(length: Int, settings: TimerCueSettings, origin: TimeInterval) -> [ScheduledTimerCue] {
        var cues: [ScheduledTimerCue] = []
        for remaining in [3, 2, 1] where remaining < length {
            let offset = origin + TimeInterval(length - remaining)
            cues.append(
                ScheduledTimerCue(
                    offset: offset,
                    tone: settings.beepsEnabled ? .countdownBeep : nil,
                    speech: settings.voiceEnabled ? "\(remaining)" : nil,
                    announce: "\(remaining)",
                    id: "countdown-\(remaining)-\(offset)"
                )
            )
        }
        return cues
    }

    private static func goCue(at offset: TimeInterval, settings: TimerCueSettings) -> ScheduledTimerCue {
        ScheduledTimerCue(
            offset: offset,
            tone: settings.beepsEnabled ? .go : nil,
            speech: settings.voiceEnabled ? "Go" : nil,
            announce: "Go",
            id: "go-\(offset)"
        )
    }

    private static func intervalBody(run: ConditioningRun, settings: TimerCueSettings, start: TimeInterval) -> [ScheduledTimerCue] {
        var cues: [ScheduledTimerCue] = []
        var t = start
        let voiceIntervals = settings.voiceEnabled
        for round in 1...max(run.rounds, 1) {
            cues.append(phaseStart(at: t, work: true, round: round, last: round == run.rounds, settings: settings, speak: voiceIntervals, station: nil))
            cues.append(contentsOf: phaseWarnings(length: run.workSeconds, start: t, settings: settings, voice: voiceIntervals))
            t += TimeInterval(run.workSeconds)
            if round == run.rounds {
                cues.append(finishCue(at: t, settings: settings))
                break
            }
            cues.append(phaseStart(at: t, work: false, round: round, last: false, settings: settings, speak: voiceIntervals, station: nil))
            cues.append(contentsOf: phaseWarnings(length: run.restSeconds, start: t, settings: settings, voice: voiceIntervals))
            t += TimeInterval(run.restSeconds)
        }
        return cues
    }

    private static func stationBody(run: ConditioningRun, settings: TimerCueSettings, start: TimeInterval) -> [ScheduledTimerCue] {
        var cues: [ScheduledTimerCue] = []
        var t = start
        let names = ConditioningTimer.sanitizedStations(run.stationNames)
        let voice = settings.voiceEnabled
        for round in 1...max(run.rounds, 1) {
            if voice {
                cues.append(
                    ScheduledTimerCue(
                        offset: t,
                        tone: nil,
                        speech: round == run.rounds ? "Last round" : "Round \(round)",
                        announce: round == run.rounds ? "Last round" : "Round \(round)",
                        id: "station-round-\(round)-\(t)"
                    )
                )
            }
            for (index, name) in names.enumerated() {
                cues.append(phaseStart(at: t, work: true, round: round, last: false, settings: settings, speak: voice, station: name))
                if run.workSeconds >= 10 {
                    let next: String
                    if index + 1 < names.count {
                        next = names[index + 1]
                    } else if round < run.rounds {
                        next = "Rest"
                    } else {
                        next = "Time"
                    }
                    let warnAt = t + TimeInterval(run.workSeconds - 10)
                    cues.append(
                        ScheduledTimerCue(
                            offset: warnAt,
                            tone: settings.beepsEnabled ? .warning : nil,
                            speech: voice ? "10 seconds. Next: \(next)" : nil,
                            announce: "10 seconds. Next: \(next)",
                            id: "station-warn-\(round)-\(index)-\(warnAt)"
                        )
                    )
                }
                cues.append(contentsOf: phaseWarnings(length: run.workSeconds, start: t, settings: settings, voice: false))
                t += TimeInterval(run.workSeconds)
            }
            if round == run.rounds {
                cues.append(finishCue(at: t, settings: settings))
                break
            }
            cues.append(phaseStart(at: t, work: false, round: round, last: false, settings: settings, speak: voice, station: "Rest"))
            cues.append(contentsOf: phaseWarnings(length: run.restSeconds, start: t, settings: settings, voice: false))
            t += TimeInterval(run.restSeconds)
        }
        return cues
    }

    private static func countdownClockBody(seconds: Int, settings: TimerCueSettings, start: TimeInterval, speakWork: Bool) -> [ScheduledTimerCue] {
        var cues: [ScheduledTimerCue] = []
        if speakWork {
            cues.append(phaseStart(at: start, work: true, round: 1, last: true, settings: settings, speak: settings.voiceEnabled, station: nil))
        }
        cues.append(contentsOf: phaseWarnings(length: seconds, start: start, settings: settings, voice: settings.voiceEnabled))
        cues.append(finishCue(at: start + TimeInterval(seconds), settings: settings))
        return cues
    }

    private static func phaseStart(
        at offset: TimeInterval,
        work: Bool,
        round: Int,
        last: Bool,
        settings: TimerCueSettings,
        speak: Bool,
        station: String?
    ) -> ScheduledTimerCue {
        let speech: String?
        let announce: String
        if let station {
            speech = speak ? station : nil
            announce = station
        } else if work {
            if speak && last && round > 1 {
                speech = "Last round"
                announce = "Last round"
            } else if speak && round > 1 {
                speech = "Round \(round). Work"
                announce = "Round \(round). Work"
            } else {
                speech = speak ? "Work" : nil
                announce = "Work"
            }
        } else {
            speech = speak ? "Rest" : nil
            announce = "Rest"
        }
        return ScheduledTimerCue(
            offset: offset,
            tone: settings.beepsEnabled ? (work ? .work : .rest) : nil,
            speech: speech,
            announce: announce,
            id: "phase-\(work ? "work" : "rest")-\(round)-\(offset)"
        )
    }

    private static func phaseWarnings(length: Int, start: TimeInterval, settings: TimerCueSettings, voice: Bool) -> [ScheduledTimerCue] {
        var cues: [ScheduledTimerCue] = []
        if voice, length > 35 {
            let offset = start + TimeInterval(length - 30)
            cues.append(
                ScheduledTimerCue(
                    offset: offset,
                    tone: nil,
                    speech: "30 seconds left",
                    announce: "30 seconds left",
                    id: "halfway-\(offset)"
                )
            )
        }
        for remaining in [3, 2, 1] where remaining < length {
            let offset = start + TimeInterval(length - remaining)
            cues.append(
                ScheduledTimerCue(
                    offset: offset,
                    tone: settings.beepsEnabled ? .warning : nil,
                    speech: nil,
                    announce: "\(remaining)",
                    id: "warn-\(remaining)-\(offset)"
                )
            )
        }
        return cues
    }

    private static func finishCue(at offset: TimeInterval, settings: TimerCueSettings) -> ScheduledTimerCue {
        ScheduledTimerCue(
            offset: offset,
            tone: settings.beepsEnabled ? .buzzer : nil,
            speech: settings.voiceEnabled ? "Time" : nil,
            announce: "Time",
            id: "time-\(offset)"
        )
    }
}
