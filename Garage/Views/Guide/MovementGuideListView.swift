import SwiftData
import SwiftUI

/// More → Movement guide: every catalog movement, grouped by pattern.
struct MovementGuideListView: View {
    @Query(sort: \Movement.sortOrder) private var movements: [Movement]
    @Query private var settings: [UserSettings]
    @Query private var gyms: [Gym]
    @Environment(\.dismiss) private var dismiss

    private var activeGym: Gym? {
        if let id = settings.first?.activeGymId, let match = gyms.first(where: { $0.id == id }) {
            return match
        }
        return gyms.first(where: \.isDefault) ?? gyms.first
    }

    var body: some View {
        let context = MovementGuideContext(movements: movements, gym: activeGym)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("Cues, common faults, and easier or harder options for every movement. Availability is checked against \(activeGym?.name ?? "the active gym").")
                        .font(.footnote)
                        .foregroundStyle(GarageTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(MovementPattern.allCases) { pattern in
                        let rows = movements.filter { $0.movementPattern == pattern }
                        if !rows.isEmpty {
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(spacing: 10) {
                                    PatternArtView(pattern: pattern, size: 32)
                                    Text(pattern.label.capitalized)
                                        .font(.headline)
                                        .foregroundStyle(GarageTheme.primaryText)
                                }
                                .padding(.bottom, 6)
                                ForEach(rows, id: \.key) { movement in
                                    NavigationLink {
                                        MovementGuideDetailView(movementKey: movement.key, context: context)
                                    } label: {
                                        HStack {
                                            Text(movement.name)
                                                .foregroundStyle(GarageTheme.primaryText)
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(GarageTheme.mutedText)
                                        }
                                        .padding(.vertical, 12)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    Divider().overlay(GarageTheme.divider)
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .garageScreen()
            .navigationTitle("Movement guide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

#Preview {
    MovementGuideListView()
        .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
