import Foundation
import SwiftData

@Model
final class WorkoutSlot {
    var id: String
    var position: Int
    /// Stable movement catalog key (e.g. `back_squat`).
    var movementKey: String
    var movementName: String
    /// Pattern raw value: squat | hinge | press | pull | monostructural | core
    var pattern: String
    /// Human-readable prescription (e.g. `5×3 @ RPE 8`, `1000 m`).
    var prescription: String
    /// Generated text after methodology, fitness, and gym stamp, before the time adjustment.
    var basePrescription: String = ""
    var notes: String

    var workout: Workout?

    init(
        id: String = UUID().uuidString,
        position: Int,
        movementKey: String,
        movementName: String,
        pattern: MovementPattern,
        prescription: String,
        basePrescription: String = "",
        notes: String = ""
    ) {
        self.id = id
        self.position = position
        self.movementKey = movementKey
        self.movementName = movementName
        self.pattern = pattern.rawValue
        self.prescription = prescription
        self.basePrescription = basePrescription.isEmpty ? prescription : basePrescription
        self.notes = notes
    }

    var movementPattern: MovementPattern {
        MovementPattern(rawValue: pattern) ?? .core
    }
}
