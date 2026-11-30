import Foundation
import SwiftData

/// Stable equipment catalog keys shared by gym inventories and movement tags.
@Model
final class EquipmentCatalogItem {
    @Attribute(.unique) var key: String
    var name: String
    var category: String
    var sortOrder: Int

    init(key: String, name: String, category: String, sortOrder: Int = 0) {
        self.key = key
        self.name = name
        self.category = category
        self.sortOrder = sortOrder
    }
}
