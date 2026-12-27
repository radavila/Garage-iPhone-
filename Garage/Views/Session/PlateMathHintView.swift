import SwiftUI

/// Plates per side for a barbell load from this gym's bar and plates, or the closest loads it can build
/// with one tap to use one.
struct PlateMathHintView: View {
    let load: Double
    let inventory: PlateInventory
    var onUseLoad: (Double) -> Void

    private var result: PlateMathResult {
        PlateMath.solve(target: load, inventory: inventory)
    }

    var body: some View {
        let result = result
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "circle.grid.2x1")
                .font(.caption2)
                .foregroundStyle(GarageTheme.mutedText)
            if let exact = result.exact {
                Text(PlateMath.text(exact, unit: inventory.unit))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(GarageTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Closest here:")
                    .font(.caption)
                    .foregroundStyle(GarageTheme.secondaryText)
                ForEach([result.below, result.above].compactMap { $0 }, id: \.total) { option in
                    Button("\(SetNumberFormat.number(option.total)) \(inventory.unit.rawValue)") {
                        onUseLoad(option.total)
                    }
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(GarageTheme.steelBright)
                    .buttonStyle(.plain)
                    .accessibilityLabel("Use \(SetNumberFormat.number(option.total)) \(inventory.unit.rawValue)")
                    .accessibilityHint(PlateMath.text(option, unit: inventory.unit))
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
    }
}
