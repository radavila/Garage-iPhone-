import Foundation
import SwiftData

@Model
final class Gym {
    /// Stable id — app-level uniqueness; CloudKit sync forbids @Attribute(.unique).
    var id: String
    var name: String
    /// See `GymTemplateKey.rawValue`.
    var templateKey: String?
    var isDefault: Bool
    var createdAt: Date
    var updatedAt: Date

    @Relationship(deleteRule: .cascade, inverse: \GymEquipment.gym)
    var equipment: [GymEquipment]

    init(
        id: String = UUID().uuidString,
        name: String,
        templateKey: String? = nil,
        isDefault: Bool = false,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        equipment: [GymEquipment] = []
    ) {
        self.id = id
        self.name = name
        self.templateKey = templateKey
        self.isDefault = isDefault
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.equipment = equipment
    }

    var template: GymTemplateKey? {
        guard let templateKey else { return nil }
        return GymTemplateKey(rawValue: templateKey)
    }

    /// Enabled equipment keys currently in this gym’s inventory.
    var enabledEquipmentKeys: Set<String> {
        Set(equipment.filter(\.enabled).map(\.equipmentKey))
    }

    var enabledPieceCount: Int {
        equipment.filter(\.enabled).count
    }

    /// Enabled keys plus discrete weight/height sets for programming.
    var inventoryProfile: GymInventoryProfile {
        GymInventoryProfile.from(gym: self)
    }
}
