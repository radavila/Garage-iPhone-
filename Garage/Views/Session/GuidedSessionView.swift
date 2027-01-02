import AudioToolbox
import SwiftData
import SwiftUI
import UIKit

/// Full-screen guided session: one slot at a time with its set checklist, an automatic rest timer, plate math
/// from this gym's bar and plates, and Equipment taken. Progress lives in the Log draft, so Finish opens Log
/// with the same sets.
struct GuidedSessionView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Query private var settingsRows: [UserSettings]
    @Query private var movements: [Movement]
    @Query private var substitutions: [MovementSubstitution]

    let workout: Workout
    var onFinished: (SessionResult) -> Void

    @State private var draft = LogDraft(slots: [])
    @State private var hints: [Int: LastTimeHint] = [:]
    @State private var plateProfiles: [String: GymInventoryProfile] = [:]
    @State private var adapted: [AdaptedSlot] = []
    @State private var activeGym: Gym?
    @State private var didLoad = false
    @State private var now = Date()
    @State private var sheet: GuidedSheet?
    @State private var pendingSwap: AdaptedSlot?
    @State private var savedResult: SessionResult?
    @State private var warmUpLog: WarmUpLog?
    @State private var lastCueSecond = -1
    @ObservedObject private var entitlements = EntitlementManager.shared

    private let ticker = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    private var methodology: TrainingMethodology { workout.methodology }

    private var effortScale: EffortScale {
        settingsRows.first?.effortScale ?? .default
    }

    private var progress: GuidedProgress { GuidedSessionState.progress(draft) }

    private var slotIndex: Int? { GuidedSessionState.currentSlotIndex(draft) }

    private var isFinished: Bool { !draft.slots.isEmpty && GuidedSessionState.isFinished(draft) }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let warmUpLog {
                        if warmUpLog.isOpen {
                            WarmUpCard(
                                log: warmUpLog,
                                onToggle: { itemId in
                                    WarmUpStore.toggle(workout: workout, itemId: itemId, context: modelContext)
                                    reloadWarmUp()
                                },
                                onSkip: {
                                    WarmUpStore.skip(workout: workout, context: modelContext)
                                    reloadWarmUp()
                                }
                            )
                        } else {
                            WarmUpSummaryRow(log: warmUpLog)
                        }
                    }
                    progressStrip
                    ConditioningTimerPanel(
                        run: draft.conditioning ?? ConditioningRun(),
                        now: now,
                        onChangeSetup: { next in
                            var copy = next
                            copy.phase = .idle
                            draft.conditioning = copy
                        },
                        onStart: { startConditioning() },
                        onSkipCountdown: { skipConditioningCountdown() },
                        onRoundDone: { roundDoneConditioning() },
                        onFinish: { finishConditioning() },
                        onPartialReps: { reps in savePartialReps(reps) },
                        onStop: { stopConditioning() },
                        onUnlock: { _ = entitlements.request(.conditioningTimers) }
                    )
                    if let index = slotIndex {
                        slotHeader(draft.slots[index])
                        GuidedTimerPanel(
                            progress: progress,
                            now: now,
                            slotRestSeconds: GuidedSessionState.restSeconds(
                                for: draft.slots[index],
                                methodology: methodology,
                                progress: progress
                            ),
                            isFinished: isFinished,
                            onAdjust: { delta in
                                draft = GuidedSessionState.adjustRest(draft, by: delta, methodology: methodology, now: .now)
                            },
                            onSkipRest: { draft = GuidedSessionState.skipRest(draft) },
                            onStopWork: {
                                draft = GuidedSessionState.stopWork(draft)
                                TimerCuePlayer.shared.stop(.timedSet)
                            },
                            onSkipCountdown: { skipTimedCountdown() }
                        )
                        SlotLogCard(
                            slot: $draft.slots[index],
                            hint: nil,
                            effortScale: effortScale,
                            plateProfile: plateProfiles[draft.slots[index].movementKey],
                            onToggleDone: { setId in
                                let completingCurrent = GuidedSessionState.currentSlot(draft)?.sets.first(where: { $0.id == setId })?.isCompleted == false
                                if completingCurrent, progress.workEndsAt != nil || progress.workCountdownEndsAt != nil {
                                    TimerCuePlayer.shared.stop(.timedSet)
                                }
                                draft = GuidedSessionState.toggleSet(
                                    draft,
                                    slotId: draft.slots[index].id,
                                    setId: setId,
                                    methodology: methodology,
                                    now: .now
                                )
                            },
                            showsHeader: false,
                            currentSetId: GuidedSessionState.currentSetIndex(draft).map { draft.slots[index].sets[$0].id }
                        )
                        if let next = GuidedSessionState.nextSlot(draft) {
                            upNext(next)
                        }
                    } else if didLoad {
                        GarageEmptyState(
                            title: "No slots",
                            message: "This session has nothing to guide.",
                            systemImage: "figure.strengthtraining.traditional"
                        )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            bottomBar
        }
        .garageScreen()
        .onAppear {
            loadIfNeeded()
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            TimerCuePlayer.shared.stop()
        }
        .onReceive(ticker) { date in
            now = date
            guard didLoad else { return }
            tickGuided(now: date)
            tickConditioning(now: date)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                now = .now
                tickConditioning(now: now)
            }
        }
        .onChange(of: draft) { _, newValue in
            guard didLoad else { return }
            LogDraftBuilder.autosave(newValue, workout: workout, context: modelContext)
        }
        .onChange(of: GuidedActivityContent.state(for: draft)) { _, _ in
            guard didLoad, !workout.isCompleted else { return }
            GuidedSessionCenter.shared.didChange(workout: workout, draft: draft)
        }
        .onChange(of: draft.conditioning) { _, _ in
            guard didLoad, !workout.isCompleted else { return }
            GuidedSessionCenter.shared.didChange(workout: workout, draft: draft)
        }
        .onReceive(GuidedSessionCenter.shared.$externalRevision.dropFirst()) { _ in
            guard didLoad, !workout.isCompleted else { return }
            draft = GuidedSessionState.start(LogDraftBuilder.load(workout: workout, context: modelContext))
        }
        .confirmationDialog(
            "Clear logged sets?",
            isPresented: Binding(get: { pendingSwap != nil }, set: { if !$0 { pendingSwap = nil } }),
            titleVisibility: .visible,
            presenting: pendingSwap
        ) { slot in
            Button("Continue") {
                openEquipmentTaken(slot)
            }
            Button("Cancel", role: .cancel) {}
        } message: { slot in
            Text("If \(slot.renderedMovementName) swaps, the sets logged for it are cleared. Sets never move to a different movement.")
        }
        .sheet(item: $sheet, onDismiss: finishIfSaved) { sheet in
            switch sheet {
            case .log:
                LogResultsView(workout: workout) { result in
                    savedResult = result
                }
            case .guide(let slot):
                MovementGuideSheet(
                    movementKey: slot.renderedMovementKey,
                    context: MovementGuideContext(movements: movements, gym: activeGym),
                    adaptationNote: AdaptationExplanation.note(
                        for: slot,
                        movements: movements,
                        substitutions: substitutions,
                        inventory: activeGym?.inventoryProfile.enabledKeys ?? []
                    )
                )
            case .equipmentTaken(let slot, let gym):
                TakenEquipmentSheet(mode: .slot(slot), workout: workout, gym: gym) {
                    reload()
                }
            case .formCheck(let key):
                FormCheckSheet(
                    initialMovementKey: key,
                    sessionMovementKeys: adapted.map(\.renderedMovementKey)
                )
            }
        }
    }

    // MARK: - Sections

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .foregroundStyle(GarageTheme.steelBright)
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel("Close guided session")
            .accessibilityHint("Your sets stay saved. Start session resumes here.")

            Spacer()
            VStack(spacing: 2) {
                Text(workout.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(GarageTheme.primaryText)
                    .lineLimit(1)
                if let index = slotIndex {
                    Text("Slot \(index + 1) of \(draft.slots.count)")
                        .font(.caption)
                        .foregroundStyle(GarageTheme.secondaryText)
                }
            }
            Spacer()

            Button("Finish") { openLog() }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GarageTheme.steelBright)
                .frame(minWidth: 52)
                .disabled(draft.slots.isEmpty)
                .accessibilityHint("Opens Log to review and save.")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var progressStrip: some View {
        HStack(spacing: 4) {
            ForEach(Array(draft.slots.enumerated()), id: \.element.id) { index, slot in
                Button {
                    TimerCuePlayer.shared.stop(.timedSet)
                    draft = GuidedSessionState.goTo(draft, slotIndex: index)
                } label: {
                    Capsule()
                        .fill(stripColor(slot: slot, index: index))
                        .frame(height: 6)
                        .overlay(
                            Capsule().stroke(index == slotIndex ? GarageTheme.steelBright : .clear, lineWidth: 1)
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Slot \(slot.position), \(slot.movementName)\(GuidedSessionState.isSlotDone(slot) ? ", done" : "")")
            }
        }
    }

    private func stripColor(slot: SlotLogDraft, index: Int) -> Color {
        if GuidedSessionState.isSlotDone(slot) { return GarageTheme.steelAccent }
        if index == slotIndex { return GarageTheme.steelBright.opacity(0.55) }
        return GarageTheme.charcoalMid
    }

    private func slotHeader(_ slot: SlotLogDraft) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(slot.position). \(slot.movementName)".uppercased())
                    .font(GarageTheme.display(28, weight: .heavy))
                    .foregroundStyle(GarageTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(slot.pattern.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(GarageTheme.mutedText)
            }
            HStack(spacing: 8) {
                Text(slot.plannedPrescription)
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(GarageTheme.secondaryText)
                if let label = slot.adaptedLabel {
                    Text(label)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GarageTheme.steelBright)
                }
            }
            if let hint = hints[slot.position] {
                Text(hint.line())
                    .font(.caption)
                    .foregroundStyle(GarageTheme.secondaryText)
            }
            VStack(alignment: .leading, spacing: 8) {
                if let render = renderedSlot(for: slot) {
                    HStack(spacing: 10) {
                        pillButton("Guide", systemImage: "book") {
                            sheet = .guide(render)
                        }
                        pillButton("Form check", systemImage: "checkmark.seal") {
                            sheet = .formCheck(render.renderedMovementKey)
                        }
                    }
                    if BusyGymService.canEdit(workout), activeGym != nil {
                        pillButton("Equipment taken", systemImage: "hand.raised") {
                            requestEquipmentTaken(render, slot: slot)
                        }
                    }
                }
            }
            .padding(.top, 2)
        }
    }

    private func upNext(_ slot: SlotLogDraft) -> some View {
        HStack(spacing: 10) {
            Text("UP NEXT")
                .font(.caption2.weight(.bold))
                .tracking(1.2)
                .foregroundStyle(GarageTheme.mutedText)
            Text("\(slot.position). \(slot.movementName)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GarageTheme.primaryText)
            Spacer()
            Text(slot.plannedPrescription)
                .font(.caption.monospacedDigit())
                .foregroundStyle(GarageTheme.secondaryText)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(GarageTheme.divider, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            GaragePrimaryButton(title: primaryTitle) { primaryAction() }
                .accessibilityLabel(primaryTitle)
            HStack {
                Button {
                    if let index = slotIndex {
                        TimerCuePlayer.shared.stop(.timedSet)
                        draft = GuidedSessionState.goTo(draft, slotIndex: index - 1)
                    }
                } label: {
                    Label("Previous", systemImage: "chevron.left")
                }
                .disabled((slotIndex ?? 0) == 0)
                Spacer()
                Button {
                    if let index = slotIndex {
                        TimerCuePlayer.shared.stop(.timedSet)
                        draft = GuidedSessionState.goTo(draft, slotIndex: index + 1)
                    }
                } label: {
                    Label("Next slot", systemImage: "chevron.right")
                        .labelStyle(TrailingIconLabelStyle())
                }
                .disabled((slotIndex ?? 0) >= draft.slots.count - 1)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(GarageTheme.steelBright)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(GarageTheme.charcoal.opacity(0.96))
    }

    private var currentSet: SetEntry? {
        guard let index = slotIndex, let setIndex = GuidedSessionState.currentSetIndex(draft) else { return nil }
        return draft.slots[index].sets[setIndex]
    }

    private var primaryTitle: String {
        if isFinished { return "Finish" }
        guard let index = slotIndex, let setIndex = GuidedSessionState.currentSetIndex(draft) else { return "Next slot" }
        let set = draft.slots[index].sets[setIndex]
        let count = draft.slots[index].sets.count
        if progress.workEndsAt != nil || progress.workCountdownEndsAt != nil {
            return "Done · set \(setIndex + 1) of \(count)"
        }
        if set.kind == .time, let seconds = set.durationSeconds, seconds > 0 {
            return "Start \(SetNumberFormat.clock(seconds)) · set \(setIndex + 1) of \(count)"
        }
        return "Set done · \(setIndex + 1) of \(count)"
    }

    private func primaryAction() {
        if isFinished {
            openLog()
            return
        }
        if let set = currentSet, set.kind == .time, (set.durationSeconds ?? 0) > 0,
           progress.workEndsAt == nil, progress.workCountdownEndsAt == nil {
            let cues = timerCues
            draft = GuidedSessionState.startWork(draft, now: .now, countdownSeconds: cues.resolvedCountdownSeconds)
            startTimedCues(workSeconds: set.durationSeconds ?? 0, settings: cues)
            return
        }
        if progress.workEndsAt != nil || progress.workCountdownEndsAt != nil {
            TimerCuePlayer.shared.stop(.timedSet)
        }
        draft = GuidedSessionState.completeSet(draft, methodology: methodology, now: .now)
    }

    private func pillButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(GarageTheme.steelBright)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().stroke(GarageTheme.controlBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    private func renderedSlot(for slot: SlotLogDraft) -> AdaptedSlot? {
        adapted.first { $0.position == slot.position && $0.renderedMovementKey == slot.movementKey }
            ?? adapted.first { $0.position == slot.position }
    }

    private func requestEquipmentTaken(_ render: AdaptedSlot, slot: SlotLogDraft) {
        if slot.sets.contains(where: { $0.isCompleted && $0.hasValue }) {
            pendingSwap = render
        } else {
            openEquipmentTaken(render)
        }
    }

    private func openEquipmentTaken(_ slot: AdaptedSlot) {
        guard let gym = activeGym else { return }
        LogDraftBuilder.autosave(draft, workout: workout, context: modelContext)
        sheet = .equipmentTaken(slot, gym)
    }

    private func openLog() {
        LogDraftBuilder.autosave(draft, workout: workout, context: modelContext)
        sheet = .log
    }

    private func finishIfSaved() {
        guard let result = savedResult else {
            // Log may have edited the draft; pick its sets back up.
            if !workout.isCompleted { reload() }
            return
        }
        savedResult = nil
        onFinished(result)
    }

    private func alert() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        AudioServicesPlaySystemSound(SystemSoundID(1005))
    }

    private func loadIfNeeded() {
        guard !didLoad else { return }
        reload()
        didLoad = true
    }

    private func reload() {
        activeGym = try? GymFactory.activeGym(context: modelContext)
        adapted = (try? WorkoutAdaptation.renderForActiveGym(workout: workout, context: modelContext)) ?? []
        draft = GuidedSessionState.start(LogDraftBuilder.load(workout: workout, context: modelContext))
        hints = LastTimeService.hints(
            for: draft.slots.map { (position: $0.position, movementKey: $0.movementKey) },
            workoutId: workout.id,
            context: modelContext
        )
        plateProfiles = LogDraftBuilder.plateProfiles(for: draft, workout: workout, context: modelContext)
        LogDraftBuilder.autosave(draft, workout: workout, context: modelContext)
        reloadWarmUp()
        applyScreenshotTimerIfNeeded()
    }

    private func tickGuided(now date: Date) {
        let (next, event) = GuidedSessionState.tick(draft, methodology: methodology, now: date)
        guard event != .none else { return }
        draft = next
        if event == .countdownEnded {
            UIAccessibility.post(notification: .announcement, argument: "Go")
        } else {
            alert()
        }
    }

    private func tickConditioning(now date: Date) {
        guard var run = draft.conditioning, run.isActive else { return }
        let (next, event) = ConditioningTimer.tick(run, now: date)
        guard event != .none else { return }
        run = next
        draft.conditioning = run
        switch event {
        case .cue(let second):
            if second != lastCueSecond {
                lastCueSecond = second
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        case .phaseChanged, .scoring, .finished:
            lastCueSecond = -1
            alert()
        case .none:
            break
        }
    }

    private func startConditioning() {
        guard entitlements.canUse(.conditioningTimers) else {
            _ = entitlements.request(.conditioningTimers)
            return
        }
        var run = draft.conditioning ?? ConditioningRun()
        if run.mode == .stationRotation {
            run.stationNames = draft.slots.map(\.movementName)
            run.workSeconds = ConditioningTimer.stationWorkSeconds
            run.restSeconds = ConditioningTimer.stationRestSeconds
        }
        let cues = timerCues
        draft.conditioning = ConditioningTimer.begin(run, now: .now, countdownSeconds: cues.resolvedCountdownSeconds)
        lastCueSecond = -1
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if let started = draft.conditioning {
            TimerCuePlayer.shared.start(
                schedule: TimerCueScheduler.conditioningSchedule(
                    run: started,
                    settings: cues,
                    countdownSeconds: cues.resolvedCountdownSeconds
                ),
                settings: cues,
                lane: .conditioning
            )
        }
    }

    private func skipConditioningCountdown() {
        guard let run = draft.conditioning, run.phase == .countdown else { return }
        draft.conditioning = ConditioningTimer.skipCountdown(run, now: .now)
        let cues = timerCues
        if let started = draft.conditioning {
            TimerCuePlayer.shared.start(
                schedule: TimerCueScheduler.conditioningSchedule(run: started, settings: cues, countdownSeconds: 0),
                settings: cues,
                lane: .conditioning
            )
        }
    }

    private func skipTimedCountdown() {
        draft = GuidedSessionState.skipWorkCountdown(draft, now: .now)
        if let seconds = currentSet?.durationSeconds {
            startTimedCues(workSeconds: seconds, settings: timerCues, countdownSeconds: 0)
        }
    }

    private var timerCues: TimerCueSettings {
        settingsRows.first?.timerCueSettings ?? .default
    }

    private func startTimedCues(workSeconds: Int, settings: TimerCueSettings, countdownSeconds: Int? = nil) {
        TimerCuePlayer.shared.start(
            schedule: TimerCueScheduler.timedSetSchedule(
                workSeconds: workSeconds,
                settings: settings,
                countdownSeconds: countdownSeconds ?? settings.resolvedCountdownSeconds
            ),
            settings: settings,
            lane: .timedSet
        )
    }

    private func roundDoneConditioning() {
        guard var run = draft.conditioning else { return }
        let expected = run.completedRounds
        let (next, applied) = ConditioningTimer.roundDone(run, expectedRound: expected, now: .now)
        guard applied else { return }
        run = next
        draft.conditioning = run
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func finishConditioning() {
        guard let run = draft.conditioning else { return }
        draft.conditioning = ConditioningTimer.finishForTime(run, now: .now)
        TimerCuePlayer.shared.stop(.conditioning)
        alert()
    }

    private func savePartialReps(_ reps: Int) {
        guard let run = draft.conditioning else { return }
        draft.conditioning = ConditioningTimer.savePartialReps(run, reps: reps, now: .now)
        alert()
    }

    private func stopConditioning() {
        guard let run = draft.conditioning else { return }
        draft.conditioning = ConditioningTimer.stop(run, now: .now)
        TimerCuePlayer.shared.stop(.conditioning)
    }

    private func applyScreenshotTimerIfNeeded() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-GarageTimerCountdown") {
            if draft.conditioning?.phase != .countdown {
                draft.conditioning = ConditioningTimer.begin(
                    ConditioningRun(mode: .intervals, workSeconds: 40, restSeconds: 20, rounds: 8),
                    now: .now,
                    countdownSeconds: 10
                )
            }
            return
        }
        if ProcessInfo.processInfo.arguments.contains("-GarageStationRotation") {
            if draft.conditioning?.isActive != true {
                var run = ConditioningRun(mode: .stationRotation, rounds: 3)
                run.stationNames = draft.slots.map(\.movementName)
                draft.conditioning = ConditioningTimer.start(run, now: .now)
            }
            return
        }
        guard ProcessInfo.processInfo.arguments.contains("-GarageConditioningTimer") else { return }
        if draft.conditioning?.isActive != true {
            draft.conditioning = ConditioningTimer.start(
                ConditioningRun(mode: .intervals, workSeconds: 40, restSeconds: 20, rounds: 8),
                now: .now
            )
        }
        #endif
    }

    private func reloadWarmUp() {
        warmUpLog = WarmUpStore.ensure(
            workout: workout,
            adapted: adapted,
            gym: activeGym,
            context: modelContext
        )
    }
}

private enum GuidedSheet: Identifiable {
    case log
    case guide(AdaptedSlot)
    case equipmentTaken(AdaptedSlot, Gym)
    case formCheck(String)

    var id: String {
        switch self {
        case .log: return "log"
        case .guide(let slot): return "guide-\(slot.id)"
        case .equipmentTaken(let slot, _): return "equipment-taken-\(slot.id)"
        case .formCheck(let key): return "form-check-\(key)"
        }
    }
}

private struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.title
            configuration.icon
        }
    }
}
