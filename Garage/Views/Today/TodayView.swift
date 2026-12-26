import SwiftUI
import SwiftData

struct TodayView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var settings: [UserSettings]
    @Query(sort: \Workout.scheduledDate, order: .reverse) private var workouts: [Workout]
    @Query private var results: [SessionResult]
    @Query private var gyms: [Gym]
    @Query private var movements: [Movement]
    @Query private var substitutions: [MovementSubstitution]

    @State private var presentedSheet: TodayPresentedSheet?
    @State private var adaptedSlots: [AdaptedSlot] = []
    @State private var pendingMethodology: TrainingMethodology?
    @State private var confirmMethodologyChange = false
    @ObservedObject private var watchBridge = PhoneWatchBridge.shared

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

    private var activeGym: Gym? {
        guard let activeId = settings.first?.activeGymId else {
            return gyms.first(where: \.isDefault) ?? gyms.first
        }
        return gyms.first(where: { $0.id == activeId }) ?? gyms.first(where: \.isDefault) ?? gyms.first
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
            .garageScrollContent()
        }
        .scrollDismissesKeyboard(.interactively)
        .garageScreen()
        .task {
            try? WeekPlanSeeder.ensureCurrentWeek(context: modelContext)
            refreshAdaptation()
        }
        .onChange(of: settings.first?.methodologyKey) { _, _ in
            try? WeekPlanSeeder.ensureCurrentWeek(context: modelContext)
            refreshAdaptation()
        }
        .onChange(of: settings.first?.fitnessLevelKey) { _, _ in
            try? WorkoutRebuildService.ensureTodayFitsSettings(context: modelContext)
            refreshAdaptation()
        }
        .onChange(of: todayWorkout?.timeBias) { _, _ in
            refreshAdaptation()
        }
        .onChange(of: todayWorkout?.loadBias) { _, _ in
            refreshAdaptation()
        }
        .onChange(of: todayWorkout?.methodologyKey) { _, _ in
            refreshAdaptation()
        }
        .onChange(of: settings.first?.activeGymId) { _, _ in
            refreshAdaptation()
        }
        .onChange(of: todayWorkout?.id) { _, _ in
            refreshAdaptation()
        }
        .onChange(of: activeGym?.enabledPieceCount) { _, _ in
            refreshAdaptation()
        }
        .onAppear {
            refreshAdaptation()
        }
        .confirmationDialog(
            "Replace today’s slots?",
            isPresented: $confirmMethodologyChange,
            titleVisibility: .visible
        ) {
            Button("Replace today’s session") {
                applyPendingMethodology()
            }
            Button("Cancel", role: .cancel) {
                pendingMethodology = nil
            }
        } message: {
            Text("This rebuilds today’s incomplete session for the chosen methodology, fitness level, and active gym.")
        }
        .sheet(item: $presentedSheet) { sheet in
            switch sheet {
            case .log(let workout):
                LogResultsView(workout: workout) { result in
                    PhoneWatchBridge.shared.publishTodayIfPossible()
                    SessionFinishCoordinator.shared.presentAfterPhoneSave(
                        workout: workout,
                        result: result,
                        context: modelContext
                    )
                }
            case .gymSwitcher:
                ActiveGymSwitcherSheet {
                    refreshAdaptation()
                }
            }
        }
        .onChange(of: watchBridge.pendingOpenLogWorkoutId) { _, workoutId in
            guard let workoutId,
                  let workout = workouts.first(where: { $0.id == workoutId }),
                  !workout.isCompleted else {
                watchBridge.pendingOpenLogWorkoutId = nil
                return
            }
            SessionCompletionService.markStarted(workout: workout, context: modelContext)
            presentedSheet = .log(workout)
            watchBridge.pendingOpenLogWorkoutId = nil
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
                gymSwitcherButton
            }
        }
    }

    private var gymSwitcherButton: some View {
        Button {
            presentedSheet = .gymSwitcher
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.caption.weight(.semibold))
                Text(activeGym?.name ?? "Select gym")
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
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Active gym, \(activeGym?.name ?? "none")")
        .accessibilityHint("Shows gym switcher. Switching re-adapts today’s session.")
    }

    // MARK: - Session

    @ViewBuilder
    private func sessionContent(_ workout: Workout) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(workout.title)
                .font(.system(size: 32, weight: .bold, design: .default))
                .foregroundStyle(.white)
                .tracking(-0.5)
                .fixedSize(horizontal: false, vertical: true)
                .minimumScaleFactor(0.85)

            let slotCount = adaptedSlots.isEmpty ? workout.orderedSlots.count : adaptedSlots.count
            Text("\(slotCount) slots · ~\(workout.estimatedMinutes) min")
                .font(.subheadline)
                .foregroundStyle(GarageTheme.secondaryText)
        }

        if !workout.isRestDay, !workout.isCompleted {
            sessionControls(workout)
        }

        if workout.isRestDay {
            GarageEmptyState(
                title: "Rest day",
                message: "No slots planned. Recover and check the Week tab for what’s next.",
                systemImage: "moon.zzz"
            )
        } else {
            VStack(spacing: 0) {
                let rows = adaptedSlots.isEmpty
                    ? workout.orderedSlots.map { passthroughSlot($0) }
                    : adaptedSlots

                ForEach(Array(rows.enumerated()), id: \.element.id) { index, slot in
                    adaptedSlotRow(slot)
                    if index < rows.count - 1 {
                        Divider().overlay(GarageTheme.divider)
                    }
                }
            }

            if workout.isCompleted {
                completedBanner(workout)
            } else {
                GaragePrimaryButton(title: "Complete") {
                    SessionCompletionService.markStarted(workout: workout, context: modelContext)
                    presentedSheet = .log(workout)
                }
                .accessibilityLabel("Complete session")
            }
        }
    }

    private func adaptedSlotRow(_ slot: AdaptedSlot) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(slot.position).")
                .font(.body.weight(.semibold).monospacedDigit())
                .foregroundStyle(GarageTheme.steel)
                .frame(width: 28, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                Text(slot.renderedMovementName)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)

                if let adaptedLabel = slot.adaptedLabel {
                    Text(adaptedLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GarageTheme.steelBright)
                } else {
                    Text(slot.pattern)
                        .font(.caption)
                        .foregroundStyle(GarageTheme.mutedText)
                }
            }

            Spacer(minLength: 8)

            Text(slot.prescription)
                .font(.body.weight(.medium).monospacedDigit())
                .foregroundStyle(.white)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 160, alignment: .trailing)
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel(for: slot))
    }

    private func accessibilityLabel(for slot: AdaptedSlot) -> String {
        var parts = [
            "\(slot.position). \(slot.renderedMovementName)",
            slot.prescription,
        ]
        if let adaptedLabel = slot.adaptedLabel {
            parts.append(adaptedLabel)
        } else {
            parts.append(slot.pattern)
        }
        return parts.joined(separator: ", ")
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
                    if let gymId = result.gymId,
                       let gymName = gyms.first(where: { $0.id == gymId })?.name {
                        Text(gymName)
                            .font(.caption)
                            .foregroundStyle(GarageTheme.secondaryText)
                    }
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
                if let durationLine = SessionDurationFormat.line(
                    seconds: todayResult?.durationSeconds,
                    timeDomain: todayResult?.timeDomain
                ) {
                    Text(durationLine)
                        .font(.caption)
                        .foregroundStyle(GarageTheme.secondaryText)
                }
                if todayResult?.timeFit != nil {
                    Text(todayResult?.scalingLine ?? "")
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

    @ViewBuilder
    private func sessionControls(_ workout: Workout) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("This workout")
                .font(.headline)
                .foregroundStyle(.white)
            Text(workout.methodologySourceValue == .override
                 ? "Methodology override for this day. Settings stays the default."
                 : "Using Settings default · \(methodology.label).")
                .font(.caption)
                .foregroundStyle(GarageTheme.secondaryText)

            if workout.canEditScale {
                methodologyMenu(workout)
                scalePicker(
                    title: "Time",
                    subtitle: "~\(workout.estimatedMinutes) min planned",
                    options: TimeBias.allCases.map { ($0.rawValue, $0.label) },
                    selection: workout.timeBias
                ) { raw in
                    if let bias = TimeBias(rawValue: raw) {
                        try? WorkoutRebuildService.setTimeBias(workout, bias: bias, context: modelContext)
                        refreshAdaptation()
                    }
                }
                scalePicker(
                    title: "Load",
                    subtitle: "Snaps to this gym’s stored weights and heights",
                    options: LoadBias.allCases.map { ($0.rawValue, $0.label) },
                    selection: workout.loadBias
                ) { raw in
                    if let bias = LoadBias(rawValue: raw) {
                        try? WorkoutRebuildService.setLoadBias(workout, bias: bias, context: modelContext)
                        refreshAdaptation()
                    }
                }
            } else {
                Text("Started sessions keep their plan. Scale and methodology stay put.")
                    .font(.caption)
                    .foregroundStyle(GarageTheme.mutedText)
            }
        }
    }

    private func methodologyMenu(_ workout: Workout) -> some View {
        Menu {
            Button("Use Settings default") {
                pendingMethodology = nil
                confirmMethodologyChange = true
            }
            ForEach(TrainingMethodology.allCases) { option in
                Button(option.label) {
                    pendingMethodology = option
                    confirmMethodologyChange = true
                }
            }
        } label: {
            HStack {
                Text(workout.methodologySourceValue == .override ? workout.methodology.label : "Use Settings default")
                    .foregroundStyle(.white)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GarageTheme.steelBright)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(GarageTheme.divider, lineWidth: 1)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(GarageTheme.charcoalMid.opacity(0.7))
                    )
            )
        }
        .accessibilityLabel("This workout methodology")
    }

    private func scalePicker(
        title: String,
        subtitle: String,
        options: [(String, String)],
        selection: String,
        onSelect: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(GarageTheme.mutedText)
            HStack(spacing: 8) {
                ForEach(options, id: \.0) { option in
                    Button {
                        onSelect(option.0)
                    } label: {
                        Text(option.1)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(selection == option.0 ? .white : GarageTheme.steelBright)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(selection == option.0 ? GarageTheme.steelAccent : GarageTheme.charcoalMid.opacity(0.7))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(title) \(option.1)")
                    .accessibilityAddTraits(selection == option.0 ? .isSelected : [])
                }
            }
        }
    }

    private func applyPendingMethodology() {
        guard let workout = todayWorkout else { return }
        try? WorkoutRebuildService.setMethodologyOverride(
            workout: workout,
            methodology: pendingMethodology,
            context: modelContext
        )
        pendingMethodology = nil
        refreshAdaptation()
    }

    // MARK: - Adaptation

    private func refreshAdaptation() {
        guard let workout = todayWorkout, !workout.isRestDay else {
            adaptedSlots = []
            PhoneWatchBridge.shared.publishTodayIfPossible()
            return
        }
        guard let gym = activeGym else {
            adaptedSlots = workout.orderedSlots.map(passthroughSlot)
            PhoneWatchBridge.shared.publishTodayIfPossible()
            return
        }
        adaptedSlots = WorkoutScaler.applyRenderScale(
            slots: AdaptationEngine.render(
                slots: workout.orderedSlots,
                gym: gym,
                movements: Array(movements),
                substitutions: Array(substitutions)
            ),
            workout: workout,
            profile: gym.inventoryProfile,
            movements: Array(movements)
        )
        PhoneWatchBridge.shared.publishTodayIfPossible()
    }

    private func passthroughSlot(_ slot: WorkoutSlot) -> AdaptedSlot {
        AdaptedSlot(
            position: slot.position,
            prescription: slot.prescription,
            originalMovementKey: slot.movementKey,
            originalMovementName: slot.movementName,
            renderedMovementKey: slot.movementKey,
            renderedMovementName: slot.movementName,
            pattern: slot.pattern
        )
    }
}

/// One sheet identity so Complete always presents Log with the workout attached.
private enum TodayPresentedSheet: Identifiable {
    case log(Workout)
    case gymSwitcher

    var id: String {
        switch self {
        case .log(let workout):
            return "log-\(workout.id)"
        case .gymSwitcher:
            return "gym-switcher"
        }
    }
}

#Preview {
    TodayView()
        .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
