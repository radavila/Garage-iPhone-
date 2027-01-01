import SwiftUI

/// One-tap Rx / Scaled / DB-only / Bodyweight row. Selected cell is solid accent.
struct ScalingPresetRow: View {
    let selection: ScalingPreset
    let onSelect: (ScalingPreset) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("SCALE TODAY")
                .font(GarageTheme.eyebrow(12))
                .foregroundStyle(GarageTheme.secondaryText)
                .tracking(0.6)
            HStack(spacing: 8) {
                ForEach(ScalingPreset.allCases) { preset in
                    Button {
                        onSelect(preset)
                    } label: {
                        Text(preset.label.uppercased())
                            .font(GarageTheme.body(11, weight: .heavy))
                            .foregroundStyle(selection == preset ? Color.white : GarageTheme.primaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: GarageTheme.segmentRadius, style: .continuous)
                                    .fill(selection == preset ? GarageTheme.accent : Color.clear)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: GarageTheme.segmentRadius, style: .continuous)
                                            .stroke(
                                                selection == preset ? Color.clear : GarageTheme.controlBorder,
                                                lineWidth: 1
                                            )
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(preset.label)
                    .accessibilityAddTraits(selection == preset ? .isSelected : [])
                    .accessibilityHint("Re-adapts today’s session. Tap Rx to restore the generated plan.")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Scaling preset")
    }
}
