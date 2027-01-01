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
        GarageTheme.applyChrome()
        #if DEBUG
        ProgressDemoSeeder.seedIfRequested(context: container.mainContext)
        #endif
        PhoneWatchBridge.shared.activate(modelContext: container.mainContext)
        GuidedSessionCenter.shared.activate(modelContext: container.mainContext)
        EntitlementManager.shared.start()
        LimitationScreenshot.applyIfNeeded(context: container.mainContext)
        Task { await MondayReviewScheduler.rescheduleIfEnabled() }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}
