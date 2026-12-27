import SwiftData
import SwiftUI

/// Owns the startup loading → onboarding or main tabs transition.
struct RootView: View {
    @Query private var settingsRows: [UserSettings]
    @State private var showLoading = true

    /// Minimum time the loading screen stays up so cold launches still feel intentional.
    private let minimumLoadingNanoseconds: UInt64 = 1_050_000_000

    /// Any completed row counts so a synced settings row from another device also skips setup.
    private var needsOnboarding: Bool {
        !settingsRows.contains(where: \.hasCompletedOnboarding)
    }

    var body: some View {
        ZStack {
            Group {
                if needsOnboarding {
                    OnboardingView(mode: .firstRun)
                        .transition(.opacity)
                } else {
                    ContentView()
                        .transition(.opacity)
                }
            }
            .opacity(showLoading ? 0 : 1)
            .allowsHitTesting(!showLoading)
            .accessibilityHidden(showLoading)

            if showLoading {
                GarageLoadingView()
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: showLoading)
        .animation(.easeInOut(duration: 0.35), value: needsOnboarding)
        .task {
            CloudSyncService.shared.clearPendingRestartIfApplied()
            try? await Task.sleep(nanoseconds: minimumLoadingNanoseconds)
            showLoading = false
        }
    }
}

#Preview {
    RootView()
        .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
