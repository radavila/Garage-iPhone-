import SwiftData
import SwiftUI

/// Progress tab: this week, filters, PR board, weekly volume, and history. Read-only.
struct ProgressTabView: View {
    @Query(sort: \SessionResult.loggedAt, order: .reverse) private var results: [SessionResult]
    @Query private var workouts: [Workout]
    @Query private var gyms: [Gym]
    @Query(sort: \Movement.sortOrder) private var movements: [Movement]
    @Query private var settingsRows: [UserSettings]

    @ObservedObject private var entitlements = EntitlementManager.shared
    @State private var filter = ProgressFilter()
    @State private var path: [ProgressRoute] = []
    @State private var showAllRecords = false

    private let calendar = Calendar.current
    private static let boardPreviewCount = 6

    private var effortScale: EffortScale { settingsRows.first?.effortScale ?? .default }

    var body: some View {
        let now = Date()
        let allSessions = ProgressSnapshots.sessions(results: results, workouts: workouts, movements: movements)
        let gymNames = ProgressSnapshots.gymNames(gyms)
        let barbellKeys = ProgressSnapshots.barbellKeys(movements)
        let filtered = ProgressService.apply(
            filter,
            to: allSessions,
            knownGymIds: Set(gymNames.keys),
            now: now,
            calendar: calendar
        )

        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    GarageWordmark()
                        .frame(maxWidth: .infinity)

                    GarageSectionHeader(title: "Progress", subtitle: "History, records, and trends")

                    if !entitlements.canUse(.progress) {
                        LockedFeatureCard(feature: .progress) {
                            entitlements.request(.progress)
                        }
                    } else if allSessions.isEmpty {
                        GarageEmptyState(
                            title: "Nothing logged yet",
                            message: "Finish a session from Today and log your sets. Your history, personal records, estimated 1RM, and weekly charts appear here after the first log.",
                            systemImage: "chart.line.uptrend.xyaxis"
                        )
                        .accessibilityIdentifier("progress-empty")
                        mondayReviewEntry
                    } else {
                        ProgressSummaryCard(
                            summary: ProgressService.weekSummary(
                                sessions: allSessions,
                                planned: ProgressSnapshots.planned(workouts),
                                now: now,
                                calendar: calendar
                            )
                        )

                        mondayReviewEntry

                        ProgressFilterBar(
                            filter: $filter,
                            gymOptions: ProgressService.gymOptions(sessions: allSessions, gymNames: gymNames)
                        )

                        if filtered.isEmpty {
                            GarageEmptyState(
                                title: "No logs match",
                                message: "Try another gym, a longer range, or All patterns.",
                                systemImage: "line.3.horizontal.decrease.circle"
                            )
                        } else {
                            PRBoardSection(
                                rows: ProgressService.board(filtered, barbellKeys: barbellKeys),
                                previewCount: Self.boardPreviewCount,
                                showAll: $showAllRecords
                            )

                            WeeklyVolumeChart(
                                weeks: ProgressService.weeklyVolume(
                                    filtered,
                                    start: filter.range.start(now: now, calendar: calendar),
                                    now: now,
                                    calendar: calendar
                                ),
                                now: now
                            )

                            EffortTrendChart(
                                weeks: ProgressService.weeklyRPE(
                                    filtered,
                                    start: filter.range.start(now: now, calendar: calendar),
                                    now: now,
                                    calendar: calendar
                                ),
                                movements: ProgressService.rpeByMovement(filtered)
                            )

                            ProgressHistorySection(
                                groups: ProgressService.history(filtered, calendar: calendar),
                                gymNames: gymNames,
                                now: now,
                                calendar: calendar
                            )
                        }
                    }
                }
                .garageScrollContent()
            }
            .garageScreen()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ProgressRoute.self) { route in
                switch route {
                case .session(let id):
                    if let session = allSessions.first(where: { $0.id == id }) {
                        SessionDetailView(session: session, gymNames: gymNames, effortScale: effortScale)
                    }
                case .movement(let key):
                    if let detail = ProgressService.detail(movementKey: key, sessions: filtered, barbellKeys: barbellKeys)
                        ?? ProgressService.detail(movementKey: key, sessions: allSessions, barbellKeys: barbellKeys) {
                        MovementDetailView(
                            detail: detail,
                            gymNames: gymNames,
                            filterLabel: filterLabel(gymNames: gymNames)
                        )
                    }
                case .mondayReview:
                    MondayReviewView(showsClose: false) {
                        if !path.isEmpty { path.removeLast() }
                    }
                }
            }
        }
        .onAppear(perform: applyLaunchRoute)
    }

    private func filterLabel(gymNames: [String: String]) -> String {
        let gym: String
        switch filter.gym {
        case .all: gym = "All gyms"
        case .gym(let id): gym = gymNames[id] ?? "Deleted gym"
        case .deleted: gym = "Deleted gym"
        case .unknown: gym = "Unknown gym"
        }
        var parts = [gym, filter.range.label]
        if let pattern = filter.pattern { parts.append(pattern.label) }
        return parts.joined(separator: " · ")
    }

    private func applyLaunchRoute() {
        guard path.isEmpty, let key = ScreenshotLaunch.progressMovementKey else { return }
        if key.hasPrefix("session:") {
            let index = Int(key.dropFirst("session:".count)) ?? 0
            if results.indices.contains(index) { path = [.session(results[index].id)] }
        } else if key == "monday-review" {
            path = [.mondayReview]
        } else {
            path = [.movement(key)]
        }
    }

    private var mondayReviewEntry: some View {
        Group {
            if entitlements.canUse(.mondayReview) {
                Button {
                    path.append(.mondayReview)
                } label: {
                    ProgressCard {
                        GarageEyebrow(text: "MONDAY REVIEW")
                        Text("Last week's digest and one adjustment for this week")
                            .font(GarageTheme.body(15, weight: .semibold))
                            .foregroundStyle(GarageTheme.primaryText)
                        Text("Open any day. On Monday this is last week's coaching review.")
                            .font(GarageTheme.body(13))
                            .foregroundStyle(GarageTheme.secondaryText)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("progress-monday-review")
            } else {
                LockedFeatureCard(feature: .mondayReview) {
                    entitlements.request(.mondayReview)
                }
            }
        }
    }
}

struct ProgressSummaryCard: View {
    let summary: ProgressWeekSummary

    var body: some View {
        ProgressCard {
            GarageEyebrow(text: "THIS WEEK · ALL GYMS")
            HStack(alignment: .top, spacing: 12) {
                stat(value: "\(summary.sessionsDone)/\(summary.sessionsPlanned)", label: "sessions")
                stat(value: "\(summary.completedSets)", label: "sets done")
                stat(value: "\(summary.conditioningMinutes)", label: "conditioning min")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("progress-summary")
    }

    private func stat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(GarageTheme.stat(31))
                .foregroundStyle(GarageTheme.primaryText)
            Text(label)
                .font(.caption)
                .foregroundStyle(GarageTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension ScreenshotLaunch {
    /// `-GarageProgressRoute back_squat` opens that movement; `session:0` opens the newest session.
    static var progressMovementKey: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-GarageProgressRoute"), args.indices.contains(idx + 1) else { return nil }
        return args[idx + 1]
    }
}

#Preview {
    ProgressTabView()
        .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
