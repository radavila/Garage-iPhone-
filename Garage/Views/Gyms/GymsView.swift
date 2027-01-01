import SwiftUI
import SwiftData

struct GymsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Gym.createdAt) private var gyms: [Gym]
    @Query private var settings: [UserSettings]

    @ObservedObject private var entitlements = EntitlementManager.shared
    @State private var showCreateSheet = false
    @State private var path = NavigationPath()

    private var activeGymId: String? {
        settings.first?.activeGymId
    }

    private var orderedGyms: [Gym] {
        gyms.sorted { lhs, rhs in
            if lhs.isDefault != rhs.isDefault { return lhs.isDefault && !rhs.isDefault }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    var body: some View {
        // Screenshot shortcut: present the first gym editor without relying on NavigationPath timing.
        if ScreenshotLaunch.openFirstGym, let gym = orderedGyms.first {
            NavigationStack {
                GymEditView(gym: gym)
            }
        } else {
            gymsList
        }
    }

    private var gymsList: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 18) {
                        GarageWordmark()
                            .frame(maxWidth: .infinity)
                        Text("Gyms")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(GarageTheme.primaryText)
                    }

                    if orderedGyms.isEmpty {
                        GarageEmptyState(
                            title: "No gyms yet",
                            message: "Create a gym from a template to start adapting sessions to your equipment.",
                            systemImage: "dumbbell.fill"
                        )
                    } else {
                        VStack(spacing: 0) {
                            ForEach(orderedGyms, id: \.id) { gym in
                                Button {
                                    path.append(gym.id)
                                } label: {
                                    gymRow(gym)
                                }
                                .buttonStyle(.plain)

                                if gym.id != orderedGyms.last?.id {
                                    Divider().overlay(GarageTheme.divider)
                                }
                            }
                        }
                    }

                    Button {
                        if entitlements.requestAddGym(existingCount: gyms.count) {
                            showCreateSheet = true
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Label("Create from template", systemImage: "plus")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(GarageTheme.steelBright)
                            if !entitlements.canAddGym(existingCount: gyms.count) {
                                Image(systemName: "lock.fill")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(GarageTheme.accentBright)
                                    .accessibilityLabel("Paid")
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                    .accessibilityIdentifier("create-gym")
                }
                .garageScrollContent()
            }
            .garageScreen()
            .navigationDestination(for: String.self) { gymId in
                if let gym = gyms.first(where: { $0.id == gymId }) {
                    GymEditView(gym: gym)
                } else {
                    Text("Gym not found")
                        .foregroundStyle(GarageTheme.secondaryText)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .garageScreen()
                }
            }
            .sheet(isPresented: $showCreateSheet) {
                CreateGymSheet { gym in
                    path.append(gym.id)
                }
            }
        }
    }

    private func gymRow(_ gym: Gym) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(gym.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(GarageTheme.primaryText)

                if gym.isDefault {
                    Text("Default")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(GarageTheme.steelBright)
                }

                HStack(spacing: 6) {
                    Text(gym.template?.label ?? "Custom")
                    Text("·")
                    Text("\(gym.enabledPieceCount) pieces")
                    if gym.id == activeGymId {
                        Text("·")
                        Text("Active")
                            .foregroundStyle(GarageTheme.steelBright)
                    }
                }
                .font(.footnote)
                .foregroundStyle(GarageTheme.secondaryText)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(GarageTheme.mutedText)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
        .contextMenu {
            Button {
                try? GymFactory.setDefaultGym(gym, context: modelContext)
            } label: {
                Label("Set as default", systemImage: "checkmark.seal")
            }
            Button {
                try? GymFactory.setActiveGym(gym, context: modelContext)
            } label: {
                Label("Use on Today", systemImage: "location")
            }
            Button(role: .destructive) {
                try? GymFactory.deleteGym(gym, context: modelContext)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(gym.name), \(gym.template?.label ?? "custom"), \(gym.enabledPieceCount) pieces")
        .accessibilityHint("Opens inventory editor")
    }
}

#Preview {
    GymsView()
        .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
