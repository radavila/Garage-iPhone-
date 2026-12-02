import Foundation
import SwiftData

/// Logged outcome for a completed workout.
@Model
final class SessionResult {
    /// Stable id — app-level uniqueness; CloudKit sync forbids @Attribute(.unique).
    var id: String
    var workoutId: String
    var score: Int
    var loggedAt: Date
    var notes: String
    /// Gym profile active when this result was logged (`Gym.id`).
    var gymId: String?
    /// UUID string of the `HKWorkout` saved to Apple Health (nil if not synced).
    var healthKitWorkoutUUID: String?

    @Relationship(deleteRule: .cascade, inverse: \SlotResult.sessionResult)
    var slotResults: [SlotResult]

    init(
        id: String = UUID().uuidString,
        workoutId: String,
        score: Int,
        loggedAt: Date = .now,
        notes: String = "",
        gymId: String? = nil,
        healthKitWorkoutUUID: String? = nil,
        slotResults: [SlotResult] = []
    ) {
        self.id = id
        self.workoutId = workoutId
        self.score = score
        self.loggedAt = loggedAt
        self.notes = notes
        self.gymId = gymId
        self.healthKitWorkoutUUID = healthKitWorkoutUUID
        self.slotResults = slotResults
    }

    var orderedSlotResults: [SlotResult] {
        slotResults.sorted { $0.position < $1.position }
    }
}
