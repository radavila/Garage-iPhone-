import SwiftUI
import SwiftData

struct LogResultsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var settingsRows: [UserSettings]

    let workout: Workout
    var onFinished: ((SessionResult) -> Void)?

    @State private var draft = LogDraft(slots: [])
    @State private var hints: [Int: LastTimeHint] = [:]
    @State private var plateProfiles: [String: GymInventoryProfile] = [:]
    @State private var didLoad = false

    private var effortScale: EffortScale {
        settingsRows.first?.effortScale ?? .default
    }

    private var dayLabel: String {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.setLocalizedDateFormatFromTemplate("EEE")
        return formatter.string(from: workout.scheduledDate)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header

                    scoreBlock
                    if let line = draft.conditioning?.historyLine {
                        Text(line)
                            .font(GarageTheme.body(14, weight: .semibold))
                            .foregroundStyle(GarageTheme.primaryText)
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("log-conditioning-score")
                    }

                    VStack(spacing: 14) {
                        ForEach($draft.slots) { $slot in
                            SlotLogCard(
                                slot: $slot,
                                hint: hints[slot.position],
                                effortScale: effortScale,
                                plateProfile: plateProfiles[slot.movementKey]
                            )
                        }
                    }

                    Text("Only sets marked done count toward last time and records.")
                        .font(.caption)
                        .foregroundStyle(GarageTheme.mutedText)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .multilineTextAlignment(.center)

                    GaragePrimaryButton(title: "SAVE RESULT") {
                        save(skipDetails: false)
                    }
                    .accessibilityLabel("Save result")

                    Button("Skip") {
                        save(skipDetails: true)
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(GarageTheme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                    .accessibilityLabel("Skip logging details")
                }
                .garageScrollContent()
            }
            .scrollDismissesKeyboard(.interactively)
            .garageScreen()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(GarageTheme.steelBright)
                }
            }
            .toolbarBackground(GarageTheme.charcoal.opacity(0.9), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .onAppear(perform: loadIfNeeded)
        .onChange(of: draft) { _, newValue in
            guard didLoad else { return }
            LogDraftBuilder.autosave(newValue, workout: workout, context: modelContext)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            GarageWordmark()
                .frame(maxWidth: .infinity)
            Text("Log results")
                .font(.title2.weight(.semibold))
                .foregroundStyle(GarageTheme.primaryText)
            Text("\(workout.title) · \(dayLabel)")
                .font(.subheadline)
                .foregroundStyle(GarageTheme.secondaryText)
        }
    }

    private var scoreBlock: some View {
        VStack(spacing: 6) {
            TextField("—", text: $draft.scoreText)
                .keyboardType(.numberPad)
                .font(GarageTheme.stat(46))
                .multilineTextAlignment(.center)
                .foregroundStyle(GarageTheme.primaryText)
                .frame(maxWidth: .infinity)
                .onChange(of: draft.scoreText) { _, newValue in
                    let digits = String(newValue.filter(\.isNumber).prefix(3))
                    if digits != newValue { draft.scoreText = digits }
                }
                .accessibilityLabel("Session score, optional")

            Text("Session score (optional)")
                .font(.subheadline)
                .foregroundStyle(GarageTheme.secondaryText)
            Text("Your own 1–100 rating of the session; leave blank if you don’t score.")
                .font(.caption)
                .foregroundStyle(GarageTheme.mutedText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }

    private func loadIfNeeded() {
        guard !didLoad else { return }
        draft = LogDraftBuilder.load(workout: workout, context: modelContext)
        hints = LastTimeService.hints(
            for: draft.slots.map { (position: $0.position, movementKey: $0.movementKey) },
            workoutId: workout.id,
            context: modelContext
        )
        plateProfiles = LogDraftBuilder.plateProfiles(for: draft, workout: workout, context: modelContext)
        didLoad = true
    }

    private func save(skipDetails: Bool) {
        let score = min(Int(draft.scoreText.filter(\.isNumber)) ?? 0, 100)

        let result = SessionCompletionService.complete(
            workout: workout,
            score: score,
            skipDetails: skipDetails,
            slotDrafts: skipDetails ? [] : LogDraftBuilder.completionDrafts(draft),
            context: modelContext
        )

        PhoneWatchBridge.shared.publishTodayIfPossible()
        onFinished?(result)
        dismiss()
    }
}

#Preview {
    LogResultsPreviewHost()
}

private struct LogResultsPreviewHost: View {
    private let container = try! GarageModelContainer.make(inMemory: true)

    var body: some View {
        let workout = (try? container.mainContext.fetch(FetchDescriptor<Workout>()))?.first
        Group {
            if let workout {
                LogResultsView(workout: workout)
            } else {
                Text("No workout")
            }
        }
        .modelContainer(container)
    }
}
