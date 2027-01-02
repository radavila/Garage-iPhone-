import SwiftUI

/// Paid conditioning clock on the guided session: 74 pt numerals, 34 pt round dots, and Round done.
struct ConditioningTimerPanel: View {
    @ObservedObject private var entitlements = EntitlementManager.shared

    var run: ConditioningRun
    var now: Date
    var onChangeSetup: (ConditioningRun) -> Void
    var onStart: () -> Void
    var onSkipCountdown: () -> Void
    var onRoundDone: () -> Void
    var onFinish: () -> Void
    var onPartialReps: (Int) -> Void
    var onStop: () -> Void
    var onUnlock: () -> Void

    @State private var repsText = ""
    @State private var flash = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GarageEyebrow(text: "CONDITIONING TIMER")
            if !entitlements.canUse(.conditioningTimers) {
                LockedFeatureCard(feature: .conditioningTimers, action: onUnlock)
            } else if run.phase == .idle {
                setup
            } else {
                running
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .garageCard()
        .overlay(
            RoundedRectangle(cornerRadius: GarageTheme.cardRadius, style: .continuous)
                .fill(flashFill)
                .opacity(flash ? 0.28 : 0)
                .allowsHitTesting(false)
        )
        .accessibilityIdentifier("conditioning-timer")
        .onChange(of: run.phase) { _, _ in
            flash = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { flash = false }
        }
        .onChange(of: run.stationIndex) { _, _ in
            guard run.mode == .stationRotation, run.phase == .work else { return }
            flash = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { flash = false }
        }
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 12) {
            modeChips
            switch run.mode {
            case .intervals:
                stepper("Work", value: run.workSeconds, suffix: "s") { delta in
                    var next = run
                    next.workSeconds = ConditioningTimer.clampedSeconds(run.workSeconds + delta)
                    onChangeSetup(next)
                }
                stepper("Rest", value: run.restSeconds, suffix: "s") { delta in
                    var next = run
                    next.restSeconds = ConditioningTimer.clampedSeconds(run.restSeconds + delta)
                    onChangeSetup(next)
                }
                stepper("Rounds", value: run.rounds, suffix: "") { delta in
                    var next = run
                    next.rounds = ConditioningTimer.clampedRounds(run.rounds + delta)
                    onChangeSetup(next)
                }
            case .stationRotation:
                Text("One minute per station, then rotate. Rest one minute between rounds. Station names come from this session.")
                    .font(GarageTheme.body(13))
                    .foregroundStyle(GarageTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                stepper("Rounds", value: run.rounds, suffix: "") { delta in
                    var next = run
                    next.mode = .stationRotation
                    next.workSeconds = ConditioningTimer.stationWorkSeconds
                    next.restSeconds = ConditioningTimer.stationRestSeconds
                    next.rounds = ConditioningTimer.clampedRounds(run.rounds + delta)
                    onChangeSetup(next)
                }
            case .asManyRounds:
                stepper("Clock", value: run.capSeconds / 60, suffix: " min") { delta in
                    var next = run
                    next.capSeconds = ConditioningTimer.clampedSeconds((run.capSeconds / 60 + delta) * 60)
                    onChangeSetup(next)
                }
            case .forTime:
                Text("Count-up clock. Tap Round done as you finish each round, then Finish to save the time.")
                    .font(GarageTheme.body(13))
                    .foregroundStyle(GarageTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            GaragePrimaryButton(title: "Start timer") { onStart() }
                .accessibilityIdentifier("conditioning-start")
        }
    }

    private var running: some View {
        VStack(spacing: 14) {
            Text(phaseLabel)
                .font(GarageTheme.eyebrow(12))
                .tracking(1.2)
                .foregroundStyle(phaseColor)
            if run.phase == .countdown {
                Button(action: onSkipCountdown) {
                    Text("\(ConditioningTimer.displaySeconds(run, now: now))")
                        .font(GarageTheme.timer(96))
                        .foregroundStyle(GarageTheme.primaryText)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Start countdown, \(ConditioningTimer.displaySeconds(run, now: now)) seconds. Tap to skip.")
                .accessibilityIdentifier("conditioning-countdown")
                Text("Tap to skip")
                    .font(GarageTheme.body(13))
                    .foregroundStyle(GarageTheme.mutedText)
            } else {
                Text(SetNumberFormat.clock(ConditioningTimer.displaySeconds(run, now: now)))
                    .font(GarageTheme.timer(74))
                    .foregroundStyle(phaseColor)
                    .accessibilityLabel("\(run.mode.label), \(SetNumberFormat.clock(ConditioningTimer.displaySeconds(run, now: now)))")
                    .accessibilityIdentifier("conditioning-clock")
            }
            if run.mode == .stationRotation, run.phase == .work {
                Text(run.currentStationName)
                    .font(GarageTheme.display(22))
                    .foregroundStyle(GarageTheme.accentBright)
                    .accessibilityIdentifier("conditioning-station")
            }
            roundDots
            if run.showsRoundDone {
                Button(action: onRoundDone) {
                    Text("Round done")
                        .font(GarageTheme.body(16, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(
                            RoundedRectangle(cornerRadius: GarageTheme.buttonRadius, style: .continuous)
                                .fill(GarageTheme.accent)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("conditioning-round-done")
            }
            if run.mode == .forTime, run.phase == .running {
                GaragePrimaryButton(title: "Finish") { onFinish() }
                    .accessibilityIdentifier("conditioning-finish")
            }
            if run.phase == .scoring {
                partialReps
            }
            if run.phase == .finished, let line = run.historyLine {
                Text(line)
                    .font(GarageTheme.body(15, weight: .semibold))
                    .foregroundStyle(GarageTheme.primaryText)
                    .accessibilityIdentifier("conditioning-score")
            }
            if run.isActive || run.phase == .scoring {
                Button("Stop timer", action: onStop)
                    .font(GarageTheme.body(14, weight: .semibold))
                    .foregroundStyle(GarageTheme.accentBright)
                    .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var modeChips: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(ConditioningMode.allCases) { mode in
                Button {
                    var next = run
                    next.mode = mode
                    if mode == .stationRotation {
                        next.workSeconds = ConditioningTimer.stationWorkSeconds
                        next.restSeconds = ConditioningTimer.stationRestSeconds
                        next.rounds = ConditioningTimer.stationDefaultRounds
                    }
                    onChangeSetup(next)
                } label: {
                    Text(mode.label)
                        .font(GarageTheme.body(13, weight: .semibold))
                        .foregroundStyle(run.mode == mode ? .white : GarageTheme.primaryText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            Capsule().fill(run.mode == mode ? GarageTheme.accent : Color.clear)
                        )
                        .overlay(Capsule().stroke(run.mode == mode ? GarageTheme.accent : GarageTheme.controlBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(run.mode == mode ? .isSelected : [])
            }
        }
    }

    private var roundDots: some View {
        let total = ConditioningTimer.dotCount(run)
        let done = ConditioningTimer.doneDotCount(run)
        return HStack(spacing: 8) {
            ForEach(0..<total, id: \.self) { index in
                Circle()
                    .fill(index < done ? GarageTheme.accent : Color.clear)
                    .overlay(Circle().stroke(index < done ? GarageTheme.accent : GarageTheme.controlBorder, lineWidth: 2))
                    .frame(width: GarageTheme.roundDotSize, height: GarageTheme.roundDotSize)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(done) of \(total) rounds done")
    }

    private var partialReps: some View {
        VStack(spacing: 10) {
            Text("Partial reps in the unfinished round")
                .font(GarageTheme.body(13))
                .foregroundStyle(GarageTheme.secondaryText)
            TextField("0", text: $repsText)
                .keyboardType(.numberPad)
                .font(GarageTheme.stat(31))
                .multilineTextAlignment(.center)
                .foregroundStyle(GarageTheme.primaryText)
                .onChange(of: repsText) { _, value in
                    let digits = String(value.filter(\.isNumber).prefix(3))
                    if digits != value { repsText = digits }
                }
                .accessibilityIdentifier("conditioning-partial-reps")
            GaragePrimaryButton(title: "Save score") {
                onPartialReps(Int(repsText) ?? 0)
            }
        }
    }

    private var phaseLabel: String {
        switch run.phase {
        case .countdown: return "GET READY"
        case .work:
            if run.mode == .stationRotation {
                return "STATION · ROUND \(run.currentRound)"
            }
            return "WORK · ROUND \(run.currentRound)"
        case .rest: return "REST · ROUND \(run.currentRound)"
        case .running:
            return run.mode == .forTime ? "FOR TIME" : "AS MANY ROUNDS AS POSSIBLE"
        case .scoring: return "CLOCK DONE"
        case .finished: return "SAVED"
        case .idle: return run.mode.label.uppercased()
        }
    }

    private var phaseColor: Color {
        switch run.phase {
        case .work, .running: return GarageTheme.accentBright
        case .rest: return GarageTheme.secondaryText
        default: return GarageTheme.primaryText
        }
    }

    private var flashFill: Color {
        run.phase == .rest ? GarageTheme.raisedFill : GarageTheme.accent
    }

    private func stepper(_ title: String, value: Int, suffix: String, onDelta: @escaping (Int) -> Void) -> some View {
        HStack {
            Text(title)
                .font(GarageTheme.body(14, weight: .semibold))
                .foregroundStyle(GarageTheme.primaryText)
            Spacer()
            Button { onDelta(-1) } label: {
                Text("−").frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            Text("\(value)\(suffix)")
                .font(GarageTheme.body(15, weight: .semibold).monospacedDigit())
                .foregroundStyle(GarageTheme.primaryText)
                .frame(minWidth: 64)
            Button { onDelta(1) } label: {
                Text("+").frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(GarageTheme.accentBright)
    }
}
