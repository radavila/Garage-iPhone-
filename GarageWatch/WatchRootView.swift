import SwiftUI

struct WatchRootView: View {
    @EnvironmentObject private var store: WatchSessionStore
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            WatchTodayView(path: $path)
                .navigationDestination(for: WatchRoute.self) { route in
                    switch route {
                    case .logScore:
                        WatchLogScoreView(path: $path)
                    }
                }
        }
        .onAppear {
            store.refreshFromContext()
        }
    }
}

enum WatchRoute: Hashable {
    case logScore
}

#Preview {
    WatchRootView()
        .environmentObject(WatchSessionStore())
}
