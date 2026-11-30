import Foundation
import SwiftData

@Model
final class GymEquipment {
    var id: String
    /// Stable catalog key (e.g. `barbell`, `rower`).
    var equipmentKey: String
    var quantity: Int
    var enabled: Bool

    var gym: Gym?

    init(
        id: String = UUID().uuidString,
        equipmentKey: String,
        quantity: Int = 1,
        enabled: Bool = true
    ) {
        self.id = id
        self.equipmentKey = equipmentKey
        self.quantity = quantity
        self.enabled = enabled
    }
}
