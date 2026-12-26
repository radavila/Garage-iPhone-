import SwiftUI

/// One adapted slot on Today: position, rendered movement, Adapted mark or pattern, and prescription.
struct TodaySlotRow: View {
    let slot: AdaptedSlot

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(slot.position).")
                .font(.body.weight(.semibold).monospacedDigit())
                .foregroundStyle(GarageTheme.steel)
                .frame(width: 28, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                Text(slot.renderedMovementName)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)

                if let adaptedLabel = slot.adaptedLabel {
                    Text(adaptedLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GarageTheme.steelBright)
                } else {
                    Text(slot.pattern)
                        .font(.caption)
                        .foregroundStyle(GarageTheme.mutedText)
                }
            }

            Spacer(minLength: 8)

            Text(slot.prescription)
                .font(.body.weight(.medium).monospacedDigit())
                .foregroundStyle(.white)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 160, alignment: .trailing)
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var parts = [
            "\(slot.position). \(slot.renderedMovementName)",
            slot.prescription,
        ]
        if let adaptedLabel = slot.adaptedLabel {
            parts.append(adaptedLabel)
        } else {
            parts.append(slot.pattern)
        }
        return parts.joined(separator: ", ")
    }
}
