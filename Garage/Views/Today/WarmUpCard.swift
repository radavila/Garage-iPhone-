import SwiftUI

/// Solid-orange warm-up card. Check fill is rgba(0,0,0,0.22) until done, then white with orange text.
struct WarmUpCard: View {
    let log: WarmUpLog
    var interactive: Bool = true
    var onToggle: (String) -> Void = { _ in }
    var onSkip: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("WARM-UP")
                    .font(GarageTheme.display(22, weight: .heavy))
                    .foregroundStyle(.white)
                    .tracking(0.6)
                Spacer()
                Text("~\(log.estimatedMinutes) min")
                    .font(GarageTheme.body(13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
            }
            Text("Check each piece off. Skip never counts as a missed workout.")
                .font(GarageTheme.body(13))
                .foregroundStyle(.white.opacity(0.85))

            VStack(spacing: 8) {
                ForEach(log.items) { item in
                    row(item)
                }
            }

            if interactive, log.isOpen {
                Button(action: onSkip) {
                    Text("Skip")
                        .font(GarageTheme.body(15, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: GarageTheme.buttonRadius, style: .continuous)
                                .stroke(Color.white.opacity(0.7), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Skip warm-up")
                .accessibilityHint("Skipping the warm-up does not miss the workout.")
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: GarageTheme.cardRadius, style: .continuous)
                .fill(GarageTheme.accent)
        )
        .accessibilityIdentifier("warmup-card")
    }

    private func row(_ item: WarmUpItem) -> some View {
        Button {
            guard interactive, log.status != .skipped else { return }
            onToggle(item.id)
        } label: {
            HStack(alignment: .center, spacing: 12) {
                check(done: item.done)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(GarageTheme.body(15, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(item.prescription)
                        .font(GarageTheme.body(13))
                        .foregroundStyle(.white.opacity(0.85))
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!interactive || log.status == .skipped)
        .accessibilityLabel("\(item.name), \(item.prescription)\(item.done ? ", done" : "")")
        .accessibilityAddTraits(item.done ? .isSelected : [])
    }

    private func check(done: Bool) -> some View {
        ZStack {
            Circle()
                .fill(done ? Color.white : Color.black.opacity(0.22))
                .frame(width: 28, height: 28)
            if done {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(GarageTheme.accent)
            }
        }
        .accessibilityHidden(true)
    }
}

/// After skip or completion, Today keeps a quiet summary instead of a second orange card.
struct WarmUpSummaryRow: View {
    let log: WarmUpLog

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: log.status == .skipped ? "forward.end" : "checkmark.circle.fill")
                .foregroundStyle(log.status == .completed ? GarageTheme.success : GarageTheme.secondaryText)
            VStack(alignment: .leading, spacing: 2) {
                Text(log.status.historyLine)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(GarageTheme.primaryText)
                if log.status == .partial || log.status == .completed {
                    Text("\(log.doneCount) of \(log.items.count) checked")
                        .font(.caption)
                        .foregroundStyle(GarageTheme.secondaryText)
                }
            }
            Spacer()
        }
        .padding(14)
        .garageCard()
        .accessibilityIdentifier("warmup-summary")
    }
}
