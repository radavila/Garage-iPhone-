import SwiftUI
import SwiftData

@main
struct GarageApp: App {
    private let container: ModelContainer

    init() {
        do {
            container = try GarageModelContainer.make()
        } catch {
            fatalError("Failed to create Garage model container: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(container)
    }
}
