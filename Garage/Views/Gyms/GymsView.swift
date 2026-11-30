import SwiftUI
import SwiftData

struct GymsView: View {
    @Query(sort: \EquipmentCatalogItem.sortOrder) private var equipment: [EquipmentCatalogItem]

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

                GarageEmptyState(
                    title: "No gyms yet",
                    message: "Multi-gym profiles and the adaptation engine arrive after Week + Log. Equipment catalog (\(equipment.count) items) is seeded and ready.",
                    systemImage: "dumbbell.fill"
                )

                if !equipment.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Equipment catalog")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text("Stable keys for future gym inventories and movement tags.")
                            .font(.footnote)
                            .foregroundStyle(GarageTheme.secondaryText)

                        ForEach(equipment) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.white)
                                    Text(item.key)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(GarageTheme.mutedText)
                                }
                                Spacer()
                                Text(item.category.replacingOccurrences(of: "_", with: " "))
                                    .font(.caption)
                                    .foregroundStyle(GarageTheme.steel)
                            }
                            .padding(.vertical, 8)
                            if item.key != equipment.last?.key {
                                Divider().overlay(GarageTheme.divider)
                            }
                        }
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(GarageTheme.divider, lineWidth: 1)
                    )
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .garageScreen()
    }
}

#Preview {
    GymsView()
        .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
