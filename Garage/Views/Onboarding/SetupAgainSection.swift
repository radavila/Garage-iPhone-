import SwiftData
import SwiftUI

/// More → Run setup again. Reopens onboarding without deleting gyms, results, or completed days.
struct SetupAgainSection: View {
    @Query private var settingsRows: [UserSettings]
    @State private var showSetup = false

    private var scheduleLine: String {
        guard let settings = settingsRows.first else { return "" }
        let days = settings.trainingDaysPerWeek > 0
            ? "\(settings.trainingDaysPerWeek) days a week"
            : "the methodology’s built-in week"
        return "Now: \(settings.methodology.label), \(settings.fitnessLevel.label), \(days), \(settings.defaultTimeBias.sessionLengthLabel.lowercased())."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Setup")
                .font(.headline)
                .foregroundStyle(GarageTheme.primaryText)
            Text("Answer the setup questions again to change your goal, level, gym, training days, and what to train around. Gyms, results, and completed days stay.")
                .font(.footnote)
                .foregroundStyle(GarageTheme.secondaryText)
            if !scheduleLine.isEmpty {
                Text(scheduleLine)
                    .font(.caption)
                    .foregroundStyle(GarageTheme.steelBright)
            }
            Button {
                showSetup = true
            } label: {
                Text("Run setup again")
                    .font(GarageTheme.body(16, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: GarageTheme.buttonRadius, style: .continuous)
                            .fill(GarageTheme.accent)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("run-setup-again")
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(GarageTheme.divider, lineWidth: 1)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(GarageTheme.charcoalMid.opacity(0.55))
                )
        )
        .fullScreenCover(isPresented: $showSetup) {
            OnboardingView(mode: .rerun) {
                showSetup = false
            }
        }
    }
}
