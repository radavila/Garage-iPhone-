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
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.movementName)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(setLine(context.state))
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
                        SetDoneButton(attributes: context.attributes, state: context.state)
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: "figure.strengthtraining.traditional")
                    .foregroundStyle(LiveActivityTheme.steel)
            } compactTrailing: {
                if context.state.isResting, !context.isStale, let range = restRange(context.state) {
                    Text(timerInterval: range, countsDown: true)
                        .monospacedDigit()
                        .frame(maxWidth: 44)
                        .foregroundStyle(.white)
                } else {
                    Text("\(context.state.setNumber)/\(context.state.setCount)")
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            } minimal: {
                if context.state.isResting, !context.isStale, let range = restRange(context.state) {
                    Text(timerInterval: range, countsDown: true)
                        .monospacedDigit()
                        .font(.caption2)
                        .foregroundStyle(.white)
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
                    Text(state.movementName)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(setLine(state))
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
            if state.isResting, !context.isStale, let range = restRange(state) {
                ProgressView(timerInterval: range, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(LiveActivityTheme.steel)
            }
            HStack {
                Spacer()
                SetDoneButton(attributes: context.attributes, state: state)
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
                .foregroundStyle(LiveActivityTheme.steel)
        } else if state.isResting, !isStale, let range = restRange(state) {
            VStack(alignment: .trailing, spacing: 0) {
                if showsLabel {
                    Text("REST")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(LiveActivityTheme.steel)
                }
                Text(timerInterval: range, countsDown: true)
                    .font(.system(size: size, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: size * 3, alignment: .trailing)
            }
        } else {
            Text(state.isResting ? "Rest done" : "Go")
                .font(.headline)
                .foregroundStyle(.white)
        }
    }
}

private struct SetDoneButton: View {
    let attributes: SessionActivityAttributes
    let state: SessionActivityAttributes.ContentState

    var body: some View {
        if let setId = state.setId {
            Button(intent: GuidedSetDoneIntent(workoutId: attributes.workoutId, setId: setId)) {
                Label("Set done", systemImage: "checkmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.borderedProminent)
            .tint(LiveActivityTheme.accent)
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

private enum LiveActivityTheme {
    static let charcoal = Color(red: 0x17 / 255, green: 0x18 / 255, blue: 0x1A / 255)
    static let steel = Color(red: 0xB3 / 255, green: 0xBF / 255, blue: 0xD1 / 255)
    static let accent = Color(red: 0x73 / 255, green: 0x8C / 255, blue: 0xA6 / 255)
    static let muted = Color.white.opacity(0.5)
}
