import Foundation
import SwiftData

@Model
final class SlotResult {
    var id: String
    var position: Int
    /// Movement the person performed (the adapted render). Older rows may hold the planned movement.
    var movementKey: String
    var movementName: String
    var pattern: String
    /// Summary string (e.g. `3×5 @ 185 lb`, `3:42`). Generated from `sets` for new logs; free text on older ones.
    var loadText: String
    var notes: String
    /// Movement the plan named before gym adaptation. Nil on logs saved before set-level logging.
    var plannedMovementKey: String? = nil
    var plannedPrescription: String? = nil

    var sessionResult: SessionResult?

    @Relationship(deleteRule: .cascade, inverse: \SetResult.slotResult)
    var sets: [SetResult]? = []

    init(
        id: String = UUID().uuidString,
        position: Int,
        movementKey: String,
        movementName: String,
        pattern: String,
        loadText: String = "",
        notes: String = "",
        plannedMovementKey: String? = nil,
        plannedPrescription: String? = nil
    ) {
        self.id = id
        self.position = position
        self.movementKey = movementKey
        self.movementName = movementName
        self.pattern = pattern
        self.loadText = loadText
        self.notes = notes
        self.plannedMovementKey = plannedMovementKey
        self.plannedPrescription = plannedPrescription
    }

    var detailLine: String {
        let parts = [loadText, notes]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.joined(separator: " · ")
    }

    var orderedSets: [SetResult] {
        (sets ?? []).sorted { $0.index < $1.index }
    }

    var setEntries: [SetEntry] {
        orderedSets.map(\.entry)
    }
}
