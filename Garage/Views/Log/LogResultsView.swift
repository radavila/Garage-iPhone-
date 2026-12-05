import SwiftUI
import SwiftData

struct LogResultsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let workout: Workout
    var onFinished: (() -> Void)?

    @State private var scoreText: String = "87"
    @State private var slotDrafts: [SlotDraft] = []

    struct SlotDraft: Identifiable {
        let id: String
        let position: Int
        let movementKey: String
        let movementName: String
        let pattern: String
        var loadText: String
        var notes: String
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
                VStack(alignment: .leading, spacing: 28) {
                    header

                    scoreBlock

                    slotList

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
        .onAppear {
            if slotDrafts.isEmpty {
                slotDrafts = workout.orderedSlots.map { slot in
                    let suggestion = suggestedEntry(for: slot)
                    return SlotDraft(
                        id: slot.id,
                        position: slot.position,
                        movementKey: slot.movementKey,
                        movementName: slot.movementName,
                        pattern: slot.pattern,
                        loadText: suggestion.load,
                        notes: suggestion.notes
                    )
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            GarageWordmark()
                .frame(maxWidth: .infinity)
            Text("Log results")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
            Text("\(workout.title) · \(dayLabel)")
                .font(.subheadline)
                .foregroundStyle(GarageTheme.secondaryText)
        }
    }

    private var scoreBlock: some View {
        VStack(spacing: 6) {
            TextField("Score", text: $scoreText)
                .keyboardType(.numberPad)
                .font(.system(size: 64, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)

            Text("Session score")
                .font(.subheadline)
                .foregroundStyle(GarageTheme.secondaryText)
        }
        .padding(.vertical, 8)
    }

    private var slotList: some View {
        VStack(spacing: 0) {
            ForEach($slotDrafts) { $draft in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(draft.position). \(draft.movementName)")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                        Spacer()
                        Text(draft.pattern.uppercased())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(GarageTheme.mutedText)
                    }

                    HStack(spacing: 10) {
                        TextField("Load / time", text: $draft.loadText)
                            .textInputAutocapitalization(.never)
                            .padding(10)
                            .background(fieldBackground)

                        TextField("Notes", text: $draft.notes)
                            .padding(10)
                            .background(fieldBackground)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.white)
                }
                .padding(.vertical, 14)

                if draft.id != slotDrafts.last?.id {
                    Divider().overlay(GarageTheme.divider)
                }
            }
        }
    }

    private var fieldBackground: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(GarageTheme.charcoalMid.opacity(0.8))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(GarageTheme.divider, lineWidth: 1)
            )
    }

    private func save(skipDetails: Bool) {
        let score = Int(scoreText.filter(\.isNumber)) ?? (skipDetails ? 0 : 87)

        workout.isCompleted = true
        workout.completedAt = .now

        let activeGymId = (try? GymFactory.activeGym(context: modelContext))?.id
        let result = SessionResult(
            workoutId: workout.id,
            score: skipDetails ? max(score, 0) : score,
            gymId: activeGymId
        )

        if !skipDetails {
            for draft in slotDrafts {
                let slotResult = SlotResult(
                    position: draft.position,
                    movementKey: draft.movementKey,
                    movementName: draft.movementName,
                    pattern: draft.pattern,
                    loadText: draft.loadText.trimmingCharacters(in: .whitespacesAndNewlines),
                    notes: draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
                )
                slotResult.sessionResult = result
                result.slotResults.append(slotResult)
                modelContext.insert(slotResult)
            }
        }

        modelContext.insert(result)
        try? modelContext.save()

        syncToAppleHealthIfNeeded(result: result)
        onFinished?()
        dismiss()
    }

    /// Best-effort HealthKit write — never blocks local logging if denied/unavailable.
    private func syncToAppleHealthIfNeeded(result: SessionResult) {
        let settings = (try? modelContext.fetch(FetchDescriptor<UserSettings>()))?.first
        guard settings?.appleHealthSyncEnabled == true else { return }

        let title = workout.title
        let methodology = workout.methodology
        let minutes = workout.estimatedMinutes
        let completedAt = workout.completedAt ?? .now
        let resultId = result.id
        let existingUUID = result.healthKitWorkoutUUID

        Task { @MainActor in
            let uuid = await HealthKitService.shared.saveCompletedSession(
                workoutTitle: title,
                methodology: methodology,
                estimatedMinutes: minutes,
                completedAt: completedAt,
                sessionResultId: resultId,
                existingHealthKitUUID: existingUUID
            )
            guard let uuid else { return }

            var descriptor = FetchDescriptor<SessionResult>(
                predicate: #Predicate { $0.id == resultId }
            )
            descriptor.fetchLimit = 1
            if let stored = try? modelContext.fetch(descriptor).first {
                stored.healthKitWorkoutUUID = uuid
                try? modelContext.save()
            }
        }
    }

    private func suggestedEntry(for slot: WorkoutSlot) -> (load: String, notes: String) {
        if let gym = try? GymFactory.activeGym(context: modelContext) {
            let profile = gym.inventoryProfile
            let tuned = PrescriptionTuning.apply(
                base: slot.prescription,
                requiredEquipmentKeys: movementEquipmentKeys(for: slot.movementKey),
                profile: profile
            )
            if tuned != slot.prescription {
                return (tuned, "")
            }
            if let summary = attributeHint(for: slot.movementKey, profile: profile) {
                return (summary, "")
            }
        }

        switch slot.movementKey {
        case "back_squat": return ("225 lb", "RPE 8 · clean depth")
        case "romanian_deadlift": return ("185 lb", "solid")
        case "strict_press": return ("115 lb", "last set hard")
        case "row": return ("3:42", "strong pace")
        default:
            return (slot.prescription, "")
        }
    }

    private func movementEquipmentKeys(for movementKey: String) -> [String] {
        switch movementKey {
        case "goblet_squat", "dumbbell_thruster", "dumbbell_press", "dumbbell_row":
            return ["dumbbells"]
        case "kettlebell_swing":
            return ["kettlebells"]
        case "wall_ball":
            return ["wall_ball"]
        case "box_jump", "box_squat":
            return ["box"]
        default:
            return []
        }
    }

    private func attributeHint(for movementKey: String, profile: GymInventoryProfile) -> String? {
        let keys = movementEquipmentKeys(for: movementKey)
        guard let key = keys.first(where: { profile.hasDetailedAttributes(for: $0) }),
              let preferred = profile.preferredValue(for: key) else {
            return nil
        }
        let unit = profile.unit(for: key)
        return "\(EquipmentAttributeDefaults.formatValue(preferred)) \(unit.shortLabel)"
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
