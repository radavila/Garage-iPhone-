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

        for slot in result.orderedSlotResults {
            found.append(contentsOf: slotRecords(current: slot, priorResults: prior))
        }

        return found
    }

    private static func scoreRecord(current: SessionResult, prior: [SessionResult]) -> PersonalRecord? {
        let priorScores = prior.map(\.score)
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

    private static func slotRecords(current: SlotResult, priorResults: [SessionResult]) -> [PersonalRecord] {
        let priorSlots = priorResults.flatMap(\.slotResults).filter { $0.movementKey == current.movementKey }
        var found: [PersonalRecord] = []

        if let currentLoad = SlotValueParser.parseLoad(current.loadText) {
            let priorLoads = priorSlots.compactMap { SlotValueParser.parseLoad($0.loadText) }
            if let best = priorLoads.max(by: { $0.pounds < $1.pounds }), currentLoad.pounds > best.pounds {
                found.append(
                    PersonalRecord(
                        id: "load-\(current.id)",
                        kind: .load,
                        title: current.movementName,
                        newValue: currentLoad.display,
                        previousBest: best.display,
                        movementName: current.movementName
                    )
                )
            }
        }

        if let currentTime = SlotValueParser.parseTime(current.loadText) {
            let priorTimes = priorSlots.compactMap { SlotValueParser.parseTime($0.loadText) }
            if let best = priorTimes.min(by: { $0.seconds < $1.seconds }), currentTime.seconds < best.seconds {
                found.append(
                    PersonalRecord(
                        id: "time-\(current.id)",
                        kind: .time,
                        title: current.movementName,
                        newValue: currentTime.display,
                        previousBest: best.display,
                        movementName: current.movementName
                    )
                )
            }
        }

        if let currentReps = SlotValueParser.parseReps(current.loadText) {
            let priorReps = priorSlots.compactMap { SlotValueParser.parseReps($0.loadText) }
            if let best = priorReps.max(by: { $0.count < $1.count }), currentReps.count > best.count {
                found.append(
                    PersonalRecord(
                        id: "reps-\(current.id)",
                        kind: .reps,
                        title: current.movementName,
                        newValue: currentReps.display,
                        previousBest: best.display,
                        movementName: current.movementName
                    )
                )
            }
        }

        return found
    }
}
