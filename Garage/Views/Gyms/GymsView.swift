import SwiftUI
import SwiftData

/// Minimal Phase 4a stub — rich Gyms management UI lands in Phase 4b.
struct GymsView: View {
    @Query(sort: \Gym.name) private var gyms: [Gym]
    @Query private var settings: [UserSettings]
    @Query(sort: \MovementSubstitution.priority) private var substitutions: [MovementSubstitution]

    private var activeGymId: String? {
        settings.first?.activeGymId
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    GarageWordmark(size: 36)
                    Text("Gyms")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                    Spacer()
                }

                Text("Adaptation engine and seed inventories are ready. Full create/edit UI arrives next.")
                    .font(.footnote)
                    .foregroundStyle(GarageTheme.secondaryText)

                if gyms.isEmpty {
                    GarageEmptyState(
                        title: "No gyms seeded",
                        message: "Gym profiles should seed on launch. Check SwiftData container setup.",
                        systemImage: "dumbbell.fill"
                    )
                } else {
                    VStack(spacing: 0) {
                        ForEach(gyms, id: \.id) { gym in
                            gymRow(gym)
                            if gym.id != gyms.last?.id {
                                Divider().overlay(GarageTheme.divider)
                            }
                        }
                    }
                }

                Text("\(substitutions.count) substitution rules seeded · slots are never dropped")
                    .font(.caption)
                    .foregroundStyle(GarageTheme.mutedText)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .garageScreen()
    }

    private func gymRow(_ gym: Gym) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(gym.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                    if gym.isDefault {
                        Text("Default")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(GarageTheme.steelBright)
                    }
                    if gym.id == activeGymId {
                        Text("Active")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(GarageTheme.steel)
                    }
                }
                Text("\(gym.template?.label ?? "Custom") · \(gym.enabledPieceCount) pieces")
                    .font(.footnote)
                    .foregroundStyle(GarageTheme.secondaryText)
            }
            Spacer()
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(gym.name), \(gym.template?.label ?? "custom"), \(gym.enabledPieceCount) pieces")
    }
}

#Preview {
    GymsView()
        .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
