import Foundation
import SwiftData

@Model
final class Movement {
    @Attribute(.unique) var key: String
    var name: String
    /// Pattern raw value: squat | hinge | press | pull | monostructural | core
    var pattern: String
    /// Equipment catalog keys required to perform this movement as prescribed.
    var requiredEquipmentKeys: [String]
    var sortOrder: Int

    init(
        key: String,
        name: String,
        pattern: MovementPattern,
        requiredEquipmentKeys: [String] = [],
        sortOrder: Int = 0
    ) {
        self.key = key
        self.name = name
        self.pattern = pattern.rawValue
        self.requiredEquipmentKeys = requiredEquipmentKeys
        self.sortOrder = sortOrder
    }

    var movementPattern: MovementPattern {
        MovementPattern(rawValue: pattern) ?? .core
    }
}
