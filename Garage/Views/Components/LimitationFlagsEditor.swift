import SwiftUI

/// Pill chips for limitation flags. Selected chips are solid accent `#e83e08`.
struct LimitationFlagsEditor: View {
    @Binding var selection: Set<LimitationFlag>
    var locked: Bool = false
    var onLockedTap: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(LimitationFlag.prompt.uppercased())
                .font(GarageTheme.display(28, weight: .heavy))
                .foregroundStyle(GarageTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(LimitationFlag.promptDetail)
                .font(.subheadline)
                .foregroundStyle(GarageTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            FlowChips(flags: LimitationFlag.allCases, selection: selection, locked: locked) { flag in
                if locked {
                    onLockedTap()
                    return
                }
                selection = LimitationFlag.toggling(flag, in: selection)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("limitation-flags-editor")
    }
}

private struct FlowChips: View {
    let flags: [LimitationFlag]
    let selection: Set<LimitationFlag>
    var locked: Bool
    var onTap: (LimitationFlag) -> Void

    var body: some View {
        FlexibleChipWrap(flags: flags) { flag in
            let selected = LimitationFlag.isSelected(flag, in: selection)
            Button {
                onTap(flag)
            } label: {
                Text(flag.label)
                    .font(GarageTheme.body(14, weight: .semibold))
                    .foregroundStyle(selected ? Color.white : GarageTheme.primaryText)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(selected ? GarageTheme.accent : GarageTheme.cardFill)
                    )
                    .overlay(
                        Capsule()
                            .stroke(selected ? GarageTheme.accent : GarageTheme.controlBorder, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(flag.label)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("flag-\(flag.rawValue)")
            .opacity(locked && flag != .none ? 0.7 : 1)
        }
    }
}

/// Simple wrapping layout for pill chips.
private struct FlexibleChipWrap<Content: View>: View {
    let flags: [LimitationFlag]
    @ViewBuilder var content: (LimitationFlag) -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { flag in
                        content(flag)
                    }
                }
            }
        }
    }

    /// Two rows keep the eight chips readable on a phone without measuring text.
    private var rows: [[LimitationFlag]] {
        [
            Array(flags.prefix(4)),
            Array(flags.dropFirst(4)),
        ]
    }
}

/// Small read-only chips on Today.
struct LimitationFlagChips: View {
    let flags: Set<LimitationFlag>

    var body: some View {
        if !flags.isEmpty {
            HStack(spacing: 6) {
                ForEach(LimitationFlag.bodyAreas.filter { flags.contains($0) }) { flag in
                    Text(flag.label)
                        .font(GarageTheme.body(12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(GarageTheme.accent))
                        .accessibilityIdentifier("today-flag-\(flag.rawValue)")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Training around \(LimitationFlag.bodyAreas.filter { flags.contains($0) }.map(\.label).joined(separator: ", "))")
        }
    }
}
