import Foundation

/// Weekly coaching digest. Session counts and set totals come from `ProgressService.weekSummary`.
/// Android mirrors these rules in `MondayReview.kt`.

enum MondayReviewDecision: String, Codable, Equatable, Sendable {
    case accepted
    case kept
}

enum MondayRPETrend: String, Equatable, Sendable {
    case easier
    case harder
    case steady
    case unknown

    var label: String {
        switch self {
        case .easier: return "Easier than the week before"
        case .harder: return "Harder than the week before"
        case .steady: return "About the same as the week before"
        case .unknown: return "Not enough effort data"
        }
    }
}

struct MondayReviewBest: Equatable, Identifiable, Sendable {
    var movementKey: String
    var movementName: String
    var text: String
    var id: String { movementKey }
}

struct MondayReviewWarmUp: Equatable, Sendable {
    var completed: Int
    var partial: Int
    var skipped: Int
    var notStarted: Int
    var sessions: Int

    var line: String {
        if sessions == 0 { return "No warm-up recorded" }
        return "Warm-up completed \(completed) of \(sessions)"
    }
}

enum MondayAdjustmentKind: Equatable, Sendable {
    case dropDays(from: Int, to: Int, missed: Int)
    case addLoad(movementKey: String, movementName: String, deltaPounds: Double)
    case holdLoad(movementName: String)
    case keepPlan
}

struct MondayAdjustment: Equatable, Sendable {
    var kind: MondayAdjustmentKind
    var title: String
    var detail: String
}

struct MondayReviewPatternStat: Equatable, Identifiable, Sendable {
    var pattern: String
    var sets: Int
    var volumePounds: Double
    var id: String { pattern }
}

struct MondayReview: Equatable, Sendable {
    var reviewWeekStart: Date
    var comingWeekStart: Date
    var summary: ProgressWeekSummary
    var patterns: [MondayReviewPatternStat]
    var newBests: [MondayReviewBest]
    var rpeThisWeek: Double?
    var rpePriorWeek: Double?
    var rpeTrend: MondayRPETrend
    var warmUp: MondayReviewWarmUp?
    var currentDaysPerWeek: Int
    var adjustment: MondayAdjustment
}

enum MondayReviewService {
    static let loadStepPounds = 5.0
    static let holdRPE = 8.5
    static let easyRPE = 7.5

    /// Last completed Monday week: on Monday that is the week that just ended.
    static func reviewWeekStart(now: Date, calendar: Calendar) -> Date {
        let current = ProgressCalendar.weekStart(now, calendar: calendar)
        return calendar.date(byAdding: .day, value: -7, to: current) ?? current
    }

    static func comingWeekStart(now: Date, calendar: Calendar) -> Date {
        ProgressCalendar.weekStart(now, calendar: calendar)
    }

    static func isMonday(_ date: Date, calendar: Calendar) -> Bool {
        calendar.component(.weekday, from: date) == 2
    }

    /// Ask for notification permission only after the person opens a review, never on first launch.
    static func shouldAskNotificationPermission(
        hasCompletedOnboarding: Bool,
        hasOpenedReview: Bool
    ) -> Bool {
        hasCompletedOnboarding && hasOpenedReview
    }

    static func build(
        sessions: [ProgressSession],
        planned: [ProgressPlannedDay],
        trainingDaysPerWeek: Int,
        now: Date,
        calendar: Calendar
    ) -> MondayReview {
        let reviewStart = reviewWeekStart(now: now, calendar: calendar)
        let comingStart = comingWeekStart(now: now, calendar: calendar)
        let reviewNow = calendar.date(byAdding: .day, value: 3, to: reviewStart) ?? reviewStart
        let priorStart = calendar.date(byAdding: .day, value: -7, to: reviewStart) ?? reviewStart

        let summary = ProgressService.weekSummary(
            sessions: sessions,
            planned: planned,
            now: reviewNow,
            calendar: calendar
        )
        let reviewSessions = sessions.filter { inWeek($0.loggedAt, start: reviewStart, calendar: calendar) }
        let priorSessions = sessions.filter { inWeek($0.loggedAt, start: priorStart, calendar: calendar) }
        let patterns = patternStats(reviewSessions)
        let bests = newBests(reviewSessions: reviewSessions, allSessions: sessions, reviewStart: reviewStart)
        let rpeThis = averageRPE(reviewSessions)
        let rpePrior = averageRPE(priorSessions)
        let trend = rpeTrend(thisWeek: rpeThis, priorWeek: rpePrior)
        let warmUp = warmUpSummary(reviewSessions)
        let days = currentDays(trainingDaysPerWeek: trainingDaysPerWeek, planned: summary.sessionsPlanned)
        let adjustment = propose(
            summary: summary,
            currentDays: days,
            rpe: rpeThis,
            newBests: bests,
            sessions: reviewSessions
        )
        return MondayReview(
            reviewWeekStart: reviewStart,
            comingWeekStart: comingStart,
            summary: summary,
            patterns: patterns,
            newBests: bests,
            rpeThisWeek: rpeThis,
            rpePriorWeek: rpePrior,
            rpeTrend: trend,
            warmUp: warmUp,
            currentDaysPerWeek: days,
            adjustment: adjustment
        )
    }

    static func propose(
        summary: ProgressWeekSummary,
        currentDays: Int,
        rpe: Double?,
        newBests: [MondayReviewBest],
        sessions: [ProgressSession]
    ) -> MondayAdjustment {
        let missed = max(0, summary.sessionsPlanned - summary.sessionsDone)
        if missed >= 2, currentDays > 2 {
            let to = max(2, min(currentDays - 1, max(summary.sessionsDone, 2)))
            if to < currentDays {
                let title = missed == 2
                    ? "Two missed sessions — dropping to \(to) days this week?"
                    : "\(missed) missed sessions — dropping to \(to) days this week?"
                return MondayAdjustment(
                    kind: .dropDays(from: currentDays, to: to, missed: missed),
                    title: title,
                    detail: "Accept rebuilds this week at \(to) training days. Completed days stay. Keep as-is leaves the plan alone."
                )
            }
        }

        if let rpe, rpe >= holdRPE {
            let name = focusMovement(sessions)?.name ?? "top sets"
            return MondayAdjustment(
                kind: .holdLoad(movementName: name),
                title: "Effort ran high — holding \(name.lowercased()) loads this week?",
                detail: "Accept keeps this week's loads as prescribed. Keep as-is also leaves the plan alone."
            )
        }

        let easyEnough = rpe == nil || rpe! <= easyRPE || !newBests.isEmpty
        if missed < 2, easyEnough, let focus = focusMovement(sessions), focus.loadPounds > 0 {
            let next = focus.loadPounds + loadStepPounds
            return MondayAdjustment(
                kind: .addLoad(movementKey: focus.key, movementName: focus.name, deltaPounds: loadStepPounds),
                title: "Add 5 lb to \(focus.name.lowercased()) top set",
                detail: "Last top set \(SetNumberFormat.number(focus.loadPounds)) lb. Accept writes \(SetNumberFormat.number(next)) lb onto this week's \(focus.name.lowercased()) work."
            )
        }

        return MondayAdjustment(
            kind: .keepPlan,
            title: "Keep this week's plan as written",
            detail: "Nothing in last week calls for a change. Accept and Keep as-is both leave the generated week alone."
        )
    }

    static func bumpLoad(in prescription: String, targetPounds: Double, unit: WeightUnit = .lb) -> String {
        let display = unit == .kg ? targetPounds / WeightUnit.poundsPerKilogram : targetPounds
        let stamp = "\(SetNumberFormat.number(display)) \(unit.rawValue)"
        if SlotValueParser.parseLoad(prescription) != nil {
            let pattern = #"(\d+(?:\.\d+)?)\s*(lb|lbs|kg|kgs|#)\b"#
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
                let range = NSRange(prescription.startIndex..<prescription.endIndex, in: prescription)
                if let match = regex.firstMatch(in: prescription, range: range) {
                    return regex.stringByReplacingMatches(in: prescription, range: match.range, withTemplate: stamp)
                }
            }
        }
        let trimmed = prescription.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? stamp : "\(trimmed) · \(stamp)"
    }

    // MARK: - Stats

    static func patternStats(_ sessions: [ProgressSession]) -> [MondayReviewPatternStat] {
        var sets: [String: Int] = [:]
        var volume: [String: Double] = [:]
        for session in sessions {
            for slot in session.slots {
                let completed = slot.effective.sets.filter(\.isCompleted)
                guard !completed.isEmpty else { continue }
                sets[slot.pattern, default: 0] += completed.count
                for set in completed {
                    if let pounds = set.loadPounds, let reps = set.reps, reps > 0 {
                        volume[slot.pattern, default: 0] += pounds * Double(reps)
                    }
                }
            }
        }
        return MovementPattern.allCases.compactMap { pattern in
            let count = sets[pattern.rawValue] ?? 0
            guard count > 0 else { return nil }
            return MondayReviewPatternStat(
                pattern: pattern.rawValue,
                sets: count,
                volumePounds: volume[pattern.rawValue] ?? 0
            )
        }
    }

    static func newBests(
        reviewSessions: [ProgressSession],
        allSessions: [ProgressSession],
        reviewStart: Date
    ) -> [MondayReviewBest] {
        var prior: [String: Double] = [:]
        var names: [String: String] = [:]
        for session in allSessions where session.loggedAt < reviewStart {
            for slot in session.slots {
                names[slot.movementKey] = slot.movementName
                if let top = ProgressService.heaviest(slot.effective.sets)?.loadPounds {
                    prior[slot.movementKey] = max(prior[slot.movementKey] ?? 0, top)
                }
            }
        }
        var weekBest: [String: (name: String, pounds: Double)] = [:]
        for session in reviewSessions {
            for slot in session.slots {
                names[slot.movementKey] = slot.movementName
                guard let top = ProgressService.heaviest(slot.effective.sets), let pounds = top.loadPounds else { continue }
                if pounds > (weekBest[slot.movementKey]?.pounds ?? 0) {
                    weekBest[slot.movementKey] = (slot.movementName, pounds)
                }
            }
        }
        return weekBest.compactMap { key, value in
            guard value.pounds > (prior[key] ?? 0) + 0.001 else { return nil }
            return MondayReviewBest(
                movementKey: key,
                movementName: value.name,
                text: "\(SetNumberFormat.number(value.pounds)) lb"
            )
        }
        .sorted { $0.movementName < $1.movementName }
    }

    static func averageRPE(_ sessions: [ProgressSession]) -> Double? {
        let values = sessions.flatMap(\.slots).flatMap { $0.effective.sets }.compactMap(\.rpe)
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    static func rpeTrend(thisWeek: Double?, priorWeek: Double?) -> MondayRPETrend {
        guard let thisWeek, let priorWeek else { return .unknown }
        let delta = thisWeek - priorWeek
        if delta >= 0.3 { return .harder }
        if delta <= -0.3 { return .easier }
        return .steady
    }

    static func warmUpSummary(_ sessions: [ProgressSession]) -> MondayReviewWarmUp? {
        let marked = sessions.filter { $0.warmUpStatus != nil }
        guard !marked.isEmpty else { return nil }
        var completed = 0, partial = 0, skipped = 0, notStarted = 0
        for session in marked {
            switch WarmUpStatus(rawValue: session.warmUpStatus ?? "") ?? .none {
            case .completed: completed += 1
            case .partial: partial += 1
            case .skipped: skipped += 1
            case .none: notStarted += 1
            }
        }
        return MondayReviewWarmUp(
            completed: completed,
            partial: partial,
            skipped: skipped,
            notStarted: notStarted,
            sessions: marked.count
        )
    }

    private static func currentDays(trainingDaysPerWeek: Int, planned: Int) -> Int {
        if trainingDaysPerWeek > 0 { return TrainingDaySchedule.clamp(trainingDaysPerWeek) }
        if planned > 0 { return min(max(planned, 2), 6) }
        return 6
    }

    private static func focusMovement(_ sessions: [ProgressSession]) -> (key: String, name: String, loadPounds: Double)? {
        var bestSquat: (key: String, name: String, loadPounds: Double)?
        var bestAny: (key: String, name: String, loadPounds: Double)?
        for session in sessions {
            for slot in session.slots {
                guard let top = ProgressService.heaviest(slot.effective.sets), let pounds = top.loadPounds else { continue }
                let row = (slot.movementKey, slot.movementName, pounds)
                if pounds > (bestAny?.loadPounds ?? 0) { bestAny = row }
                if slot.pattern == MovementPattern.squat.rawValue, pounds > (bestSquat?.loadPounds ?? 0) {
                    bestSquat = row
                }
            }
        }
        return bestSquat ?? bestAny
    }

    private static func inWeek(_ date: Date, start: Date, calendar: Calendar) -> Bool {
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
        return date >= start && date < end
    }
}
