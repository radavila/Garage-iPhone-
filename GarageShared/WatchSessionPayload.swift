import Foundation

/// Codable mirror of today’s adapted session for WatchConnectivity.
/// Phone is source of truth; Watch renders this snapshot (no SwiftData on watch).
struct WatchTodayPayload: Codable, Equatable, Sendable {
    static let applicationContextKey = "garage.today"
    static let payloadVersion = 1

    var version: Int
    var updatedAt: Date
    var activeGymName: String?
    var activeGymId: String?
    var workout: WatchWorkoutPayload?

    static var empty: WatchTodayPayload {
        WatchTodayPayload(
            version: payloadVersion,
            updatedAt: .now,
            activeGymName: nil,
            activeGymId: nil,
            workout: nil
        )
    }
}

struct WatchPersonalRecord: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var kind: String
    var title: String
    var newValue: String
    var previousBest: String
}

struct WatchWorkoutPayload: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var title: String
    var estimatedMinutes: Int
    var isCompleted: Bool
    var isRestDay: Bool
    var loggedScore: Int?
    var slots: [WatchSlotPayload]
    var completedAt: Date? = nil
    var loggedAt: Date? = nil
    var durationSeconds: Int? = nil
    var timeDomain: String? = nil
    var newRecords: [WatchPersonalRecord]? = nil
    var scalingLine: String? = nil
    /// Guided session state while it runs on the phone. Optional, so older Watch builds ignore it.
    var guided: WatchGuidedPayload? = nil
    /// Today's warm-up. Optional, so older Watch builds ignore it.
    var warmup: WatchWarmUpPayload? = nil
    /// Conditioning timer mirror. Optional, so older Watch builds ignore it.
    var conditioning: WatchConditioningPayload? = nil

    var summaryLine: String {
        if isRestDay { return "Rest day" }
        return "\(slots.count) slots · ~\(estimatedMinutes) min"
    }
}

struct WatchSlotPayload: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var position: Int
    var movementName: String
    var prescription: String
    var pattern: String
    var adaptedLabel: String?
    /// First movement guide cue for the rendered movement.
    var cue: String? = nil
    /// `Last: 3×5 @ 185 lb` — most recent log of the performed movement. Optional, so older Watch builds ignore it.
    var lastTime: String? = nil
}

/// Current guided slot and set, mirrored from the phone's guided session.
struct WatchGuidedPayload: Codable, Equatable, Sendable {
    var currentSlotPosition: Int
    var movementName: String
    /// 0-based index of the next open set in the slot.
    var setIndex: Int
    var setCount: Int
    /// Sent back with **Set done** so a stale tap is ignored. Nil when every set is done.
    var setId: String?
    /// `work`, `rest`, or `finished`.
    var phase: String
    var restEndsAt: Date?
    /// `185 lb × 5`, `0:45`, or nil.
    var setDetail: String?

    var isResting: Bool { phase == "rest" && restEndsAt != nil }
}

struct WatchWarmUpItemPayload: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var name: String
    var prescription: String
    var done: Bool
}

struct WatchConditioningPayload: Codable, Equatable, Sendable {
    var modeLabel: String
    var clockStartedAt: Date?
    var clockEndsAt: Date?
    var countsDown: Bool
    var completedRounds: Int
    var canRoundDone: Bool
    var scoreLine: String?
}

struct WatchWarmUpPayload: Codable, Equatable, Sendable {
    var status: String
    var estimatedMinutes: Int
    var items: [WatchWarmUpItemPayload]

    var isOpen: Bool { status == "none" || status == "partial" }
}

/// Commands Watch → Phone over WatchConnectivity messages / userInfo.
enum WatchPhoneCommand: String, Codable, Sendable {
    /// Watch began the session (UI state); phone acknowledges.
    case startSession
    /// Simple wrist log: mark complete + session score (no per-slot details).
    case completeSimple
    /// Ask phone to open full Log results UI.
    case openFullLog
    /// Watch Completed: record time domains on the saved result.
    case finishCelebration
    /// Guided session **Set done** for `setId`.
    case completeSet
    /// Toggle one warm-up item by id.
    case toggleWarmUp
    /// Skip the warm-up. Never misses the workout.
    case skipWarmUp
    /// Conditioning **Round done**. `score` carries the completed-round count the Watch saw.
    case roundDone
}

struct WatchPhoneMessage: Codable, Sendable {
    var command: WatchPhoneCommand
    var workoutId: String
    var score: Int?
    var skipDetails: Bool?
    var setId: String? = nil
    var warmUpItemId: String? = nil

    static func start(workoutId: String) -> WatchPhoneMessage {
        WatchPhoneMessage(command: .startSession, workoutId: workoutId, score: nil, skipDetails: nil)
    }

    static func completeSimple(workoutId: String, score: Int) -> WatchPhoneMessage {
        WatchPhoneMessage(command: .completeSimple, workoutId: workoutId, score: score, skipDetails: true)
    }

    static func openFullLog(workoutId: String) -> WatchPhoneMessage {
        WatchPhoneMessage(command: .openFullLog, workoutId: workoutId, score: nil, skipDetails: nil)
    }

    static func finishCelebration(workoutId: String) -> WatchPhoneMessage {
        WatchPhoneMessage(command: .finishCelebration, workoutId: workoutId, score: nil, skipDetails: nil)
    }

    static func completeSet(workoutId: String, setId: String) -> WatchPhoneMessage {
        WatchPhoneMessage(command: .completeSet, workoutId: workoutId, score: nil, skipDetails: nil, setId: setId)
    }

    static func toggleWarmUp(workoutId: String, itemId: String) -> WatchPhoneMessage {
        WatchPhoneMessage(command: .toggleWarmUp, workoutId: workoutId, score: nil, skipDetails: nil, warmUpItemId: itemId)
    }

    static func skipWarmUp(workoutId: String) -> WatchPhoneMessage {
        WatchPhoneMessage(command: .skipWarmUp, workoutId: workoutId, score: nil, skipDetails: nil)
    }

    static func roundDone(workoutId: String, completedRounds: Int) -> WatchPhoneMessage {
        WatchPhoneMessage(command: .roundDone, workoutId: workoutId, score: completedRounds, skipDetails: nil)
    }

    func asDictionary() throws -> [String: Any] {
        let data = try JSONEncoder.watch.encode(self)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw WatchPayloadError.encodingFailed
        }
        // WCSession requires property-list types; drop JSON nulls.
        return object.compactMapValues { value in
            value is NSNull ? nil : value
        }
    }

    static func decode(from dictionary: [String: Any]) throws -> WatchPhoneMessage {
        let data = try JSONSerialization.data(withJSONObject: dictionary)
        return try JSONDecoder.watch.decode(WatchPhoneMessage.self, from: data)
    }
}

enum WatchPayloadError: Error {
    case encodingFailed
    case missingPayload
}

extension JSONEncoder {
    static let watch: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
}

extension JSONDecoder {
    static let watch: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

extension WatchTodayPayload {
    func asApplicationContext() throws -> [String: Any] {
        let data = try JSONEncoder.watch.encode(self)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw WatchPayloadError.encodingFailed
        }
        return [Self.applicationContextKey: object.removingNSNulls()]
    }

    static func decode(fromApplicationContext context: [String: Any]) throws -> WatchTodayPayload {
        guard let object = context[applicationContextKey] else {
            throw WatchPayloadError.missingPayload
        }
        let data = try JSONSerialization.data(withJSONObject: object)
        return try JSONDecoder.watch.decode(WatchTodayPayload.self, from: data)
    }
}

private extension Dictionary where Key == String, Value == Any {
    func removingNSNulls() -> [String: Any] {
        var result: [String: Any] = [:]
        for (key, value) in self {
            if value is NSNull { continue }
            if let nested = value as? [String: Any] {
                result[key] = nested.removingNSNulls()
            } else if let array = value as? [Any] {
                result[key] = array.compactMap { item -> Any? in
                    if item is NSNull { return nil }
                    if let nested = item as? [String: Any] {
                        return nested.removingNSNulls()
                    }
                    return item
                }
            } else {
                result[key] = value
            }
        }
        return result
    }
}
