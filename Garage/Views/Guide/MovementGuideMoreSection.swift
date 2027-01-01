import SwiftUI

/// More → Movement guide and Terms entry points.
struct MovementGuideMoreSection: View {
    @State private var presented: Destination?

    private enum Destination: String, Identifiable {
        case guide
        case terms
        var id: String { rawValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Learn")
                .font(.headline)
                .foregroundStyle(GarageTheme.primaryText)
            Text("On-device how-to for every movement, and plain-language terms. Works offline.")
                .font(.footnote)
                .foregroundStyle(GarageTheme.secondaryText)

            row(title: "Movement guide", detail: "Cues, faults, easier and harder options", systemImage: "book") {
                presented = .guide
            }
            row(title: "Terms", detail: "Score, RPE, 5×5, time domain, and more", systemImage: "character.book.closed") {
                presented = .terms
            }
        }
        .sheet(item: $presented) { destination in
            switch destination {
            case .guide: MovementGuideListView()
            case .terms: GlossaryView()
            }
        }
    }

    private func row(title: String, detail: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(GarageTheme.steelBright)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(GarageTheme.primaryText)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(GarageTheme.secondaryText)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GarageTheme.mutedText)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(GarageTheme.charcoalMid.opacity(0.55))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(GarageTheme.divider, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
    }
}
