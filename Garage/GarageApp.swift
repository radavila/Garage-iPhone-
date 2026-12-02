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
        // Refresh published sync state after preferences may have changed during store open.
        CloudSyncService.shared.refreshFromPreferences()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(container)
    }
}
