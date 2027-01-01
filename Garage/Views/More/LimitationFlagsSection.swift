import SwiftData
import SwiftUI

/// More → limitation flags. Paid; locked installs see the chips and a paywall sheet.
struct LimitationFlagsSection: View {
    @Query private var settingsRows: [UserSettings]
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var entitlements = EntitlementManager.shared

    @State private var selection: Set<LimitationFlag> = []
    @State private var didLoad = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Train around")
                .font(.headline)
                .foregroundStyle(GarageTheme.primaryText)
            if !LimitationAccess.isEnabled {
                Text("Limitation flags are part of Monthly and Sweat Buddy Lifetime. Free keeps the generated week, guided session, and logging.")
                    .font(.footnote)
                    .foregroundStyle(GarageTheme.secondaryText)
            }
            LimitationFlagsEditor(
                selection: $selection,
                locked: !LimitationAccess.isEnabled,
                onLockedTap: { _ = entitlements.request(.limitationFlags) }
            )
        }
        .onAppear(perform: load)
        .onChange(of: selection) { _, next in
            persist(next)
        }
        .onChange(of: entitlements.snapshot) { _, _ in
            load()
        }
        .accessibilityIdentifier("more-limitation-flags")
    }

    private func load() {
        selection = settingsRows.first?.limitationFlags ?? []
        didLoad = true
    }

    private func persist(_ next: Set<LimitationFlag>) {
        guard didLoad, LimitationAccess.isEnabled else { return }
        let row: UserSettings
        if let existing = settingsRows.first {
            row = existing
        } else {
            row = UserSettings()
            modelContext.insert(row)
        }
        guard row.limitationFlags != next else { return }
        row.limitationFlags = next
        try? modelContext.save()
        PhoneWatchBridge.shared.publishTodayIfPossible()
    }
}
