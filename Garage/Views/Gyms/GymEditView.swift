import SwiftUI
import SwiftData

struct GymEditView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Bindable var gym: Gym
    @Query(sort: \EquipmentCatalogItem.sortOrder) private var catalog: [EquipmentCatalogItem]

    @State private var showDeleteConfirm = false

    private var catalogNameByKey: [String: String] {
        Dictionary(uniqueKeysWithValues: catalog.map { ($0.key, $0.name) })
    }

    private var sortedEquipment: [GymEquipment] {
        gym.equipment.sorted { lhs, rhs in
            let left = catalogNameByKey[lhs.equipmentKey] ?? lhs.equipmentKey
            let right = catalogNameByKey[rhs.equipmentKey] ?? rhs.equipmentKey
            if lhs.enabled != rhs.enabled { return lhs.enabled && !rhs.enabled }
            return left.localizedCaseInsensitiveCompare(right) == .orderedAscending
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Gym name", text: $gym.name)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)

                    Text(gym.template?.label ?? "Custom inventory")
                        .font(.subheadline)
                        .foregroundStyle(GarageTheme.secondaryText)
                }

                HStack(spacing: 12) {
                    Button {
                        try? GymFactory.setDefaultGym(gym, context: modelContext)
                    } label: {
                        Label(
                            gym.isDefault ? "Default gym" : "Set as default",
                            systemImage: gym.isDefault ? "checkmark.seal.fill" : "seal"
                        )
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(gym.isDefault ? GarageTheme.steelBright : .white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(GarageTheme.divider, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    Button {
                        try? GymFactory.setActiveGym(gym, context: modelContext)
                    } label: {
                        Label("Use on Today", systemImage: "location.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(GarageTheme.steelBright)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(GarageTheme.divider, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Inventory")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("Toggle equipment item by item. Disabled pieces are unavailable for adaptation.")
                        .font(.footnote)
                        .foregroundStyle(GarageTheme.secondaryText)

                    VStack(spacing: 0) {
                        ForEach(sortedEquipment, id: \.id) { row in
                            equipmentRow(row)
                            if row.id != sortedEquipment.last?.id {
                                Divider().overlay(GarageTheme.divider)
                            }
                        }
                    }
                }

                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Text("Delete gym")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.red.opacity(0.9))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.red.opacity(0.35), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 40)
        }
        .garageScreen()
        .navigationTitle("Edit gym")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(GarageTheme.charcoal.opacity(0.95), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .task {
            GymFactory.ensureFullCatalogCoverage(
                gym: gym,
                catalogKeys: catalog.map(\.key),
                context: modelContext
            )
            try? modelContext.save()
        }
        .onChange(of: gym.name) { _, _ in
            gym.updatedAt = .now
            try? modelContext.save()
        }
        .confirmationDialog(
            "Delete \(gym.name)?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete gym", role: .destructive) {
                try? GymFactory.deleteGym(gym, context: modelContext)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func equipmentRow(_ row: GymEquipment) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(catalogNameByKey[row.equipmentKey] ?? row.equipmentKey)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.white)
                Text(row.equipmentKey)
                    .font(.caption.monospaced())
                    .foregroundStyle(GarageTheme.mutedText)
            }
            Spacer()
            Stepper(
                "\(row.quantity)",
                value: Binding(
                    get: { row.quantity },
                    set: { newValue in
                        row.quantity = max(0, newValue)
                        gym.updatedAt = .now
                        try? modelContext.save()
                    }
                ),
                in: 0...99
            )
            .labelsHidden()
            .opacity(row.enabled ? 1 : 0.35)

            Toggle(
                "",
                isOn: Binding(
                    get: { row.enabled },
                    set: { newValue in
                        row.enabled = newValue
                        if newValue && row.quantity == 0 { row.quantity = 1 }
                        gym.updatedAt = .now
                        try? modelContext.save()
                    }
                )
            )
            .labelsHidden()
            .tint(GarageTheme.steelAccent)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}
