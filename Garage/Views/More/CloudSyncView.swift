import SwiftUI

/// iCloud / CloudKit sync controls for Settings / More.
/// Local training always works; HealthKit is never part of this sync path.
struct CloudSyncView: View {
    @ObservedObject var sync: CloudSyncService

    private var lastSyncText: String {
        guard let date = sync.lastSyncAt else { return "Never" }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("iCloud Sync")
                .font(.headline)
                .foregroundStyle(GarageTheme.primaryText)
            Text("Keeps gyms, methodology settings, planned sessions, and logged results in sync across your devices signed into the same iCloud account. Apple Health data stays on this device.")
                .font(.footnote)
                .foregroundStyle(GarageTheme.secondaryText)

            Toggle(isOn: Binding(
                get: { sync.isEnabled },
                set: { sync.setEnabled($0) }
            )) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sync with iCloud")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(GarageTheme.primaryText)
                    Text("Uses your private CloudKit database. Offline edits stay on device until the next sync.")
                        .font(.caption)
                        .foregroundStyle(GarageTheme.secondaryText)
                }
            }
            .tint(GarageTheme.steelAccent)
            .accessibilityLabel("Sync with iCloud")

            statusBlock

            HStack(alignment: .firstTextBaseline) {
                Text("Last sync")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(GarageTheme.steelBright)
                Spacer()
                Text(lastSyncText)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(GarageTheme.secondaryText)
            }

            if sync.phase == .waitingForRestart {
                statusRow(
                    icon: "arrow.clockwise.circle",
                    title: "Restart required",
                    detail: "Quit and reopen Sweat Buddy to apply the iCloud sync change."
                )
            }

            if let message = sync.lastErrorMessage, !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(GarageTheme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                Task { await sync.refreshAccountStatus() }
            } label: {
                Text("Refresh status")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(GarageTheme.primaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(GarageTheme.charcoal.opacity(0.9))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(GarageTheme.divider, lineWidth: 1)
                            )
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Refresh iCloud sync status")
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
            sync.refreshFromPreferences()
            await sync.refreshAccountStatus()
        }
    }

    @ViewBuilder
    private var statusBlock: some View {
        switch sync.phase {
        case .off:
            statusRow(
                icon: "icloud.slash",
                title: "Sync off",
                detail: "Everything stays on this iPhone. Turn on sync when you want another device to share gyms and results."
            )
        case .waitingForRestart:
            EmptyView()
        case .idle:
            statusRow(
                icon: "checkmark.icloud",
                title: accountTitle,
                detail: "Local-first: edits work offline and upload when iCloud is reachable."
            )
        case .syncing:
            statusRow(
                icon: "arrow.triangle.2.circlepath.icloud",
                title: "Syncing…",
                detail: "Pulling or pushing recent changes through CloudKit."
            )
        case .offline:
            statusRow(
                icon: "wifi.slash",
                title: "Offline",
                detail: "No network right now. Keep training — Sweat Buddy will sync when you’re back online."
            )
        case .error:
            statusRow(
                icon: "exclamationmark.icloud",
                title: "Needs attention",
                detail: sync.lastErrorMessage
                    ?? "Check iCloud sign-in and network, then refresh."
            )
        }
    }

    private var accountTitle: String {
        switch sync.accountState {
        case .available: return "iCloud ready"
        case .checking: return "Checking iCloud…"
        case .noAccount: return "Not signed in"
        case .restricted: return "iCloud restricted"
        case .couldNotDetermine: return "Account unknown"
        case .temporarilyUnavailable: return "iCloud unavailable"
        }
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
}

#Preview {
    ScrollView {
        CloudSyncView(sync: .shared)
            .padding()
    }
    .garageScreen()
}
