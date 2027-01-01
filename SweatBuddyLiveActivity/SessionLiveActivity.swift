import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// Lock Screen and Dynamic Island for a guided session: movement, set n of m, rest countdown, and **Set done**.
struct SessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            SessionLockScreenView(context: context)
                .activityBackgroundTint(LiveActivityTheme.charcoal)
                .activitySystemActionForegroundColor(LiveActivityTheme.primaryText)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.movementName.uppercased())
                            .font(.custom("BarlowCondensed-Bold", size: 16))
                            .foregroundStyle(LiveActivityTheme.primaryText)
                            .lineLimit(1)
                        Text(context.state.isConditioning ? (context.state.conditioningLabel ?? setLine(context.state)) : setLine(context.state))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(LiveActivityTheme.steel)
                            .lineLimit(1)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    // The island's rounded corner clips a label here, so the countdown stands alone.
                    RestCountdown(state: context.state, isStale: context.isStale, size: 28, showsLabel: false)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        if let next = context.state.nextLine {
                            Text(next)
                                .font(.caption)
                                .foregroundStyle(LiveActivityTheme.steel)
                                .lineLimit(1)
                        }
                        Spacer()
                        SessionActionButton(attributes: context.attributes, state: context.state)
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: "figure.strengthtraining.traditional")
                    .foregroundStyle(LiveActivityTheme.steel)
            } compactTrailing: {
                if let range = conditioningRange(context.state), context.state.isConditioning, !context.isStale {
                    Text(timerInterval: range, countsDown: context.state.conditioningCountsDown ?? true)
                        .monospacedDigit()
                        .frame(maxWidth: 52)
                        .foregroundStyle(LiveActivityTheme.primaryText)
                } else if context.state.isResting, !context.isStale, let range = restRange(context.state) {
                    Text(timerInterval: range, countsDown: true)
                        .monospacedDigit()
                        .frame(maxWidth: 44)
                        .foregroundStyle(LiveActivityTheme.primaryText)
                } else {
                    Text("\(context.state.setNumber)/\(context.state.setCount)")
                        .monospacedDigit()
                        .foregroundStyle(LiveActivityTheme.primaryText)
                }
            } minimal: {
                if let range = conditioningRange(context.state), context.state.isConditioning, !context.isStale {
                    Text(timerInterval: range, countsDown: context.state.conditioningCountsDown ?? true)
                        .monospacedDigit()
                        .font(.caption2)
                        .foregroundStyle(LiveActivityTheme.primaryText)
                } else if context.state.isResting, !context.isStale, let range = restRange(context.state) {
                    Text(timerInterval: range, countsDown: true)
                        .monospacedDigit()
                        .font(.caption2)
                        .foregroundStyle(LiveActivityTheme.primaryText)
                } else {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .foregroundStyle(LiveActivityTheme.steel)
                }
            }
            .keylineTint(LiveActivityTheme.steel)
        }
    }
}

private struct SessionLockScreenView: View {
    let context: ActivityViewContext<SessionActivityAttributes>

    var body: some View {
        let state = context.state
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("SWEAT BUDDY")
                    .font(.caption2.weight(.heavy))
                    .tracking(1)
                    .foregroundStyle(LiveActivityTheme.steel)
                Spacer()
                Text("Slot \(state.slotPosition) of \(state.slotCount)")
                    .font(.caption2)
                    .foregroundStyle(LiveActivityTheme.muted)
            }
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(state.movementName.uppercased())
                        .font(.custom("BarlowCondensed-Bold", size: 20))
                        .foregroundStyle(LiveActivityTheme.primaryText)
                        .lineLimit(1)
                    Text(state.isConditioning ? conditioningLine(state) : setLine(state))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(LiveActivityTheme.steel)
                        .lineLimit(1)
                    if let next = state.nextLine {
                        Text(next)
                            .font(.caption)
                            .foregroundStyle(LiveActivityTheme.muted)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                RestCountdown(state: state, isStale: context.isStale, size: 34)
            }
            if state.isConditioning, !context.isStale, let range = conditioningRange(state), state.conditioningCountsDown == true {
                ProgressView(timerInterval: range, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(LiveActivityTheme.accentBright)
            } else if state.isResting, !context.isStale, let range = restRange(state) {
                ProgressView(timerInterval: range, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(LiveActivityTheme.accentBright)
            }
            HStack {
                Spacer()
                SessionActionButton(attributes: context.attributes, state: state)
            }
        }
        .padding(16)
    }
}

private struct RestCountdown: View {
    let state: SessionActivityAttributes.ContentState
    let isStale: Bool
    let size: CGFloat
    var showsLabel = true

    var body: some View {
        if state.isFinished {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: size * 0.8))
                .foregroundStyle(LiveActivityTheme.success)
        } else if state.isConditioning, !isStale, let range = conditioningRange(state) {
            VStack(alignment: .trailing, spacing: 0) {
                if showsLabel {
                    Text(state.conditioningCountsDown == true ? "TIMER" : "TIME")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(LiveActivityTheme.steel)
                }
                Text(timerInterval: range, countsDown: state.conditioningCountsDown ?? true)
                    .font(.custom("BarlowCondensed-Bold", size: size).monospacedDigit())
                    .foregroundStyle(LiveActivityTheme.accentBright)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: size * 3, alignment: .trailing)
            }
        } else if state.isResting, !isStale, let range = restRange(state) {
            VStack(alignment: .trailing, spacing: 0) {
                if showsLabel {
                    Text("REST")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(LiveActivityTheme.steel)
                }
                Text(timerInterval: range, countsDown: true)
                    .font(.custom("BarlowCondensed-Bold", size: size).monospacedDigit())
                    .foregroundStyle(LiveActivityTheme.accentBright)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: size * 3, alignment: .trailing)
            }
        } else {
            Text(state.isResting ? "Rest done" : "Go")
                .font(.headline)
                .foregroundStyle(LiveActivityTheme.primaryText)
        }
    }
}

private struct SessionActionButton: View {
    let attributes: SessionActivityAttributes
    let state: SessionActivityAttributes.ContentState

    var body: some View {
        if state.conditioningCanRoundDone == true {
            Button(intent: ConditioningRoundDoneIntent(
                workoutId: attributes.workoutId,
                completedRounds: state.conditioningCompletedRounds ?? 0
            )) {
                Label("Round done", systemImage: "checkmark")
                    .font(.custom("Barlow-ExtraBold", size: 14))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.borderedProminent)
            .tint(LiveActivityTheme.accent)
        } else if let setId = state.setId {
            Button(intent: GuidedSetDoneIntent(workoutId: attributes.workoutId, setId: setId)) {
                Label("Set done", systemImage: "checkmark")
                    .font(.custom("Barlow-ExtraBold", size: 14))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.borderedProminent)
            .tint(LiveActivityTheme.accent)
        } else if state.isConditioning {
            Text("Timer running · finish in the app")
                .font(.caption)
                .foregroundStyle(LiveActivityTheme.steel)
        } else {
            Text("All sets done · finish in the app")
                .font(.caption)
                .foregroundStyle(LiveActivityTheme.steel)
        }
    }
}

private func setLine(_ state: SessionActivityAttributes.ContentState) -> String {
    let set = state.isFinished ? "All sets done" : "Set \(state.setNumber) of \(state.setCount)"
    guard !state.isFinished, let detail = state.setDetail else { return set }
    return "\(set) · \(detail)"
}

private func restRange(_ state: SessionActivityAttributes.ContentState) -> ClosedRange<Date>? {
    guard let end = state.restEndsAt else { return nil }
    let start = min(state.restStartedAt ?? end, end)
    return start...end
}

private func conditioningRange(_ state: SessionActivityAttributes.ContentState) -> ClosedRange<Date>? {
    guard state.isConditioning else { return nil }
    if state.conditioningCountsDown == false, let start = state.conditioningClockStartedAt {
        return start...start.addingTimeInterval(24 * 60 * 60)
    }
    guard let end = state.conditioningClockEndsAt else { return nil }
    let start = min(state.conditioningClockStartedAt ?? end, end)
    return start...end
}

private func conditioningLine(_ state: SessionActivityAttributes.ContentState) -> String {
    let label = state.conditioningLabel ?? "Timer"
    if let rounds = state.conditioningCompletedRounds, state.conditioningCanRoundDone == true {
        return "\(label) · \(rounds) rounds"
    }
    return label
}

private enum LiveActivityTheme {
    static let charcoal = Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x14 / 255)
    static let steel = Color(red: 0xf5 / 255, green: 0xf2 / 255, blue: 0xee / 255).opacity(0.60)
    static let accent = Color(red: 0xe8 / 255, green: 0x3e / 255, blue: 0x08 / 255)
    static let accentBright = Color(red: 0xff / 255, green: 0x6a / 255, blue: 0x33 / 255)
    static let primaryText = Color(red: 0xf5 / 255, green: 0xf2 / 255, blue: 0xee / 255)
    static let success = Color(red: 0x9e / 255, green: 0xd6 / 255, blue: 0x9e / 255)
    static let muted = Color(red: 0xf5 / 255, green: 0xf2 / 255, blue: 0xee / 255).opacity(0.50)
    static let progressTrack = Color(red: 0x33 / 255, green: 0x33 / 255, blue: 0x33 / 255)
}
