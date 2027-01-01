import SwiftUI
import SwiftData

/// Session-only “Equipment taken” (one slot) and “Busy gym” (whole gym) toggles. Never edits the gym.
struct TakenEquipmentSheet: View {
    enum Mode {
        case slot(AdaptedSlot)
        case busyGym
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \EquipmentCatalogItem.sortOrder) private var catalog: [EquipmentCatalogItem]
    @Query private var movements: [Movement]

    let mode: Mode
    let workout: Workout
    let gym: Gym
    var onApplied: (() -> Void)?

    @State private var taken: Set<String> = []
    @State private var loaded = false

    private var listedKeys: [String] {
        switch mode {
        case .slot(let slot):
            return SessionOverlay.slotEquipmentKeys(
                for: slot,
                movements: movements,
                gymKeys: gym.enabledEquipmentKeys
            )
        case .busyGym:
            let order = Dictionary(catalog.map { ($0.key, $0.sortOrder) }, uniquingKeysWith: { first, _ in first })
            return SessionOverlay.takeableKeys(gymKeys: gym.enabledEquipmentKeys)
                .sorted { (order[$0] ?? .max, $0) < (order[$1] ?? .max, $1) }
        }
    }

    private var title: String {
        switch mode {
        case .slot: return "Equipment taken"
        case .busyGym: return "Busy gym"
        }
    }

    private var explanation: String {
        switch mode {
        case .slot(let slot):
            if listedKeys.isEmpty {
                return "\(slot.renderedMovementName) needs only floor space, so there is nothing to mark taken. Use Busy gym for the full list."
            }
            return "\(slot.renderedMovementName) uses this gear. Mark what’s taken and the slot swaps within the \(slot.pattern) pattern."
        case .busyGym:
            return "Mark what’s taken right now. Every slot re-adapts within its pattern using only what’s free here, and no slot is dropped."
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 8) {
                        Image(systemName: "hand.raised")
                            .foregroundStyle(GarageTheme.steelBright)
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(GarageTheme.steelBright)
                    }

                    Text(explanation)
                        .font(.subheadline)
                        .foregroundStyle(GarageTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    if case .busyGym = mode {
                        presets
                    }

                    VStack(spacing: 0) {
                        ForEach(listedKeys, id: \.self) { key in
                            Toggle(isOn: binding(for: key)) {
                                Text(name(for: key))
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(GarageTheme.primaryText)
                            }
                            .tint(GarageTheme.steelAccent)
                            .padding(.vertical, 10)
                            .accessibilityLabel("\(name(for: key)) taken")

                            if key != listedKeys.last {
                                Divider().overlay(GarageTheme.divider)
                            }
                        }
                    }

                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle")
                            .foregroundStyle(GarageTheme.mutedText)
                        Text("Today’s session only. \(gym.name)’s equipment list does not change.")
                            .font(.footnote)
                            .foregroundStyle(GarageTheme.secondaryText)
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .garageScreen()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(GarageTheme.steelBright)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") { apply() }
                        .foregroundStyle(GarageTheme.steelBright)
                        .disabled(listedKeys.isEmpty)
                }
            }
            .toolbarBackground(GarageTheme.charcoal.opacity(0.95), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            guard !loaded else { return }
            taken = Set(workout.unavailableEquipmentKeys)
            loaded = true
        }
    }

    private var presets: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForEach(SessionOverlay.Preset.allCases) { preset in
                    Button {
                        taken = Set(SessionOverlay.keys(for: preset, gymKeys: gym.enabledEquipmentKeys))
                    } label: {
                        Text(preset.label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GarageTheme.steelBright)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(GarageTheme.charcoalMid.opacity(0.7))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(preset.detail)
                }
            }
            Text("Quiet corner keeps only floor space, dumbbells, kettlebells, bands, and mats. Cardio taken marks the rower, bike, and ski erg. Reset frees everything.")
                .font(.caption)
                .foregroundStyle(GarageTheme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func binding(for key: String) -> Binding<Bool> {
        Binding(
            get: { taken.contains(key) },
            set: { isTaken in
                if isTaken {
                    taken.insert(key)
                } else {
                    taken.remove(key)
                }
            }
        )
    }

    private func name(for key: String) -> String {
        catalog.first { $0.key == key }?.name ?? SessionOverlay.shortName(for: key).capitalized
    }

    private func apply() {
        try? BusyGymService.update(
            keys: listedKeys,
            taken: taken,
            on: workout,
            gym: gym,
            context: modelContext
        )
        onApplied?()
        dismiss()
    }
}

/// Today entry point for the Busy gym sheet, with a count of what is taken this session.
struct BusyGymButton: View {
    let takenCount: Int
    let swappedCount: Int
    var action: () -> Void

    private var summary: String {
        guard takenCount > 0 else { return "Something taken? Swap for this session only." }
        let slots = swappedCount == 1 ? "1 slot swapped" : "\(swappedCount) slots swapped"
        return "\(takenCount) taken · \(slots)"
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "hand.raised")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(GarageTheme.steelBright)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Busy gym")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(GarageTheme.primaryText)
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(GarageTheme.secondaryText)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GarageTheme.steelBright)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(GarageTheme.divider, lineWidth: 1)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(GarageTheme.charcoalMid.opacity(0.7))
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Busy gym, \(summary)")
        .accessibilityHint("Mark equipment taken for today’s session only.")
    }
}
