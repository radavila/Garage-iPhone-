import Foundation
import SwiftData

/// Priority-ordered stimulus-preserving swap from one movement to another.
@Model
final class MovementSubstitution {
    @Attribute(.unique) var id: String
    var fromMovementKey: String
    var toMovementKey: String
    /// Lower runs first when multiple substitutes exist for the same source.
    var priority: Int
    var notes: String

    init(
        id: String = UUID().uuidString,
        fromMovementKey: String,
        toMovementKey: String,
        priority: Int,
        notes: String = ""
    ) {
        self.id = id
        self.fromMovementKey = fromMovementKey
        self.toMovementKey = toMovementKey
        self.priority = priority
        self.notes = notes
    }
}
