import SwiftUI

/// Compact Apple Health controls for Settings / More — permission UX + light activity readouts.
struct AppleHealthView: View {
    @ObservedObject var healthKit: HealthKitService
    @Binding var syncEnabled: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Apple Health")
                .font(.headline)
                .foregroundStyle(GarageTheme.primaryText)
            Text("Save completed Sweat Buddy sessions as workouts, and pull recent activity for a light overview. Sweat Buddy never requires Health access to train or log.")
                .font(.footnote)
                .foregroundStyle(GarageTheme.secondaryText)

            switch healthKit.availability {
            case .unavailable:
                statusRow(
                    icon: "heart.slash",
                    title: "Not available",
                    detail: "Apple Health isn’t available on this device (common on some simulators)."
                )
            case .available:
                availableContent
            }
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
        .task {
            healthKit.refreshAuthorizationStatus()
            if healthKit.writeAuthorization == .authorized {
                await healthKit.refreshActivitySnapshot()
            }
        }
    }

    @ViewBuilder
    private var availableContent: some View {
        switch healthKit.writeAuthorization {
        case .notDetermined:
            statusRow(
                icon: "heart.text.square",
                title: "Not connected",
                detail: "Connect to allow Sweat Buddy to save workouts and read recent activity."
            )
            connectButton(title: "Connect Apple Health")

        case .denied:
            statusRow(
                icon: "exclamationmark.shield",
                title: "Access denied",
                detail: "Enable Sweat Buddy under Settings → Health → Data Access & Devices, then return here."
            )
            connectButton(title: "Try again")

        case .authorized:
            Toggle(isOn: $syncEnabled) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Save sessions to Health")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(GarageTheme.primaryText)
                    Text("Writes a workout after you log or skip a completed session.")
                        .font(.caption)
                        .foregroundStyle(GarageTheme.secondaryText)
                }
            }
            .tint(GarageTheme.steelAccent)
            .accessibilityLabel("Save sessions to Apple Health")

            activityReadout

            if let message = healthKit.lastErrorMessage, !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(GarageTheme.mutedText)
            }
        }
    }

    @ViewBuilder
    private var activityReadout: some View {
        let snap = healthKit.activitySnapshot
        VStack(alignment: .leading, spacing: 10) {
            Text("Today from Health")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GarageTheme.steelBright)

            HStack(spacing: 16) {
                metricChip(
                    label: "Exercise",
                    value: snap.exerciseMinutesToday.map { "\($0) min" } ?? "—"
                )
                metricChip(
                    label: "Active energy",
                    value: snap.activeEnergyKcalToday.map { "\(Int($0.rounded())) kcal" } ?? "—"
                )
            }

            if snap.recentWorkouts.isEmpty {
                Text("No recent workouts visible yet. Grant read access or complete a session.")
                    .font(.caption)
                    .foregroundStyle(GarageTheme.mutedText)
            } else {
                Text("Recent workouts")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GarageTheme.secondaryText)
                ForEach(snap.recentWorkouts.prefix(5)) { workout in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(workout.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(GarageTheme.primaryText)
                                .lineLimit(1)
                            Text("\(workout.activityLabel) · \(workout.sourceName)")
                                .font(.caption2)
                                .foregroundStyle(GarageTheme.mutedText)
                        }
                        Spacer(minLength: 8)
                        Text("\(workout.durationMinutes) min")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(GarageTheme.secondaryText)
                    }
                }
            }
        }
        .padding(.top, 4)
    }

    private func metricChip(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(GarageTheme.mutedText)
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(GarageTheme.primaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(GarageTheme.charcoal.opacity(0.65))
        )
    }

    private func statusRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(GarageTheme.steelBright)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(GarageTheme.primaryText)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(GarageTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func connectButton(title: String) -> some View {
        Button {
            Task {
                let ok = await healthKit.requestAuthorization()
                if ok {
                    syncEnabled = true
                }
            }
        } label: {
            Text(title)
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
        .accessibilityLabel(title)
    }
}

#Preview {
    ScrollView {
        AppleHealthView(
            healthKit: .shared,
            syncEnabled: .constant(true)
        )
        .padding()
    }
    .garageScreen()
}
