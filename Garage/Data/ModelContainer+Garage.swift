import Foundation
import SwiftData

enum GarageModelContainer {
    static func make(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([
            EquipmentCatalogItem.self,
            Movement.self,
            UserSettings.self,
        ])
        let configuration = ModelConfiguration(
            "Garage",
            schema: schema,
            isStoredInMemoryOnly: inMemory
        )
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(container)
        try SeedData.seedIfNeeded(context: context)
        return container
    }
}
