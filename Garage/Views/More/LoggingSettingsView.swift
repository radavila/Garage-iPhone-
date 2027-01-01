import SwiftUI
import SwiftData

/// More → Logging: how Log shows effort on set rows.
struct LoggingSettingsView: View {
    @Query private var settingsRows: [UserSettings]
    @Environment(\.modelContext) private var modelContext

    private var active: EffortScale {
        settingsRows.first?.effortScale ?? .default
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Logging")
                .font(.headline)
                .foregroundStyle(GarageTheme.primaryText)
            Text("Effort on each set is optional. It is saved the same way whichever scale you pick, so you can switch any time.")
                .font(.footnote)
                .foregroundStyle(GarageTheme.secondaryText)

            ForEach(EffortScale.allCases) { option in
                Button {
                    select(option)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: active == option ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(active == option ? GarageTheme.success : GarageTheme.mutedText)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(option.label)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(GarageTheme.primaryText)
                            Text(option.detail)
                                .font(.caption)
                                .foregroundStyle(GarageTheme.secondaryText)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(active == option ? GarageTheme.steelAccent.opacity(0.22) : GarageTheme.charcoalMid.opacity(0.55))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(active == option ? GarageTheme.steelAccent.opacity(0.7) : GarageTheme.divider, lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Effort scale: \(option.label)")
                .accessibilityAddTraits(active == option ? .isSelected : [])
            }
        }
    }

    private func select(_ option: EffortScale) {
        let row: UserSettings
        if let existing = settingsRows.first {
            row = existing
        } else {
            row = UserSettings()
            modelContext.insert(row)
        }
        row.effortScale = option
        try? modelContext.save()
    }
}
