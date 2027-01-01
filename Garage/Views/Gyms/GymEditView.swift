import SwiftUI
import SwiftData

struct GymEditView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Bindable var gym: Gym
    @Query(sort: \EquipmentCatalogItem.sortOrder) private var catalog: [EquipmentCatalogItem]

    @State private var showDeleteConfirm = false
    @State private var draftValueText: [String: String] = [:]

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
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Gym name", text: $gym.name)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(GarageTheme.primaryText)

                        Text(gym.template?.label ?? "Custom inventory")
                            .font(.subheadline)
                            .foregroundStyle(GarageTheme.secondaryText)
                    }

                    actionButtons

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Inventory")
                            .font(.headline)
                            .foregroundStyle(GarageTheme.primaryText)
                        Text("Toggle gear, set quantity, and list the weights or heights this gym actually has. Programming uses those values when generating and adapting sessions.")
                            .font(.footnote)
                            .foregroundStyle(GarageTheme.secondaryText)

                        VStack(spacing: 0) {
                            ForEach(sortedEquipment, id: \.id) { row in
                                equipmentRow(row)
                                    .id(row.equipmentKey)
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
                .garageScrollContent()
            }
            .scrollDismissesKeyboard(.interactively)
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
                if let key = ScreenshotLaunch.focusEquipmentKey {
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    withAnimation(.easeInOut(duration: 0.25)) {
                        proxy.scrollTo(key, anchor: .top)
                    }
                }
            }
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

    private var actionButtons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                defaultButton
                activeButton
            }
            VStack(alignment: .leading, spacing: 10) {
                defaultButton
                activeButton
            }
        }
    }

    private var defaultButton: some View {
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
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(GarageTheme.controlBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var activeButton: some View {
        Button {
            try? GymFactory.setActiveGym(gym, context: modelContext)
        } label: {
            Label("Use on Today", systemImage: "location.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GarageTheme.steelBright)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(GarageTheme.divider, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func equipmentRow(_ row: GymEquipment) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(catalogNameByKey[row.equipmentKey] ?? row.equipmentKey)
                        .font(.body.weight(.medium))
                        .foregroundStyle(GarageTheme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    if let summary = row.attributeSummary, row.enabled {
                        Text(row.equipmentKey == EquipmentAttributeDefaults.barbellKey ? "Bars: \(summary)" : summary)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GarageTheme.steelBright)
                    } else if row.enabled, row.equipmentKey == EquipmentAttributeDefaults.barbellKey {
                        Text("Bar: \(defaultBarText) (default)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GarageTheme.steelBright)
                    } else {
                        Text(row.equipmentKey)
                            .font(.caption.monospaced())
                            .foregroundStyle(GarageTheme.mutedText)
                    }
                }
                Spacer(minLength: 8)
                Stepper(
                    "\(row.quantity)",
                    value: Binding(
                        get: { row.quantity },
                        set: { newValue in
                            row.quantity = max(0, newValue)
                            persist()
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
                            if newValue {
                                if row.quantity == 0 { row.quantity = 1 }
                                row.ensureDefaultAttributesIfNeeded()
                            }
                            persist()
                        }
                    )
                )
                .labelsHidden()
                .tint(GarageTheme.steelAccent)
            }

            if row.enabled, row.attributeKind != .none {
                attributeEditor(for: row)
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func attributeEditor(for row: GymEquipment) -> some View {
        let kind = row.attributeKind
        let units = EquipmentAttributeUnit.units(for: kind)
        let draftKey = row.id

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(EquipmentAttributeDefaults.editorTitle(for: row.equipmentKey))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GarageTheme.secondaryText)
                Spacer()
                if units.count > 1 {
                    Picker(
                        "Unit",
                        selection: Binding(
                            get: { row.attributeUnit },
                            set: { newValue in
                                row.attributeUnit = newValue
                                persist()
                            }
                        )
                    ) {
                        ForEach(units, id: \.self) { unit in
                            Text(unit.shortLabel).tag(unit)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 140)
                } else if let unit = units.first {
                    Text(unit.shortLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GarageTheme.mutedText)
                }
            }

            Text(EquipmentAttributeDefaults.emptyHint(for: row.equipmentKey))
                .font(.caption2)
                .foregroundStyle(GarageTheme.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            FlowChipWrap(values: row.attributeValues, unit: row.attributeUnit) { value in
                var next = row.attributeValues
                next.removeAll { abs($0 - value) < 0.001 }
                row.attributeValues = next
                persist()
            }

            HStack(spacing: 8) {
                TextField(
                    kind == .heightSet ? "Add height" : (row.equipmentKey == EquipmentAttributeDefaults.barbellKey ? "Add bar" : "Add weight"),
                    text: Binding(
                        get: { draftValueText[draftKey] ?? "" },
                        set: { draftValueText[draftKey] = $0 }
                    )
                )
                .keyboardType(.decimalPad)
                .padding(10)
                .background(fieldBackground)
                .foregroundStyle(GarageTheme.primaryText)

                Button("Add") {
                    addDraftValue(for: row)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GarageTheme.steelBright)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(GarageTheme.divider, lineWidth: 1)
                )
                .buttonStyle(.plain)
            }

            if row.attributeValues.isEmpty {
                Button("Fill typical set") {
                    let (unit, values) = EquipmentAttributeDefaults.suggestedValues(
                        for: row.equipmentKey,
                        plateUnit: PlateInventory.plateUnit(profile: gym.inventoryProfile)
                    )
                    row.attributeUnit = unit
                    row.attributeValues = values
                    persist()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(GarageTheme.steelBright)
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(GarageTheme.charcoalMid.opacity(0.55))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(GarageTheme.divider, lineWidth: 1)
                )
        )
    }

    private var defaultBarText: String {
        let unit = PlateInventory.plateUnit(profile: gym.inventoryProfile)
        return "\(EquipmentAttributeDefaults.formatValue(EquipmentAttributeDefaults.defaultBarWeight(unit: unit))) \(unit.shortLabel)"
    }

    private var fieldBackground: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(GarageTheme.charcoal.opacity(0.85))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(GarageTheme.controlBorder, lineWidth: 1)
            )
    }

    private func addDraftValue(for row: GymEquipment) {
        let raw = (draftValueText[row.id] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard let value = Double(raw), value > 0 else { return }
        var next = row.attributeValues
        if !next.contains(where: { abs($0 - value) < 0.001 }) {
            next.append(value)
        }
        row.attributeValues = next
        draftValueText[row.id] = ""
        persist()
    }

    private func persist() {
        gym.updatedAt = .now
        try? modelContext.save()
    }
}

/// Simple wrapping chip row without a third-party flow layout.
private struct FlowChipWrap: View {
    let values: [Double]
    let unit: EquipmentAttributeUnit
    let onRemove: (Double) -> Void

    var body: some View {
        FlexibleChipGrid(values: values) { value in
            Button {
                onRemove(value)
            } label: {
                HStack(spacing: 4) {
                    Text("\(EquipmentAttributeDefaults.formatValue(value)) \(unit.shortLabel)")
                        .font(.caption.weight(.semibold))
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                }
                .foregroundStyle(GarageTheme.primaryText)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule(style: .continuous)
                        .fill(GarageTheme.steelAccent.opacity(0.35))
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(EquipmentAttributeDefaults.formatValue(value)) \(unit.shortLabel)")
        }
    }
}

private struct FlexibleChipGrid<Item: View>: View {
    let values: [Double]
    @ViewBuilder let item: (Double) -> Item

    var body: some View {
        // Fixed adaptive grid keeps chips readable on narrow phones without horizontal overflow.
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 72), spacing: 8)],
            alignment: .leading,
            spacing: 8
        ) {
            ForEach(values, id: \.self) { value in
                item(value)
            }
        }
    }
}
