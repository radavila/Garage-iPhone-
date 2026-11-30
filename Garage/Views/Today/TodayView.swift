import SwiftUI
import SwiftData

struct TodayView: View {
    @Query private var settings: [UserSettings]

    private var methodology: TrainingMethodology {
        settings.first?.methodology ?? .default
    }

    private var dateLabel: String {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.setLocalizedDateFormatFromTemplate("EEE·MMM d")
        return formatter.string(from: .now)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header

                GarageEmptyState(
                    title: "No session yet",
                    message: "Today’s workout arrives in the next phase. Active methodology: \(methodology.label).",
                    systemImage: "figure.strengthtraining.traditional"
                )

                Text("Open More to change training methodology. Session design will follow that choice.")
                    .font(.footnote)
                    .foregroundStyle(GarageTheme.mutedText)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .garageScreen()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            GarageWordmark()
                .frame(maxWidth: .infinity)

            HStack {
                Text(dateLabel)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(GarageTheme.secondaryText)
                Spacer()
                // Placeholder for Phase 4 active-gym control
                Label("Home Gym", systemImage: "chevron.down")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(GarageTheme.steelBright)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
                            .stroke(GarageTheme.divider, lineWidth: 1)
                            .background(Capsule().fill(GarageTheme.charcoalMid.opacity(0.7)))
                    )
                    .accessibilityLabel("Active gym placeholder")
            }
        }
    }
}

#Preview {
    TodayView()
        .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
