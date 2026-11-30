import Foundation
import SwiftData

/// Logged outcome for a completed workout.
@Model
final class SessionResult {
    @Attribute(.unique) var id: String
    var workoutId: String
    var score: Int
    var loggedAt: Date
    var notes: String
    /// Phase 4 extension: gym profile used when this result was logged.
    var gymId: String?

    @Relationship(deleteRule: .cascade, inverse: \SlotResult.sessionResult)
    var slotResults: [SlotResult]

    init(
        id: String = UUID().uuidString,
        workoutId: String,
        score: Int,
        loggedAt: Date = .now,
        notes: String = "",
        gymId: String? = nil,
        slotResults: [SlotResult] = []
    ) {
        self.id = id
        self.workoutId = workoutId
        self.score = score
        self.loggedAt = loggedAt
        self.notes = notes
        self.gymId = gymId
        self.slotResults = slotResults
    }

    var orderedSlotResults: [SlotResult] {
        slotResults.sorted { $0.position < $1.position }
    }
}
