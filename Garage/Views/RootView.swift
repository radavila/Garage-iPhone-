import SwiftUI

/// Owns the startup loading → main tabs transition.
struct RootView: View {
    @State private var showLoading = true

    /// Minimum time the loading screen stays up so cold launches still feel intentional.
    private let minimumLoadingNanoseconds: UInt64 = 1_050_000_000

    var body: some View {
        ZStack {
            ContentView()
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
