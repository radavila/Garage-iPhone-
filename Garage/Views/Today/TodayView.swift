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
    @State private var guidedWorkout: Workout?
    @State private var guidedResult: SessionResult?
    @State private var adaptedSlots: [AdaptedSlot] = []
    @State private var warmUpLog: WarmUpLog?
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

    private var currentPreset: ScalingPreset {
        ScalingPresetMemory.preset(for: activeGym?.id, in: settings.first?.scalingPresetByGym ?? "")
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
        todayObservers
    }

    private var todayScroll: some View {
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
    }

    private var todayObservers: some View {
        todayScroll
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
        .onChange(of: settings.first?.limitationFlagKeys) { _, _ in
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
        .onChange(of: todayWorkout?.unavailableEquipmentKeys) { _, _ in
            refreshAdaptation()
        }
        .onChange(of: settings.first?.scalingPresetByGym) { _, _ in
            refreshAdaptation()
        }
        .onAppear {
            refreshAdaptation()
            openScreenshotTimerIfNeeded()
            openScreenshotFormCheckIfNeeded()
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
            case .equipmentTaken(let workout, let gym, let slot):
                TakenEquipmentSheet(mode: .slot(slot), workout: workout, gym: gym) {
                    refreshAdaptation()
                }
            case .busyGym(let workout, let gym):
                TakenEquipmentSheet(mode: .busyGym, workout: workout, gym: gym) {
                    refreshAdaptation()
                }
            case .formCheck:
                FormCheckSheet(
                    initialMovementKey: formCheckInitialKey,
                    sessionMovementKeys: formCheckSessionKeys
                )
            }
        }
        .fullScreenCover(item: $guidedWorkout, onDismiss: finishGuidedSession) { workout in
            GuidedSessionView(workout: workout) { result in
                guidedResult = result
                guidedWorkout = nil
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
            .font(GarageTheme.body(14, weight: .semibold))
            .foregroundStyle(GarageTheme.primaryText)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .stroke(GarageTheme.controlBorder, lineWidth: 1)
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
            Text(workout.title.uppercased())
                .font(GarageTheme.display(30, weight: .heavy))
                .foregroundStyle(GarageTheme.primaryText)
                .tracking(0.4)
                .fixedSize(horizontal: false, vertical: true)
                .minimumScaleFactor(0.85)

            let slotCount = adaptedSlots.isEmpty ? workout.orderedSlots.count : adaptedSlots.count
            Text("\(slotCount) slots · ~\(workout.estimatedMinutes) min")
                .font(.subheadline)
                .foregroundStyle(GarageTheme.secondaryText)

            if LimitationAccess.isEnabled {
                LimitationFlagChips(flags: settings.first?.limitationFlags ?? [])
            }
        }

        if !workout.isRestDay, !workout.isCompleted, let warmUpLog {
            if warmUpLog.isOpen {
                WarmUpCard(
                    log: warmUpLog,
                    onToggle: { itemId in
                        WarmUpStore.toggle(workout: workout, itemId: itemId, context: modelContext)
                        refreshWarmUp(workout)
                    },
                    onSkip: {
                        WarmUpStore.skip(workout: workout, context: modelContext)
                        refreshWarmUp(workout)
                    }
                )
            } else {
                WarmUpSummaryRow(log: warmUpLog)
            }
        } else if workout.isCompleted, let result = todayResult, let line = ProgressSession(
            id: result.id,
            workoutId: result.workoutId,
            title: workout.title,
            loggedAt: result.loggedAt,
            gymId: result.gymId,
            warmUpStatus: result.warmUpStatus,
            warmUpJSON: result.warmUpJSON
        ).warmUpLine {
            Text(line)
                .font(.caption)
                .foregroundStyle(GarageTheme.secondaryText)
        }

        if !workout.isRestDay, !workout.isCompleted {
            ScalingPresetRow(selection: currentPreset) { preset in
                applyPreset(preset)
            }
            sessionControls(workout)
        }

        if workout.isRestDay {
            GarageEmptyState(
                title: "Rest day",
                message: "No slots planned. Recover and check the Week tab for what’s next.",
                systemImage: "moon.zzz"
            )
            formCheckButton
        } else {
            let swapGym = BusyGymService.canEdit(workout) ? activeGym : nil
            if let swapGym {
                BusyGymButton(
                    takenCount: workout.unavailableEquipmentKeys.count,
                    swappedCount: adaptedSlots.filter { $0.reason == .takenThisSession }.count
                ) {
                    presentedSheet = .busyGym(workout, swapGym)
                }
            }

            VStack(spacing: 0) {
                let rows = adaptedSlots.isEmpty
                    ? workout.orderedSlots.map { passthroughSlot($0) }
                    : adaptedSlots
                let guideContext = MovementGuideContext(movements: movements, gym: activeGym)

                ForEach(Array(rows.enumerated()), id: \.element.id) { index, slot in
                    TodaySlotRow(
                        slot: slot,
                        guideContext: guideContext,
                        adaptationNote: AdaptationExplanation.note(
                            for: slot,
                            movements: movements,
                            substitutions: substitutions,
                            inventory: guideContext.inventory
                        ),
                        onEquipmentTaken: swapGym.map { gym in
                            { presentedSheet = .equipmentTaken(workout, gym, slot) }
                        }
                    )
                    if index < rows.count - 1 {
                        Divider().overlay(GarageTheme.divider)
                    }
                }
            }

            if workout.isCompleted {
                completedBanner(workout)
            } else {
                VStack(spacing: 6) {
                    GaragePrimaryButton(title: hasGuidedProgress(workout) ? "Resume session" : "Start session") {
                        SessionCompletionService.markStarted(workout: workout, context: modelContext)
                        guidedWorkout = workout
                    }
                    .accessibilityHint("Opens the guided session with a set checklist, rest timer, and plate math.")

                    GarageGhostButton(title: "Log without guide") {
                        SessionCompletionService.markStarted(workout: workout, context: modelContext)
                        presentedSheet = .log(workout)
                    }
                    .accessibilityHint("Opens Log results directly.")
                }
            }

            formCheckButton
        }
    }

    private var formCheckSessionKeys: [String] {
        let rows = adaptedSlots.isEmpty
            ? (todayWorkout?.orderedSlots.map { passthroughSlot($0) } ?? [])
            : adaptedSlots
        return rows.map(\.renderedMovementKey)
    }

    private var formCheckInitialKey: String? {
        ScreenshotLaunch.formCheckMovementKey.flatMap { $0.isEmpty ? formCheckSessionKeys.first : $0 }
            ?? formCheckSessionKeys.first
    }

    private var formCheckButton: some View {
        GarageGhostButton(title: "Form check") {
            presentedSheet = .formCheck
        }
        .accessibilityIdentifier("today-form-check")
        .accessibilityHint("Opens one coaching cue for a movement, checked against the active gym.")
    }

    private func openScreenshotFormCheckIfNeeded() {
        #if DEBUG
        guard ScreenshotLaunch.formCheckMovementKey != nil else { return }
        presentedSheet = .formCheck
        #endif
    }

    private func openScreenshotTimerIfNeeded() {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-GarageConditioningTimer")
                || ProcessInfo.processInfo.arguments.contains("-GarageTimerCountdown")
                || ProcessInfo.processInfo.arguments.contains("-GarageStationRotation"),
              let workout = todayWorkout,
              !workout.isCompleted,
              guidedWorkout == nil else { return }
        SessionCompletionService.markStarted(workout: workout, context: modelContext)
        guidedWorkout = workout
        #endif
    }

    private func completedBanner(_ workout: Workout) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(GarageTheme.success)
            VStack(alignment: .leading, spacing: 2) {
                if let result = todayResult {
                    Text(result.score > 0 ? "Logged · \(result.score)" : "Logged")
                        .font(.headline)
                        .foregroundStyle(GarageTheme.primaryText)
                    if let gymId = result.gymId,
                       let gymName = gyms.first(where: { $0.id == gymId })?.name {
                        Text(gymName)
                            .font(.caption)
                            .foregroundStyle(GarageTheme.secondaryText)
                    }
                } else {
                    Text("Completed")
                        .font(.headline)
                        .foregroundStyle(GarageTheme.primaryText)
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
                .foregroundStyle(GarageTheme.primaryText)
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
                    .foregroundStyle(GarageTheme.primaryText)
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
                .foregroundStyle(GarageTheme.primaryText)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(GarageTheme.mutedText)
            HStack(spacing: 8) {
                ForEach(options, id: \.0) { option in
                    Button {
                        onSelect(option.0)
                    } label: {
                        Text(option.1)
                            .font(GarageTheme.body(13, weight: .heavy))
                            .foregroundStyle(selection == option.0 ? Color.white : GarageTheme.primaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: GarageTheme.segmentRadius, style: .continuous)
                                    .fill(selection == option.0 ? GarageTheme.accent : Color.clear)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: GarageTheme.segmentRadius, style: .continuous)
                                            .stroke(selection == option.0 ? Color.clear : GarageTheme.controlBorder, lineWidth: 1)
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(title) \(option.1)")
                    .accessibilityAddTraits(selection == option.0 ? .isSelected : [])
                }
            }
        }
    }

    private func applyPreset(_ preset: ScalingPreset) {
        guard let gym = activeGym, let workout = todayWorkout else { return }
        try? ScalingPresetStore.remember(preset, gymId: gym.id, context: modelContext)
        LogDraftBuilder.reconcileSavedDraft(workout: workout, context: modelContext)
        refreshAdaptation()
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

    private func hasGuidedProgress(_ workout: Workout) -> Bool {
        LogDraft.decode(workout.logDraftJSON)?.guided != nil
    }

    /// Runs after the guided cover is gone, so the celebration is not presented under it.
    private func finishGuidedSession() {
        refreshAdaptation()
        guard let result = guidedResult, let workout = todayWorkout else { return }
        guidedResult = nil
        PhoneWatchBridge.shared.publishTodayIfPossible()
        SessionFinishCoordinator.shared.presentAfterPhoneSave(workout: workout, result: result, context: modelContext)
    }

    // MARK: - Adaptation

    private func refreshAdaptation() {
        guard let workout = todayWorkout, !workout.isRestDay else {
            adaptedSlots = []
            warmUpLog = nil
            PhoneWatchBridge.shared.publishTodayIfPossible()
            return
        }
        guard let gym = activeGym else {
            adaptedSlots = workout.orderedSlots.map(passthroughSlot)
            refreshWarmUp(workout)
            PhoneWatchBridge.shared.publishTodayIfPossible()
            return
        }
        adaptedSlots = WorkoutAdaptation.render(
            workout: workout,
            gym: gym,
            movements: Array(movements),
            substitutions: Array(substitutions),
            limitations: WorkoutAdaptation.appliedLimitations(context: modelContext),
            preset: ScalingPresetStore.preset(for: gym.id, context: modelContext)
        )
        refreshWarmUp(workout)
        PhoneWatchBridge.shared.publishTodayIfPossible()
    }

    private func refreshWarmUp(_ workout: Workout) {
        warmUpLog = WarmUpStore.ensure(
            workout: workout,
            adapted: adaptedSlots,
            gym: activeGym,
            context: modelContext
        )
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
    case equipmentTaken(Workout, Gym, AdaptedSlot)
    case busyGym(Workout, Gym)
    case formCheck

    var id: String {
        switch self {
        case .log(let workout):
            return "log-\(workout.id)"
        case .gymSwitcher:
            return "gym-switcher"
        case .equipmentTaken(let workout, _, let slot):
            return "equipment-taken-\(workout.id)-\(slot.position)"
        case .busyGym(let workout, _):
            return "busy-gym-\(workout.id)"
        case .formCheck:
            return "form-check"
        }
    }
}

#Preview {
    TodayView()
        .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
