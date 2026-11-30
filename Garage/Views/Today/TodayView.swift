import SwiftUI
import SwiftData

struct TodayView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var settings: [UserSettings]
    @Query(sort: \Workout.scheduledDate, order: .reverse) private var workouts: [Workout]
    @Query private var results: [SessionResult]

    @State private var showLogSheet = false
    @State private var loggingWorkout: Workout?

    private var methodology: TrainingMethodology {
        settings.first?.methodology ?? .default
    }

    private var todayWorkout: Workout? {
        let start = Calendar.current.startOfDay(for: .now)
        return workouts.first { Calendar.current.isDate($0.scheduledDate, inSameDayAs: start) }
    }

    private var todayResult: SessionResult? {
        guard let workout = todayWorkout else { return nil }
        return results.first { $0.workoutId == workout.id }
    }

    private var dateLabel: String {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.setLocalizedDateFormatFromTemplate("EEE·MMM d")
        return formatter.string(from: .now)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header

                if let workout = todayWorkout {
                    sessionContent(workout)
                } else {
                    GarageEmptyState(
                        title: "No session yet",
                        message: "Seeding today’s workout… Active methodology: \(methodology.label).",
                        systemImage: "figure.strengthtraining.traditional"
                    )
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 40)
        }
        .garageScreen()
        .task {
            try? WeekPlanSeeder.ensureCurrentWeek(context: modelContext)
        }
        .onChange(of: settings.first?.methodologyKey) { _, _ in
            try? WeekPlanSeeder.ensureCurrentWeek(context: modelContext)
        }
        .sheet(isPresented: $showLogSheet) {
            if let loggingWorkout {
                LogResultsView(workout: loggingWorkout)
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            GarageWordmark()
                .frame(maxWidth: .infinity)

            HStack {
                Text(dateLabel)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(GarageTheme.secondaryText)
                Spacer()
                gymSwitcher
            }
        }
    }

    /// Phase 4 will wire this; placement matches the mockup.
    private var gymSwitcher: some View {
        HStack(spacing: 6) {
            Text("Home Gym")
            Image(systemName: "chevron.down")
                .font(.caption.weight(.semibold))
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(GarageTheme.steelBright)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(GarageTheme.divider, lineWidth: 1)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(GarageTheme.charcoalMid.opacity(0.7))
                )
        )
        .accessibilityLabel("Active gym")
        .accessibilityHint("Gym switching arrives in a later phase")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Session

    @ViewBuilder
    private func sessionContent(_ workout: Workout) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(workout.title)
                .font(.system(size: 36, weight: .bold, design: .default))
                .foregroundStyle(.white)
                .tracking(-0.5)

            Text(workout.summaryLine)
                .font(.subheadline)
                .foregroundStyle(GarageTheme.secondaryText)
        }

        if workout.isRestDay {
            GarageEmptyState(
                title: "Rest day",
                message: "No slots planned. Recover and check the Week tab for what’s next.",
                systemImage: "moon.zzz"
            )
        } else {
            VStack(spacing: 0) {
                ForEach(Array(workout.orderedSlots.enumerated()), id: \.element.id) { index, slot in
                    slotRow(slot)
                    if index < workout.orderedSlots.count - 1 {
                        Divider().overlay(GarageTheme.divider)
                    }
                }
            }

            if workout.isCompleted {
                completedBanner(workout)
            } else {
                GaragePrimaryButton(title: "Complete") {
                    loggingWorkout = workout
                    showLogSheet = true
                }
                .accessibilityLabel("Complete session")
            }
        }
    }

    private func slotRow(_ slot: WorkoutSlot) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(slot.position).")
                .font(.body.weight(.semibold).monospacedDigit())
                .foregroundStyle(GarageTheme.steel)
                .frame(width: 28, alignment: .leading)

            VStack(alignment: .leading, spacing: 3) {
                Text(slot.movementName)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                Text(slot.pattern)
                    .font(.caption)
                    .foregroundStyle(GarageTheme.mutedText)
            }

            Spacer(minLength: 8)

            Text(slot.prescription)
                .font(.body.weight(.medium).monospacedDigit())
                .foregroundStyle(.white)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(slot.position). \(slot.movementName), \(slot.pattern), \(slot.prescription)")
    }

    private func completedBanner(_ workout: Workout) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(GarageTheme.steelBright)
            VStack(alignment: .leading, spacing: 2) {
                if let result = todayResult {
                    Text("Logged · \(result.score)")
                        .font(.headline)
                        .foregroundStyle(.white)
                } else {
                    Text("Completed")
                        .font(.headline)
                        .foregroundStyle(.white)
                }
                if let completedAt = workout.completedAt {
                    Text(completedAt, style: .time)
                        .font(.caption)
                        .foregroundStyle(GarageTheme.secondaryText)
                }
            }
            Spacer()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(GarageTheme.steelAccent.opacity(0.22))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(GarageTheme.steelAccent.opacity(0.5), lineWidth: 1)
                )
        )
    }
}

#Preview {
    TodayView()
        .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
