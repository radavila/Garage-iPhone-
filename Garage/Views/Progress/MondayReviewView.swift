import SwiftData
import SwiftUI

/// Monday review screen. The summary is the one solid-orange focal card.
struct MondayReviewView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \SessionResult.loggedAt, order: .reverse) private var results: [SessionResult]
    @Query private var workouts: [Workout]
    @Query(sort: \Movement.sortOrder) private var movements: [Movement]
    @Query private var settingsRows: [UserSettings]

    var showsClose: Bool = true
    var onBack: (() -> Void)? = nil

    @State private var statusMessage: String?
    @State private var reminderOn = MondayReviewStore.reminderEnabled
    @ObservedObject private var entitlements = EntitlementManager.shared

    private let calendar = Calendar.current

    private var review: MondayReview {
        MondayReviewService.build(
            sessions: ProgressSnapshots.sessions(results: results, workouts: workouts, movements: movements),
            planned: ProgressSnapshots.planned(workouts),
            trainingDaysPerWeek: settingsRows.first?.trainingDaysPerWeek ?? 0,
            now: Date(),
            calendar: calendar
        )
    }

    private var decision: MondayReviewDecision? {
        MondayReviewStore.decision(for: review.reviewWeekStart, calendar: calendar)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                GarageWordmark()
                    .frame(maxWidth: .infinity)

                if !showsClose {
                    Button("Back") { onBack?() }
                        .font(GarageTheme.body(15, weight: .semibold))
                        .foregroundStyle(GarageTheme.accentBright)
                        .accessibilityIdentifier("monday-review-back")
                }

                GarageSectionHeader(title: "Monday review", subtitle: weekSubtitle)

                if !entitlements.canUse(.mondayReview) {
                    LockedFeatureCard(feature: .mondayReview) {
                        entitlements.request(.mondayReview)
                    }
                } else {
                    summaryCard
                    sessionsCard
                    patternCard
                    bestsCard
                    effortCard
                    if let warmUp = review.warmUp {
                        warmUpCard(warmUp)
                    }
                    adjustmentCard
                    reminderCard
                    if let statusMessage {
                        Text(statusMessage)
                            .font(GarageTheme.body(13))
                            .foregroundStyle(GarageTheme.secondaryText)
                    }
                }
            }
            .garageScrollContent()
        }
        .garageScreen()
        .toolbar {
            if showsClose {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(GarageTheme.primaryText)
                }
            }
        }
        .onAppear {
            MondayReviewStore.hasOpenedReview = true
        }
        .accessibilityIdentifier("monday-review")
    }

    private var weekSubtitle: String {
        "Week of \(ProgressFormat.shortDay(review.reviewWeekStart)) · last week"
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("LAST WEEK")
                .font(GarageTheme.display(22, weight: .heavy))
                .foregroundStyle(.white)
                .tracking(0.5)
            HStack(alignment: .top, spacing: 12) {
                focalStat("\(review.summary.sessionsDone)/\(review.summary.sessionsPlanned)", "sessions")
                focalStat("\(review.summary.completedSets)", "sets")
                focalStat("\(review.summary.conditioningMinutes)", "cond. min")
            }
            Text(review.adjustment.title)
                .font(GarageTheme.body(15, weight: .semibold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: GarageTheme.cardRadius, style: .continuous)
                .fill(GarageTheme.accent)
        )
        .accessibilityIdentifier("monday-review-focal")
    }

    private func focalStat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(GarageTheme.stat(31))
                .foregroundStyle(.white)
            Text(label.uppercased())
                .font(GarageTheme.eyebrow(11))
                .foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var sessionsCard: some View {
        ProgressCard {
            GarageEyebrow(text: "SESSIONS")
            Text("\(review.summary.sessionsDone) of \(review.summary.sessionsPlanned) planned sessions logged")
                .font(GarageTheme.body(15, weight: .semibold))
                .foregroundStyle(GarageTheme.primaryText)
        }
    }

    private var patternCard: some View {
        ProgressCard {
            GarageEyebrow(text: "SETS AND VOLUME")
            if review.patterns.isEmpty {
                Text("No completed sets last week.")
                    .font(GarageTheme.body(14))
                    .foregroundStyle(GarageTheme.secondaryText)
            } else {
                ForEach(review.patterns) { row in
                    HStack {
                        Text(row.pattern.uppercased())
                            .font(GarageTheme.display(18, weight: .heavy))
                            .foregroundStyle(GarageTheme.primaryText)
                        Spacer()
                        Text("\(row.sets)")
                            .font(GarageTheme.stat(22))
                            .foregroundStyle(GarageTheme.primaryText)
                        Text("sets")
                            .font(GarageTheme.body(12))
                            .foregroundStyle(GarageTheme.secondaryText)
                        if row.volumePounds > 0 {
                            Text("\(SetNumberFormat.number(row.volumePounds.rounded())) lb")
                                .font(GarageTheme.stat(18))
                                .foregroundStyle(GarageTheme.secondaryText)
                        }
                    }
                }
            }
        }
    }

    private var bestsCard: some View {
        ProgressCard {
            GarageEyebrow(text: "NEW BESTS")
            if review.newBests.isEmpty {
                Text("No new best loads last week.")
                    .font(GarageTheme.body(14))
                    .foregroundStyle(GarageTheme.secondaryText)
            } else {
                ForEach(review.newBests) { best in
                    HStack {
                        Text(best.movementName)
                            .font(GarageTheme.body(15, weight: .semibold))
                            .foregroundStyle(GarageTheme.primaryText)
                        Spacer()
                        Text(best.text)
                            .font(GarageTheme.stat(20))
                            .foregroundStyle(GarageTheme.primaryText)
                    }
                }
            }
        }
    }

    private var effortCard: some View {
        ProgressCard {
            GarageEyebrow(text: "EFFORT")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(review.rpeThisWeek.map { String(format: "%.1f", $0) } ?? "—")
                    .font(GarageTheme.stat(31))
                    .foregroundStyle(GarageTheme.primaryText)
                Text("avg RPE")
                    .font(GarageTheme.body(13))
                    .foregroundStyle(GarageTheme.secondaryText)
            }
            Text(review.rpeTrend.label)
                .font(GarageTheme.body(14))
                .foregroundStyle(GarageTheme.secondaryText)
        }
    }

    private func warmUpCard(_ warmUp: MondayReviewWarmUp) -> some View {
        ProgressCard {
            GarageEyebrow(text: "WARM-UP")
            Text(warmUp.line)
                .font(GarageTheme.body(15, weight: .semibold))
                .foregroundStyle(GarageTheme.primaryText)
            Text("Skipped \(warmUp.skipped) · partly done \(warmUp.partial). A skipped warm-up is never a missed workout.")
                .font(GarageTheme.body(13))
                .foregroundStyle(GarageTheme.secondaryText)
        }
        .accessibilityIdentifier("monday-review-warmup")
    }

    private var adjustmentCard: some View {
        ProgressCard {
            GarageEyebrow(text: "THIS WEEK")
            Text(review.adjustment.title)
                .font(GarageTheme.display(22, weight: .heavy))
                .foregroundStyle(GarageTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(review.adjustment.detail)
                .font(GarageTheme.body(14))
                .foregroundStyle(GarageTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if let decision {
                Text(decision == .accepted ? "Accepted." : "Kept as-is.")
                    .font(GarageTheme.body(14, weight: .semibold))
                    .foregroundStyle(GarageTheme.primaryText)
                    .accessibilityIdentifier("monday-review-decision")
            } else {
                GaragePrimaryButton(title: "Accept") { accept() }
                    .accessibilityIdentifier("monday-review-accept")
                GarageGhostButton(title: "Keep as-is") { keep() }
                    .accessibilityIdentifier("monday-review-keep")
            }
        }
    }

    private var reminderCard: some View {
        ProgressCard {
            GarageEyebrow(text: "REMINDER")
            Text("Optional Monday morning note. Sweat Buddy asks for notification permission here, not on first launch.")
                .font(GarageTheme.body(13))
                .foregroundStyle(GarageTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if reminderOn {
                GarageGhostButton(title: "Turn off Monday reminder") {
                    MondayReviewScheduler.disable()
                    reminderOn = false
                }
                .accessibilityIdentifier("monday-review-reminder-off")
            } else {
                GarageGhostButton(title: "Remind me Monday morning") {
                    Task {
                        reminderOn = await MondayReviewScheduler.enableIfAllowed(
                            hasCompletedOnboarding: settingsRows.first?.hasCompletedOnboarding ?? false
                        )
                    }
                }
                .accessibilityIdentifier("monday-review-reminder")
            }
        }
    }

    private func accept() {
        do {
            statusMessage = try MondayReviewApplier.accept(review, context: modelContext)
            MondayReviewStore.save(.accepted, for: review.reviewWeekStart, calendar: calendar)
        } catch {
            statusMessage = "Could not apply that change."
        }
    }

    private func keep() {
        MondayReviewStore.save(.kept, for: review.reviewWeekStart, calendar: calendar)
        statusMessage = "Kept this week's plan as-is."
    }
}
