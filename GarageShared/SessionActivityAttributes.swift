import ActivityKit
import Foundation

/// Live Activity for a guided session: Lock Screen and Dynamic Island show the current movement, set n of m,
/// and the rest countdown. Compiled into the app and the `SweatBuddyLiveActivity` extension.
struct SessionActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        var movementName: String
        var slotPosition: Int
        var slotCount: Int
        /// 1-based number of the next open set; equals `setCount` when the slot is done.
        var setNumber: Int
        var setCount: Int
        /// The next open set's id. Set done sends it back so a stale tap is ignored. Nil when nothing is open.
        var setId: String?
        /// `work`, `rest`, or `finished`.
        var phase: String
        var restStartedAt: Date?
        var restEndsAt: Date?
        /// `185 lb × 5`, `0:45`, or nil.
        var setDetail: String?
        /// `Next: 2. Deadlift` after the last set of a slot, else nil.
        var nextLine: String?
        /// Conditioning clock, when a timer is running. Optional so older activities still decode.
        var conditioningLabel: String? = nil
        var conditioningClockStartedAt: Date? = nil
        var conditioningClockEndsAt: Date? = nil
        var conditioningCountsDown: Bool? = nil
        var conditioningCompletedRounds: Int? = nil
        var conditioningCanRoundDone: Bool? = nil

        var isResting: Bool { phase == "rest" && restEndsAt != nil }
        var isFinished: Bool { phase == "finished" }
        var isConditioning: Bool { conditioningLabel != nil }
    }

    var workoutId: String
    var workoutTitle: String
}
