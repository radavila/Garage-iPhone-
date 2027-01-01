import SwiftUI

/// Collapsed-or-expanded defaults for the warm-up card. Persistence and skip rules stay in `WarmUpStore`.
enum WarmUpCardPresentation {
    /// Open warm-up with nothing checked starts collapsed. Any check (or a finished list) starts expanded.
    static func startsExpanded(_ log: WarmUpLog) -> Bool {
        log.doneCount > 0
    }

    static func collapsedSubtitle(_ log: WarmUpLog) -> String {
        let pieces = log.items.count == 1 ? "1 piece" : "\(log.items.count) pieces"
        return "\(pieces) · ~\(log.estimatedMinutes) min"
    }

    static func progressLabel(_ log: WarmUpLog) -> String {
        "\(log.doneCount)/\(log.items.count)"
    }
}

/// Dark warm-up card: collapsed strip by default, compact checklist when expanded.
struct WarmUpCard: View {
    let log: WarmUpLog
    var interactive: Bool = true
    var onToggle: (String) -> Void = { _ in }
    var onSkip: () -> Void = {}

    /// Nil means follow `WarmUpCardPresentation.startsExpanded`. Remembered only while this card is on screen.
    @State private var userExpanded: Bool?

    private var expanded: Bool {
        userExpanded ?? WarmUpCardPresentation.startsExpanded(log)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if expanded {
                expandedHeader
                progressBar
                itemList
                if interactive, log.isOpen {
                    skipButton
                }
            } else {
                collapsedRow
            }
        }
        .padding(14)
        .garageCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("warmup-card")
        .accessibilityHint("Check each piece off. Skip never counts as a missed workout.")
        .onChange(of: log.fingerprint) { _, _ in
            userExpanded = nil
        }
    }

    private var collapsedRow: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.25)) {
                userExpanded = true
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "flame")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(GarageTheme.accentBright)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Warm-up")
                        .font(GarageTheme.body(16, weight: .semibold))
                        .foregroundStyle(GarageTheme.primaryText)
                    Text(WarmUpCardPresentation.collapsedSubtitle(log))
                        .font(GarageTheme.body(13))
                        .foregroundStyle(GarageTheme.primaryText.opacity(0.60))
                }
                Spacer(minLength: 8)
                if log.doneCount > 0 {
                    Text(WarmUpCardPresentation.progressLabel(log))
                        .font(GarageTheme.body(13, weight: .semibold))
                        .foregroundStyle(GarageTheme.secondaryText)
                }
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GarageTheme.secondaryText)
                    .rotationEffect(.degrees(expanded ? 180 : 0))
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("warmup-expand")
        .accessibilityLabel("Warm-up, \(WarmUpCardPresentation.collapsedSubtitle(log))")
        .accessibilityHint("Expands the warm-up checklist. Check each piece off. Skip never counts as a missed workout.")
    }

    private var expandedHeader: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.25)) {
                userExpanded = false
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("WARM-UP · ~\(log.estimatedMinutes) MIN")
                    .font(GarageTheme.display(13, weight: .heavy))
                    .foregroundStyle(GarageTheme.accentBright)
                    .tracking(1.5)
                Spacer(minLength: 8)
                Text(WarmUpCardPresentation.progressLabel(log))
                    .font(GarageTheme.body(13, weight: .semibold))
                    .foregroundStyle(GarageTheme.secondaryText)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GarageTheme.secondaryText)
                    .rotationEffect(.degrees(180))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Warm-up, \(WarmUpCardPresentation.progressLabel(log)) checked")
        .accessibilityHint("Collapses the warm-up checklist.")
    }

    private var progressBar: some View {
        GeometryReader { geo in
            let total = max(log.items.count, 1)
            let fraction = CGFloat(log.doneCount) / CGFloat(total)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(GarageTheme.progressTrack)
                Capsule()
                    .fill(GarageTheme.accentBright)
                    .frame(width: max(0, geo.size.width * fraction))
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }

    private var itemList: some View {
        VStack(spacing: 0) {
            ForEach(Array(log.items.enumerated()), id: \.element.id) { index, item in
                row(item)
                if index < log.items.count - 1 {
                    Rectangle()
                        .fill(GarageTheme.divider)
                        .frame(height: 1)
                        .padding(.leading, 36)
                }
            }
        }
    }

    private func row(_ item: WarmUpItem) -> some View {
        Button {
            guard interactive, log.status != .skipped else { return }
            onToggle(item.id)
        } label: {
            HStack(alignment: .center, spacing: 12) {
                check(done: item.done)
                Text(item.name)
                    .font(GarageTheme.body(15, weight: .semibold))
                    .foregroundStyle(GarageTheme.primaryText.opacity(item.done ? 0.55 : 1))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(item.prescription)
                    .font(GarageTheme.body(13))
                    .foregroundStyle(GarageTheme.secondaryText)
                    .lineLimit(1)
                    .multilineTextAlignment(.trailing)
            }
            .frame(minHeight: 40)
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
                .strokeBorder(done ? Color.clear : GarageTheme.controlBorder, lineWidth: 1.5)
                .background(Circle().fill(done ? GarageTheme.accent : Color.clear))
                .frame(width: 24, height: 24)
            if done {
                Image(systemName: "checkmark")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.white)
            }
        }
        .accessibilityHidden(true)
    }

    private var skipButton: some View {
        Button(action: onSkip) {
            Text("Skip warm-up")
                .font(GarageTheme.body(13))
                .foregroundStyle(GarageTheme.secondaryText)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Skip warm-up")
        .accessibilityHint("Skipping the warm-up does not miss the workout.")
        .accessibilityIdentifier("warmup-skip")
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
