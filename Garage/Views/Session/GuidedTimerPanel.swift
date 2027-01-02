import SwiftUI

/// Rest countdown with ±15 s and Skip rest, the work timer for timed sets, or the slot's rest length.
struct GuidedTimerPanel: View {
    let progress: GuidedProgress
    let now: Date
    /// Rest after each set in the current slot.
    let slotRestSeconds: Int
    let isFinished: Bool
    var onAdjust: (Int) -> Void
    var onSkipRest: () -> Void
    var onStopWork: () -> Void
    var onSkipCountdown: () -> Void = {}

    private var restRemaining: Int {
        GuidedSessionState.remainingSeconds(until: progress.restEndsAt, now: now)
    }

    private var workRemaining: Int {
        GuidedSessionState.remainingSeconds(until: progress.workEndsAt, now: now)
    }

    private var countdownRemaining: Int {
        GuidedSessionState.remainingSeconds(until: progress.workCountdownEndsAt, now: now)
    }

    var body: some View {
        Group {
            if isFinished {
                finished
            } else if progress.workCountdownEndsAt != nil {
                countdown
            } else if progress.workEndsAt != nil {
                work
            } else if progress.phase == .rest, progress.restEndsAt != nil {
                rest
            } else {
                idle
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(GarageTheme.charcoalMid.opacity(0.6))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(GarageTheme.divider, lineWidth: 1)
                )
        )
    }

    private var rest: some View {
        VStack(spacing: 12) {
            GarageEyebrow(text: "REST")
            ZStack {
                Circle()
                    .stroke(GarageTheme.progressTrack, lineWidth: 8)
                Circle()
                    .trim(from: 0, to: restFraction)
                    .stroke(GarageTheme.accentBright, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.5), value: restFraction)
                Text(SetNumberFormat.clock(restRemaining))
                    .font(GarageTheme.timer(46))
                    .foregroundStyle(GarageTheme.primaryText)
            }
            .frame(width: 150, height: 150)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Rest, \(restRemaining) seconds left")

            HStack(spacing: 12) {
                adjustButton(-RestDefaults.step)
                Button("Skip rest", action: onSkipRest)
                    .font(GarageTheme.body(14, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(GarageTheme.accent))
                    .buttonStyle(.plain)
                adjustButton(RestDefaults.step)
            }
        }
    }

    private var countdown: some View {
        VStack(spacing: 10) {
            GarageEyebrow(text: "GET READY")
            Button(action: onSkipCountdown) {
                Text("\(countdownRemaining)")
                    .font(GarageTheme.timer(96))
                    .foregroundStyle(GarageTheme.primaryText)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Start countdown, \(countdownRemaining) seconds. Tap to skip.")
            .accessibilityIdentifier("timed-set-countdown")
            Text("Tap to skip")
                .font(GarageTheme.body(13))
                .foregroundStyle(GarageTheme.mutedText)
        }
    }

    private var work: some View {
        VStack(spacing: 10) {
            GarageEyebrow(text: "WORK")
            Text(SetNumberFormat.clock(workRemaining))
                .font(GarageTheme.timer(74))
                .foregroundStyle(GarageTheme.accentBright)
                .accessibilityLabel("Work, \(workRemaining) seconds left")
            Button("Stop timer", action: onStopWork)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GarageTheme.steelBright)
                .buttonStyle(.plain)
        }
    }

    private var idle: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Rest \(SetNumberFormat.clock(slotRestSeconds)) after each set")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(GarageTheme.primaryText)
                Text("Starts when you mark a set done.")
                    .font(.caption)
                    .foregroundStyle(GarageTheme.secondaryText)
            }
            Spacer()
            adjustButton(-RestDefaults.step)
            adjustButton(RestDefaults.step)
        }
    }

    private var finished: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title2)
                .foregroundStyle(GarageTheme.success)
            VStack(alignment: .leading, spacing: 2) {
                Text("All sets done")
                    .font(.headline)
                    .foregroundStyle(GarageTheme.primaryText)
                Text("Finish to review and save your log.")
                    .font(.caption)
                    .foregroundStyle(GarageTheme.secondaryText)
            }
            Spacer()
        }
    }

    private var restFraction: CGFloat {
        guard let total = progress.restTotalSeconds, total > 0 else { return 0 }
        return CGFloat(restRemaining) / CGFloat(total)
    }

    private func adjustButton(_ delta: Int) -> some View {
        Button {
            onAdjust(delta)
        } label: {
            Text(delta > 0 ? "+\(delta) s" : "−\(-delta) s")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(GarageTheme.steelBright)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Capsule().stroke(GarageTheme.controlBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(delta > 0 ? "Add \(delta) seconds of rest" : "Remove \(-delta) seconds of rest")
    }
}
