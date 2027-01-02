import Foundation

/// Conditioning timer modes. User-facing labels stay descriptive.
enum ConditioningMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case intervals
    case asManyRounds
    case forTime
    case stationRotation

    var id: String { rawValue }

    var label: String {
        switch self {
        case .intervals: return "Intervals"
        case .asManyRounds: return "As many rounds as possible"
        case .forTime: return "For time"
        case .stationRotation: return "Station rotation"
        }
    }
}

enum ConditioningPhase: String, Codable, Sendable {
    case idle
    case countdown
    case work
    case rest
    case running
    case scoring
    case finished
}

/// One conditioning clock, saved on the Log draft so it survives backgrounding and relaunch.
struct ConditioningRun: Codable, Equatable, Sendable {
    var mode: ConditioningMode = .intervals
    var workSeconds: Int = 40
    var restSeconds: Int = 20
    var rounds: Int = 8
    var capSeconds: Int = 12 * 60
    var phase: ConditioningPhase = .idle
    /// 1-based round currently in progress.
    var currentRound: Int = 1
    var completedRounds: Int = 0
    var partialReps: Int = 0
    var startedAt: Double? = nil
    var phaseStartedAt: Double? = nil
    var phaseEndsAt: Double? = nil
    var finishedAt: Double? = nil
    /// Last remaining-second that already played a 3-2-1 cue.
    var lastCueRemaining: Int = -1
    /// Station-rotation names, copied from the session slots at start.
    var stationNames: [String] = []
    /// 0-based station inside the current round.
    var stationIndex: Int = 0

    var isActive: Bool { phase != .idle && phase != .finished }
    var showsRoundDone: Bool {
        phase == .running && (mode == .asManyRounds || mode == .forTime)
    }

    var scoreLine: String? { ConditioningTimer.scoreLine(self) }

    var historyLine: String? {
        guard let score = scoreLine else { return nil }
        return "\(mode.label) · \(score)"
    }

    var currentStationName: String {
        ConditioningTimer.stationName(self, index: stationIndex)
    }

    init(
        mode: ConditioningMode = .intervals,
        workSeconds: Int = 40,
        restSeconds: Int = 20,
        rounds: Int = 8,
        capSeconds: Int = 12 * 60,
        phase: ConditioningPhase = .idle,
        currentRound: Int = 1,
        completedRounds: Int = 0,
        partialReps: Int = 0,
        startedAt: Double? = nil,
        phaseStartedAt: Double? = nil,
        phaseEndsAt: Double? = nil,
        finishedAt: Double? = nil,
        lastCueRemaining: Int = -1,
        stationNames: [String] = [],
        stationIndex: Int = 0
    ) {
        self.mode = mode
        self.workSeconds = workSeconds
        self.restSeconds = restSeconds
        self.rounds = rounds
        self.capSeconds = capSeconds
        self.phase = phase
        self.currentRound = currentRound
        self.completedRounds = completedRounds
        self.partialReps = partialReps
        self.startedAt = startedAt
        self.phaseStartedAt = phaseStartedAt
        self.phaseEndsAt = phaseEndsAt
        self.finishedAt = finishedAt
        self.lastCueRemaining = lastCueRemaining
        self.stationNames = stationNames
        self.stationIndex = stationIndex
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mode = try container.decodeIfPresent(ConditioningMode.self, forKey: .mode) ?? .intervals
        workSeconds = try container.decodeIfPresent(Int.self, forKey: .workSeconds) ?? 40
        restSeconds = try container.decodeIfPresent(Int.self, forKey: .restSeconds) ?? 20
        rounds = try container.decodeIfPresent(Int.self, forKey: .rounds) ?? 8
        capSeconds = try container.decodeIfPresent(Int.self, forKey: .capSeconds) ?? 12 * 60
        phase = try container.decodeIfPresent(ConditioningPhase.self, forKey: .phase) ?? .idle
        currentRound = try container.decodeIfPresent(Int.self, forKey: .currentRound) ?? 1
        completedRounds = try container.decodeIfPresent(Int.self, forKey: .completedRounds) ?? 0
        partialReps = try container.decodeIfPresent(Int.self, forKey: .partialReps) ?? 0
        startedAt = try container.decodeIfPresent(Double.self, forKey: .startedAt)
        phaseStartedAt = try container.decodeIfPresent(Double.self, forKey: .phaseStartedAt)
        phaseEndsAt = try container.decodeIfPresent(Double.self, forKey: .phaseEndsAt)
        finishedAt = try container.decodeIfPresent(Double.self, forKey: .finishedAt)
        lastCueRemaining = try container.decodeIfPresent(Int.self, forKey: .lastCueRemaining) ?? -1
        stationNames = try container.decodeIfPresent([String].self, forKey: .stationNames) ?? []
        stationIndex = try container.decodeIfPresent(Int.self, forKey: .stationIndex) ?? 0
    }
}

enum ConditioningEvent: Equatable, Sendable {
    case none
    case phaseChanged
    case cue(Int)
    case scoring
    case finished
}

/// Pure conditioning timer: intervals, as-many-rounds countdown, for-time count-up, and station rotation.
/// Android mirrors these rules in `ConditioningTimer.kt`.
enum ConditioningTimer {
    static let minSeconds = 1
    static let maxSeconds = 60 * 60
    static let minRounds = 1
    static let maxRounds = 30
    static let stationWorkSeconds = 60
    static let stationRestSeconds = 60
    static let stationDefaultRounds = 3

    static func clampedSeconds(_ value: Int) -> Int {
        min(max(value, minSeconds), maxSeconds)
    }

    static func clampedRounds(_ value: Int) -> Int {
        min(max(value, minRounds), maxRounds)
    }

    static func setup(_ run: ConditioningRun) -> ConditioningRun {
        var next = run
        next.workSeconds = clampedSeconds(run.workSeconds)
        next.restSeconds = clampedSeconds(run.restSeconds)
        next.rounds = clampedRounds(run.rounds)
        next.capSeconds = clampedSeconds(run.capSeconds)
        next.stationNames = sanitizedStations(run.stationNames)
        next.stationIndex = min(max(run.stationIndex, 0), max(next.stationNames.count - 1, 0))
        if next.mode == .stationRotation {
            next.workSeconds = stationWorkSeconds
            next.restSeconds = stationRestSeconds
        }
        return next
    }

    static func sanitizedStations(_ names: [String]) -> [String] {
        let cleaned = names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return cleaned.isEmpty ? ["Station"] : cleaned
    }

    static func stationName(_ run: ConditioningRun, index: Int) -> String {
        let names = sanitizedStations(run.stationNames)
        guard names.indices.contains(index) else { return names[0] }
        return names[index]
    }

    static func stationCount(_ run: ConditioningRun) -> Int {
        sanitizedStations(run.stationNames).count
    }

    /// Starts the clock immediately. Tests and older drafts use this path.
    static func start(_ run: ConditioningRun, now: Date) -> ConditioningRun {
        var next = setup(run)
        let epoch = now.timeIntervalSince1970
        next.startedAt = epoch
        next.phaseStartedAt = epoch
        next.finishedAt = nil
        next.completedRounds = 0
        next.partialReps = 0
        next.currentRound = 1
        next.lastCueRemaining = -1
        next.stationIndex = 0
        switch next.mode {
        case .intervals, .stationRotation:
            next.phase = .work
            next.phaseEndsAt = epoch + Double(next.workSeconds)
        case .asManyRounds:
            next.phase = .running
            next.phaseEndsAt = epoch + Double(next.capSeconds)
        case .forTime:
            next.phase = .running
            next.phaseEndsAt = nil
        }
        return next
    }

    /// Optional start countdown, then the same clock as `start`.
    static func begin(_ run: ConditioningRun, now: Date, countdownSeconds: Int) -> ConditioningRun {
        let length = countdownSeconds == 5 || countdownSeconds == 10 ? countdownSeconds : 0
        guard length > 0 else { return start(run, now: now) }
        var next = setup(run)
        let epoch = now.timeIntervalSince1970
        next.startedAt = epoch
        next.phaseStartedAt = epoch
        next.finishedAt = nil
        next.completedRounds = 0
        next.partialReps = 0
        next.currentRound = 1
        next.lastCueRemaining = -1
        next.stationIndex = 0
        next.phase = .countdown
        next.phaseEndsAt = epoch + Double(length)
        return next
    }

    /// Tap the countdown numerals to skip into the work clock.
    static func skipCountdown(_ run: ConditioningRun, now: Date) -> ConditioningRun {
        guard run.phase == .countdown else { return run }
        var next = start(run, now: now)
        next.stationNames = run.stationNames
        return next
    }

    /// Advances expired interval or countdown phases. For-time only reports 3-2-1 cues when a cap is unused.
    static func tick(_ run: ConditioningRun, now: Date) -> (ConditioningRun, ConditioningEvent) {
        guard run.phase != .idle, run.phase != .finished, run.phase != .scoring else {
            return (run, .none)
        }
        var next = run
        var event: ConditioningEvent = .none
        let epoch = now.timeIntervalSince1970
        var steps = 0
        while steps < 4096, let endsAt = next.phaseEndsAt, endsAt <= epoch, next.phase != .finished, next.phase != .scoring {
            if next.phase == .countdown {
                next = start(next, now: Date(timeIntervalSince1970: endsAt))
                event = .phaseChanged
                steps += 1
                continue
            }
            next = advancePhase(next, endedAt: endsAt)
            if next.phase == .finished {
                return (next, .finished)
            }
            if next.phase == .scoring {
                return (next, .scoring)
            }
            event = .phaseChanged
            steps += 1
        }
        let remaining = displaySeconds(next, now: now)
        if next.mode != .forTime, remaining >= 1, remaining <= 3, remaining != next.lastCueRemaining {
            next.lastCueRemaining = remaining
            return (next, .cue(remaining))
        }
        return (next, event)
    }

    /// **Round done**. `expectedRound` ignores a stale Live Activity or Watch tap.
    static func roundDone(_ run: ConditioningRun, expectedRound: Int? = nil, now: Date) -> (ConditioningRun, Bool) {
        guard run.showsRoundDone else { return (run, false) }
        if let expectedRound, expectedRound != run.completedRounds { return (run, false) }
        var next = run
        next.completedRounds += 1
        next.currentRound = next.completedRounds + 1
        next.lastCueRemaining = -1
        _ = now
        return (next, true)
    }

    static func finishForTime(_ run: ConditioningRun, now: Date) -> ConditioningRun {
        guard run.mode == .forTime, run.phase == .running else { return run }
        var next = run
        next.phase = .finished
        next.finishedAt = now.timeIntervalSince1970
        next.phaseEndsAt = nil
        return next
    }

    static func savePartialReps(_ run: ConditioningRun, reps: Int, now: Date) -> ConditioningRun {
        guard run.mode == .asManyRounds, run.phase == .scoring else { return run }
        var next = run
        next.partialReps = max(0, reps)
        next.phase = .finished
        next.finishedAt = now.timeIntervalSince1970
        next.phaseEndsAt = nil
        return next
    }

    static func stop(_ run: ConditioningRun, now: Date) -> ConditioningRun {
        guard run.isActive || run.phase == .scoring else { return run }
        var next = run
        if next.phase == .countdown {
            next.startedAt = now.timeIntervalSince1970
            next.phaseStartedAt = now.timeIntervalSince1970
        }
        if (next.mode == .intervals || next.mode == .stationRotation), next.phase == .work || next.phase == .rest {
            next.completedRounds = max(next.completedRounds, next.currentRound - (next.phase == .work ? 1 : 0))
        }
        next.phase = .finished
        next.finishedAt = now.timeIntervalSince1970
        next.phaseEndsAt = nil
        return next
    }

    /// Seconds shown on the clock: remaining for countdowns, elapsed for for-time.
    static func displaySeconds(_ run: ConditioningRun, now: Date) -> Int {
        let epoch = now.timeIntervalSince1970
        switch run.mode {
        case .forTime:
            if run.phase == .countdown {
                guard let endsAt = run.phaseEndsAt else { return 0 }
                return max(0, Int((endsAt - epoch).rounded(.up)))
            }
            let start = run.startedAt ?? epoch
            let end = run.finishedAt ?? epoch
            if run.phase == .running, let started = run.phaseStartedAt, started > start {
                return max(0, Int((end - started).rounded(.down)))
            }
            return max(0, Int((end - start).rounded(.down)))
        case .intervals, .asManyRounds, .stationRotation:
            if run.phase == .finished || run.phase == .scoring { return 0 }
            guard let endsAt = run.phaseEndsAt else { return 0 }
            return max(0, Int((endsAt - epoch).rounded(.up)))
        }
    }

    static func scoreLine(_ run: ConditioningRun) -> String? {
        guard run.phase == .finished || run.phase == .scoring else { return nil }
        switch run.mode {
        case .intervals, .stationRotation:
            return "\(run.completedRounds)/\(run.rounds) rounds"
        case .asManyRounds:
            if run.partialReps > 0 {
                return "\(run.completedRounds) + \(run.partialReps)"
            }
            return "\(run.completedRounds) rounds"
        case .forTime:
            let elapsed = displaySeconds(run, now: Date(timeIntervalSince1970: run.finishedAt ?? run.startedAt ?? 0))
            if run.completedRounds > 0 {
                return "\(SetNumberFormat.clock(elapsed)) · \(run.completedRounds) rounds"
            }
            return SetNumberFormat.clock(elapsed)
        }
    }

    static func dotCount(_ run: ConditioningRun) -> Int {
        switch run.mode {
        case .intervals, .stationRotation:
            return run.rounds
        case .asManyRounds, .forTime:
            return min(max(run.completedRounds + 1, 1), maxRounds)
        }
    }

    static func doneDotCount(_ run: ConditioningRun) -> Int {
        run.completedRounds
    }

    /// Copies a finished timer onto the session result. The 1–100 session score stays separate.
    static func stamp(result: SessionResult, draft: LogDraft?) {
        guard let run = draft?.conditioning, let score = run.scoreLine else { return }
        result.conditioningMode = run.mode.rawValue
        result.conditioningScore = score
        if let data = try? JSONEncoder().encode(run) {
            result.conditioningJSON = String(data: data, encoding: .utf8)
        }
    }

    private static func advancePhase(_ run: ConditioningRun, endedAt: Double) -> ConditioningRun {
        var next = run
        next.lastCueRemaining = -1
        switch next.mode {
        case .intervals:
            if next.phase == .work {
                next.completedRounds = next.currentRound
                if next.currentRound >= next.rounds {
                    next.phase = .finished
                    next.finishedAt = endedAt
                    next.phaseEndsAt = nil
                    return next
                }
                next.phase = .rest
                next.phaseStartedAt = endedAt
                next.phaseEndsAt = endedAt + Double(next.restSeconds)
            } else if next.phase == .rest {
                next.currentRound += 1
                next.phase = .work
                next.phaseStartedAt = endedAt
                next.phaseEndsAt = endedAt + Double(next.workSeconds)
            }
        case .stationRotation:
            if next.phase == .work {
                let lastStation = next.stationIndex >= stationCount(next) - 1
                if !lastStation {
                    next.stationIndex += 1
                    next.phaseStartedAt = endedAt
                    next.phaseEndsAt = endedAt + Double(next.workSeconds)
                    return next
                }
                next.completedRounds = next.currentRound
                if next.currentRound >= next.rounds {
                    next.phase = .finished
                    next.finishedAt = endedAt
                    next.phaseEndsAt = nil
                    return next
                }
                next.phase = .rest
                next.phaseStartedAt = endedAt
                next.phaseEndsAt = endedAt + Double(next.restSeconds)
            } else if next.phase == .rest {
                next.currentRound += 1
                next.stationIndex = 0
                next.phase = .work
                next.phaseStartedAt = endedAt
                next.phaseEndsAt = endedAt + Double(next.workSeconds)
            }
        case .asManyRounds:
            next.phase = .scoring
            next.phaseEndsAt = nil
            next.finishedAt = endedAt
        case .forTime:
            break
        }
        return next
    }
}
