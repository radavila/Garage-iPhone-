import SwiftUI
import SwiftData

struct ActiveGymSwitcherSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Gym.name) private var gyms: [Gym]
    @Query private var settings: [UserSettings]

    var onSwitched: (() -> Void)?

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
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    Image(systemName: "mappin.and.ellipse")
                        .foregroundStyle(GarageTheme.steelBright)
                    Text("Active gym")
                        .font(.headline)
                        .foregroundStyle(GarageTheme.steelBright)
                }

                VStack(spacing: 0) {
                    ForEach(orderedGyms, id: \.id) { gym in
                        Button {
                            select(gym)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(gym.name)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(GarageTheme.primaryText)
                                    Text(gym.template?.label ?? "Custom")
                                        .font(.caption)
                                        .foregroundStyle(GarageTheme.mutedText)
                                }
                                Spacer()
                                if gym.id == activeGymId {
                                    Image(systemName: "checkmark")
                                        .font(.body.weight(.bold))
                                        .foregroundStyle(GarageTheme.steelBright)
                                }
                            }
                            .padding(.vertical, 14)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if gym.id != orderedGyms.last?.id {
                            Divider().overlay(GarageTheme.divider)
                        }
                    }
                }

                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(GarageTheme.mutedText)
                    Text("Switching re-adapts today’s session")
                        .font(.footnote)
                        .foregroundStyle(GarageTheme.secondaryText)
                }
                .padding(.top, 8)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .garageScreen()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(GarageTheme.steelBright)
                }
            }
            .toolbarBackground(GarageTheme.charcoal.opacity(0.95), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationDragIndicator(.visible)
    }

    private func select(_ gym: Gym) {
        try? GymFactory.setActiveGym(gym, context: modelContext)
        onSwitched?()
        dismiss()
    }
}
