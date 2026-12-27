import Foundation
import SwiftData

struct PersonalRecord: Identifiable, Equatable {
    enum Kind: String {
        case score
        case load
        case time
        case reps
    }

    var id: String
    var kind: Kind
    var title: String
    var newValue: String
    var previousBest: String
    var movementName: String?

    var watchPayload: WatchPersonalRecord {
        WatchPersonalRecord(
            id: id,
            kind: kind.rawValue,
            title: title,
            newValue: newValue,
            previousBest: previousBest
        )
    }
}

/// Compares a saved result with that person’s earlier logs. First-ever values are a baseline, not a record.
enum PersonalRecordService {
    @MainActor
    static func records(for result: SessionResult, context: ModelContext) -> [PersonalRecord] {
        let allResults = (try? context.fetch(FetchDescriptor<SessionResult>())) ?? []
        let prior = allResults.filter { candidate in
            candidate.id != result.id && candidate.loggedAt < result.loggedAt
        }

        var found: [PersonalRecord] = []

        if let scoreRecord = scoreRecord(current: result, prior: prior) {
            found.append(scoreRecord)
        }

        let priorSlots = prior.flatMap(\.slotResults)
        for slot in result.orderedSlotResults {
            let current = EffectiveSets.resolve(sets: slot.setEntries, loadText: slot.loadText)
            let earlier = priorSlots
                .filter { $0.movementKey == slot.movementKey }
                .map { EffectiveSets.resolve(sets: $0.setEntries, loadText: $0.loadText) }
            found.append(contentsOf: SlotRecordRules.records(
                current: current,
                prior: earlier,
                slotId: slot.id,
                movementName: slot.movementName
            ))
        }

        return found
    }

    /// A score of 0 means the session was not scored, so it never sets or beats a best.
    private static func scoreRecord(current: SessionResult, prior: [SessionResult]) -> PersonalRecord? {
        guard current.score > 0 else { return nil }
        let priorScores = prior.map(\.score).filter { $0 > 0 }
        guard let best = priorScores.max() else { return nil }
        guard current.score > best else { return nil }
        return PersonalRecord(
            id: "score-\(current.id)",
            kind: .score,
            title: "Session score",
            newValue: "\(current.score)",
            previousBest: "\(best)",
            movementName: nil
        )
    }
}

/// Per-movement record rules over effective sets (set rows first, then old text).
/// - Load: heaviest completed set.
/// - Reps: most reps at or above the previous best load (or most reps for unloaded sets).
/// - Time: fastest time over the same distance (old text times match any distance).
enum SlotRecordRules {
    private static let tolerance = 0.001

    static func records(
        current: EffectiveSets.Result,
        prior: [EffectiveSets.Result],
        slotId: String,
        movementName: String
    ) -> [PersonalRecord] {
        let priorSets = prior.flatMap(\.sets)
        var found: [PersonalRecord] = []

        if let record = loadRecord(current: current.sets, prior: priorSets) {
            found.append(PersonalRecord(
                id: "load-\(slotId)",
                kind: .load,
                title: movementName,
                newValue: record.new,
                previousBest: record.previous,
                movementName: movementName
            ))
        }
        if let record = repsRecord(current: current.sets, prior: priorSets) {
            found.append(PersonalRecord(
                id: "reps-\(slotId)",
                kind: .reps,
                title: movementName,
                newValue: record.new,
                previousBest: record.previous,
                movementName: movementName
            ))
        }
        if let record = timeRecord(current: current, prior: prior) {
            found.append(PersonalRecord(
                id: "time-\(slotId)",
                kind: .time,
                title: movementName,
                newValue: record.new,
                previousBest: record.previous,
                movementName: movementName
            ))
        }
        return found
    }

    private static func loadRecord(current: [SetEntry], prior: [SetEntry]) -> (new: String, previous: String)? {
        guard let top = heaviest(current), let best = heaviest(prior) else { return nil }
        guard let topPounds = top.loadPounds, let bestPounds = best.loadPounds,
              topPounds > bestPounds + tolerance else { return nil }
        return (loadText(top), loadText(best))
    }

    private static func repsRecord(current: [SetEntry], prior: [SetEntry]) -> (new: String, previous: String)? {
        let priorReps = prior.filter { $0.kind == .reps && $0.reps != nil }
        let currentReps = current.filter { $0.kind == .reps && $0.reps != nil }

        if let best = heaviest(prior), let bestPounds = best.loadPounds {
            let priorAtBest = priorReps.filter { ($0.loadPounds ?? -1) >= bestPounds - tolerance }
            let currentAtBest = currentReps.filter { ($0.loadPounds ?? -1) >= bestPounds - tolerance }
            guard let previous = priorAtBest.max(by: { ($0.reps ?? 0) < ($1.reps ?? 0) }),
                  let latest = currentAtBest.max(by: { ($0.reps ?? 0) < ($1.reps ?? 0) }),
                  let previousReps = previous.reps, let latestReps = latest.reps,
                  latestReps > previousReps else { return nil }
            return ("\(latestReps) × \(loadText(latest))", "\(previousReps) × \(loadText(previous))")
        }

        let priorUnloaded = priorReps.filter { $0.loadValue == nil }.compactMap(\.reps)
        let currentUnloaded = currentReps.filter { $0.loadValue == nil }.compactMap(\.reps)
        guard let previous = priorUnloaded.max(), let latest = currentUnloaded.max(), latest > previous else {
            return nil
        }
        return ("\(latest)", "\(previous)")
    }

    private struct TimedEffort {
        var seconds: Int
        /// Nil for old text with no distance; it matches any distance.
        var meters: Double?
    }

    private static func timedEfforts(_ result: EffectiveSets.Result) -> [TimedEffort] {
        result.sets.compactMap { set in
            guard let seconds = set.durationSeconds, seconds > 0 else { return nil }
            switch set.kind {
            case .distance:
                return TimedEffort(seconds: seconds, meters: set.distanceMeters)
            case .time where result.isEstimated:
                return TimedEffort(seconds: seconds, meters: nil)
            default:
                return nil
            }
        }
    }

    private static func timeRecord(
        current: EffectiveSets.Result,
        prior: [EffectiveSets.Result]
    ) -> (new: String, previous: String)? {
        guard let fastest = timedEfforts(current).min(by: { $0.seconds < $1.seconds }) else { return nil }
        let comparable = prior.flatMap(timedEfforts).filter { earlier in
            guard let meters = fastest.meters, let earlierMeters = earlier.meters else { return true }
            return abs(meters - earlierMeters) < 1
        }
        guard let best = comparable.min(by: { $0.seconds < $1.seconds }),
              fastest.seconds < best.seconds else { return nil }
        return (SetNumberFormat.clock(fastest.seconds), SetNumberFormat.clock(best.seconds))
    }

    private static func heaviest(_ sets: [SetEntry]) -> SetEntry? {
        sets.filter { $0.loadPounds != nil }.max { ($0.loadPounds ?? 0) < ($1.loadPounds ?? 0) }
    }

    private static func loadText(_ set: SetEntry) -> String {
        "\(SetNumberFormat.number(set.loadValue ?? 0)) \(set.weightUnit.rawValue)"
    }
}
