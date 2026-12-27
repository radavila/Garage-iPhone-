import Foundation
import SwiftData

@Model
final class GymEquipment {
    var id: String
    /// Stable catalog key (e.g. `barbell`, `rower`).
    var equipmentKey: String
    var quantity: Int
    var enabled: Bool
    /// See `EquipmentAttributeUnit.rawValue`.
    var attributeUnitRaw: String = EquipmentAttributeUnit.lb.rawValue
    /// JSON array of Doubles, e.g. `[10,15,20,25]`.
    var attributeValuesJSON: String = "[]"

    var gym: Gym?

    init(
        id: String = UUID().uuidString,
        equipmentKey: String,
        quantity: Int = 1,
        enabled: Bool = true,
        attributeUnit: EquipmentAttributeUnit? = nil,
        attributeValues: [Double] = []
    ) {
        self.id = id
        self.equipmentKey = equipmentKey
        self.quantity = quantity
        self.enabled = enabled
        self.attributeUnitRaw = (attributeUnit ?? EquipmentAttributeDefaults.unit(for: equipmentKey)).rawValue
        self.attributeValuesJSON = Self.encodeValues(attributeValues)
    }

    var attributeUnit: EquipmentAttributeUnit {
        get { EquipmentAttributeUnit(rawValue: attributeUnitRaw) ?? EquipmentAttributeDefaults.unit(for: equipmentKey) }
        set { attributeUnitRaw = newValue.rawValue }
    }

    var attributeValues: [Double] {
        get { Self.decodeValues(attributeValuesJSON) }
        set { attributeValuesJSON = Self.encodeValues(newValue) }
    }

    var attributeKind: EquipmentAttributeKind {
        EquipmentAttributeDefaults.kind(for: equipmentKey)
    }

    var attributeSummary: String? {
        EquipmentAttributeDefaults.formatSummary(values: attributeValues, unit: attributeUnit)
    }

    /// Apply catalog defaults when enabling a row with an empty set. Bar weights stay empty, which plate math
    /// reads as the default bar for the gym's plate unit.
    func ensureDefaultAttributesIfNeeded() {
        guard attributeKind != .none, attributeValues.isEmpty, equipmentKey != EquipmentAttributeDefaults.barbellKey else { return }
        attributeUnit = EquipmentAttributeDefaults.unit(for: equipmentKey)
        attributeValues = EquipmentAttributeDefaults.suggestedValues(for: equipmentKey)
    }

    static func encodeValues(_ values: [Double]) -> String {
        let uniqueSorted = Array(Set(values.filter { $0 > 0 })).sorted()
        guard let data = try? JSONEncoder().encode(uniqueSorted),
              let string = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return string
    }

    static func decodeValues(_ json: String) -> [Double] {
        guard let data = json.data(using: .utf8),
              let values = try? JSONDecoder().decode([Double].self, from: data) else {
            return []
        }
        return Array(Set(values.filter { $0 > 0 })).sorted()
    }
}
