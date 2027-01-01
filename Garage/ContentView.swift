import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab = ScreenshotLaunch.initialTab
    @ObservedObject private var finishCoordinator = SessionFinishCoordinator.shared
    @ObservedObject private var entitlements = EntitlementManager.shared
    @Query private var settingsRows: [UserSettings]
    @State private var showMondayReview = ScreenshotLaunch.openMondayReview

    var body: some View {
        TabView(selection: $selectedTab) {
            TodayView()
                .tabItem {
                    Label("Today", systemImage: "scope")
                }
                .tag(0)

            WeekView()
                .tabItem {
                    Label("Week", systemImage: "calendar")
                }
                .tag(1)

            ProgressTabView()
                .tabItem {
                    Label("Progress", systemImage: "chart.line.uptrend.xyaxis")
                }
                .tag(2)

            GymsView()
                .tabItem {
                    Label("Gyms", systemImage: "dumbbell.fill")
                }
                .tag(3)

            MoreView()
                .tabItem {
                    Label("More", systemImage: "ellipsis")
                }
                .tag(4)
        }
        .tint(GarageTheme.accentBright)
        .toolbarBackground(GarageTheme.background, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .toolbarColorScheme(.dark, for: .tabBar)
        .onAppear {
            finishCoordinator.isAppActive = scenePhase == .active
        }
        .onChange(of: scenePhase) { _, phase in
            finishCoordinator.isAppActive = phase == .active
            if phase == .active {
                Task { await MondayReviewScheduler.rescheduleIfEnabled() }
            }
        }
        .onAppear(perform: offerMondayReview)
        .sheet(isPresented: $showMondayReview) {
            NavigationStack {
                MondayReviewView()
            }
        }
        .fullScreenCover(item: Binding(
            get: { finishCoordinator.presented },
            set: { finishCoordinator.presented = $0 }
        )) { presentation in
            switch presentation {
            case .celebration(let snapshot):
                WorkoutCelebrationView(snapshot: snapshot) {
                    finishCoordinator.completeCelebration(context: modelContext)
                }
            case .newBest(let snapshot, let durationSeconds, let timeDomain):
                NewBestView(
                    snapshot: snapshot,
                    durationSeconds: durationSeconds,
                    timeDomain: timeDomain
                ) {
                    finishCoordinator.dismissNewBest(context: modelContext)
                }
            case .scaling(let snapshot):
                ScalingResultView(snapshot: snapshot) {
                    finishCoordinator.dismissScaling()
                }
            }
        }
        .sheet(isPresented: $entitlements.paywallPresented) {
            PaywallView(entitlements: entitlements)
        }
    }

    private func offerMondayReview() {
        guard !ScreenshotLaunch.openMondayReview else {
            showMondayReview = true
            return
        }
        guard entitlements.canUse(.mondayReview) else { return }
        guard settingsRows.contains(where: \.hasCompletedOnboarding) else { return }
        let calendar = Calendar.current
        guard MondayReviewService.isMonday(Date(), calendar: calendar) else { return }
        let week = MondayReviewService.reviewWeekStart(now: Date(), calendar: calendar)
        if MondayReviewStore.decision(for: week, calendar: calendar) == nil {
            showMondayReview = true
        }
    }
}

/// Optional screenshot / demo routing via launch args or UserDefaults.
enum ScreenshotLaunch {
    static var initialTab: Int {
        if let arg = intArg("-GarageTab") { return arg }
        if UserDefaults.standard.object(forKey: "GarageTab") != nil {
            let defaults = UserDefaults.standard.integer(forKey: "GarageTab")
            if (0...4).contains(defaults) { return defaults }
        }
        return 0
    }

    static var openMondayReview: Bool {
        ProcessInfo.processInfo.arguments.contains("-GarageMondayReview")
            || UserDefaults.standard.bool(forKey: "GarageMondayReview")
    }

    static var openFirstGym: Bool {
        ProcessInfo.processInfo.arguments.contains("-GarageOpenFirstGym")
            || UserDefaults.standard.bool(forKey: "GarageOpenFirstGym")
    }

    static var focusEquipmentKey: String? {
        if let key = stringArg("-GarageFocusEquipment") { return key }
        let key = UserDefaults.standard.string(forKey: "GarageFocusEquipment") ?? ""
        return key.isEmpty ? nil : key
    }

    private static func intArg(_ flag: String) -> Int? {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: flag),
              args.indices.contains(idx + 1),
              let value = Int(args[idx + 1]),
              (0...4).contains(value) else { return nil }
        return value
    }

    private static func stringArg(_ flag: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: flag),
              args.indices.contains(idx + 1) else { return nil }
        return args[idx + 1]
    }
}

#Preview {
    ContentView()
        .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
