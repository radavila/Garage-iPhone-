import SwiftUI

struct WatchRootView: View {
    @EnvironmentObject private var store: WatchSessionStore
    @State private var path = NavigationPath()

    var body: some View {
        Group {
            switch store.finishPhase {
            case .idle:
                NavigationStack(path: $path) {
                    WatchTodayView(path: $path)
                        .navigationDestination(for: WatchRoute.self) { route in
                            switch route {
                            case .logScore:
                                WatchLogScoreView(path: $path)
                            }
                        }
                }
            case .celebration:
                if let workout = store.payload.workout {
                    WatchCelebrationView(
                        workout: workout,
                        gymName: store.payload.activeGymName
                    ) {
                        store.completeCelebration()
                    }
                } else {
                    WatchTodayView(path: $path)
                }
            case .newBest:
                WatchNewBestView(
                    records: store.finishRecords,
                    durationSeconds: store.finishDurationSeconds ?? store.payload.workout?.durationSeconds,
                    timeDomain: store.finishTimeDomain ?? store.payload.workout?.timeDomain
                ) {
                    store.dismissNewBest()
                }
            case .scaling:
                WatchScalingView(
                    line: store.finishScalingLine
                        ?? store.payload.workout?.scalingLine
                        ?? "Time: Not enough time data · Load: Not enough load data"
                ) {
                    store.dismissScaling()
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
