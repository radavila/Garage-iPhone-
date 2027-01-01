import Foundation

/// Conditioning timer modes. User-facing labels stay descriptive.
enum ConditioningMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case intervals
    case asManyRounds
    case forTime

    var id: String { rawValue }

    var label: String {
        switch self {
        case .intervals: return "Intervals"
        case .asManyRounds: return "As many rounds as possible"
        case .forTime: return "For time"
        }
    }
}

enum ConditioningPhase: String, Codable, Sendable {
    case idle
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

    var isActive: Bool { phase != .idle && phase != .finished }
    var showsRoundDone: Bool {
        phase == .running && (mode == .asManyRounds || mode == .forTime)
    }

    var scoreLine: String? { ConditioningTimer.scoreLine(self) }

    var historyLine: String? {
        guard let score = scoreLine else { return nil }
        return "\(mode.label) · \(score)"
    }
}

enum ConditioningEvent: Equatable, Sendable {
    case none
    case phaseChanged
    case cue(Int)
    case scoring
    case finished
}

/// Pure conditioning timer: intervals, as-many-rounds countdown, and for-time count-up.
/// Android mirrors these rules in `ConditioningTimer.kt`.
enum ConditioningTimer {
    static let minSeconds = 1
    static let maxSeconds = 60 * 60
    static let minRounds = 1
    static let maxRounds = 30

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
        return next
    }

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
        switch next.mode {
        case .intervals:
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

    /// Advances expired interval or countdown phases. For-time only reports 3-2-1 cues when a cap is unused.
    static func tick(_ run: ConditioningRun, now: Date) -> (ConditioningRun, ConditioningEvent) {
        guard run.phase != .idle, run.phase != .finished, run.phase != .scoring else {
            return (run, .none)
        }
        var next = run
        var event: ConditioningEvent = .none
        let epoch = now.timeIntervalSince1970
        var steps = 0
        while steps < 64, let endsAt = next.phaseEndsAt, endsAt <= epoch, next.phase != .finished, next.phase != .scoring {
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
        if next.mode == .intervals, next.phase == .work || next.phase == .rest {
            next.completedRounds = max(next.completedRounds, next.currentRound - (next.phase == .work ? 1 : 0))
        }
        next.phase = .finished
        next.finishedAt = now.timeIntervalSince1970
        next.phaseEndsAt = nil
        return next
    }

    /// Seconds shown on the 74 pt clock: remaining for countdowns, elapsed for for-time.
    static func displaySeconds(_ run: ConditioningRun, now: Date) -> Int {
        let epoch = now.timeIntervalSince1970
        switch run.mode {
        case .forTime:
            let start = run.startedAt ?? epoch
            let end = run.finishedAt ?? epoch
            return max(0, Int((end - start).rounded(.down)))
        case .intervals, .asManyRounds:
            if run.phase == .finished || run.phase == .scoring { return 0 }
            guard let endsAt = run.phaseEndsAt else { return 0 }
            return max(0, Int((endsAt - epoch).rounded(.up)))
        }
    }

    static func scoreLine(_ run: ConditioningRun) -> String? {
        guard run.phase == .finished || run.phase == .scoring else { return nil }
        switch run.mode {
        case .intervals:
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
        case .intervals:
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
