import SwiftUI

@main
struct GarageWatchApp: App {
    @StateObject private var sessionStore = WatchSessionStore()

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environmentObject(sessionStore)
        }
    }
}
