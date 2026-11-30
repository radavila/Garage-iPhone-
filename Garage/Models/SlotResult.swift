import Foundation
import SwiftData

@Model
final class SlotResult {
    var id: String
    var position: Int
    var movementKey: String
    var movementName: String
    var pattern: String
    /// Load / time / distance entry (e.g. `225 lb`, `3:42`).
    var loadText: String
    var notes: String

    var sessionResult: SessionResult?

    init(
        id: String = UUID().uuidString,
        position: Int,
        movementKey: String,
        movementName: String,
        pattern: String,
        loadText: String = "",
        notes: String = ""
    ) {
        self.id = id
        self.position = position
        self.movementKey = movementKey
        self.movementName = movementName
        self.pattern = pattern
        self.loadText = loadText
        self.notes = notes
    }

    var detailLine: String {
        let parts = [loadText, notes]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.joined(separator: " · ")
    }
}
