import SwiftUI

/// Post-finish check of whether scaled time and load matched the log. Changes nothing.
struct ScalingResultView: View {
    let snapshot: ScalingSnapshot
    var onCompleted: () -> Void

    @AccessibilityFocusState private var headlineFocused: Bool

    var body: some View {
        ZStack {
            GarageBackground()

            VStack(alignment: .leading, spacing: 20) {
                GarageWordmark()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)

                Text("Scaling")
                    .font(.title.weight(.bold))
                    .foregroundStyle(GarageTheme.primaryText)
                    .frame(maxWidth: .infinity)
                    .accessibilityFocused($headlineFocused)
                    .accessibilityAddTraits(.isHeader)

                Text("This compares the scaled plan with what you logged. Fitness level and the next workout stay as they are.")
                    .font(.subheadline)
                    .foregroundStyle(GarageTheme.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 12) {
                    fitRow(title: "Time", value: snapshot.timeFit.label)
                    fitRow(title: "Load", value: snapshot.loadFit.label)
                    if let planned = snapshot.plannedMinutes {
                        Text("Planned · ~\(planned) min")
                            .font(.caption)
                            .foregroundStyle(GarageTheme.mutedText)
                    }
                    if let durationLine = SessionDurationFormat.line(
                        seconds: snapshot.durationSeconds,
                        timeDomain: nil
                    ) {
                        Text("Logged · \(durationLine)")
                            .font(.caption)
                            .foregroundStyle(GarageTheme.mutedText)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(GarageTheme.charcoalMid.opacity(0.7))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(GarageTheme.divider, lineWidth: 1)
                        )
                )

                Spacer()

                GaragePrimaryButton(title: "Completed", action: onCompleted)
                    .accessibilityLabel("Completed")
                    .padding(.bottom, 28)
            }
            .padding(.horizontal, 20)
        }
        .preferredColorScheme(.dark)
        .onAppear { headlineFocused = true }
    }

    private func fitRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(.headline)
                .foregroundStyle(GarageTheme.primaryText)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GarageTheme.steelBright)
                .multilineTextAlignment(.trailing)
        }
    }
}
