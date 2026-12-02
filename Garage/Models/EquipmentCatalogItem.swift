import Foundation
import SwiftData

/// Stable equipment catalog keys shared by gym inventories and movement tags.
@Model
final class EquipmentCatalogItem {
    /// Stable catalog key — uniqueness enforced in seed, not CloudKit (unique attrs unsupported).
    var key: String
    var name: String
    var category: String
    var sortOrder: Int
    /// See `EquipmentAttributeKind.rawValue` — `none` | `weightSet` | `heightSet`.
    var attributeKindRaw: String = EquipmentAttributeKind.none.rawValue
    /// See `EquipmentAttributeUnit.rawValue` — default unit for new gym rows.
    var defaultUnitRaw: String = EquipmentAttributeUnit.lb.rawValue

    init(
        key: String,
        name: String,
        category: String,
        sortOrder: Int = 0,
        attributeKind: EquipmentAttributeKind = .none,
        defaultUnit: EquipmentAttributeUnit = .lb
    ) {
        self.key = key
        self.name = name
        self.category = category
        self.sortOrder = sortOrder
        self.attributeKindRaw = attributeKind.rawValue
        self.defaultUnitRaw = defaultUnit.rawValue
    }

    var attributeKind: EquipmentAttributeKind {
        get { EquipmentAttributeKind(rawValue: attributeKindRaw) ?? .none }
        set { attributeKindRaw = newValue.rawValue }
    }

    var defaultUnit: EquipmentAttributeUnit {
        get { EquipmentAttributeUnit(rawValue: defaultUnitRaw) ?? .lb }
        set { defaultUnitRaw = newValue.rawValue }
    }
}
