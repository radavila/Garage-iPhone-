import SwiftUI

/// One slot on Log results: performed movement, Adapted mark, last time, and set rows.
struct SlotLogCard: View {
    @Binding var slot: SlotLogDraft
    let hint: LastTimeHint?
    let effortScale: EffortScale
    /// Gym inventory for plate math on barbell slots.
    var plateProfile: GymInventoryProfile? = nil
    /// Guided view: the done check starts rest instead of only toggling. Receives the set id.
    var onToggleDone: ((String) -> Void)? = nil
    /// Guided view shows the movement and last time above the card, so it hides them here.
    var showsHeader = true
    /// Highlights the next open set in the guided checklist.
    var currentSetId: String? = nil

    private var unit: WeightUnit { WeightUnit.from(slot.loadUnit) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showsHeader {
                header
            } else if slot.sets.contains(where: { $0.kind == .reps }) {
                HStack {
                    Text("Sets")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    unitMenu
                }
            }

            if showsHeader, let hint {
                lastTimeRow(hint)
            }

            VStack(spacing: 6) {
                ForEach($slot.sets) { $entry in
                    SetRowView(
                        index: (slot.sets.firstIndex { $0.id == entry.id } ?? 0) + 1,
                        entry: $entry,
                        effortScale: effortScale,
                        plateProfile: plateProfile,
                        onToggleDone: onToggleDone.map { toggle in { toggle(entry.id) } },
                        onDelete: { delete(entry.id) }
                    )
                    .padding(.horizontal, currentSetId == nil ? 0 : 6)
                    .padding(.vertical, currentSetId == nil ? 0 : 2)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(GarageTheme.steelBright.opacity(entry.id == currentSetId ? 0.7 : 0), lineWidth: 1)
                    )
                }
            }

            actions

            TextField("Notes", text: $slot.notes)
                .font(.subheadline)
                .foregroundStyle(.white)
                .padding(10)
                .background(LogFieldBackground())
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(GarageTheme.charcoalMid.opacity(0.45))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(GarageTheme.divider, lineWidth: 1)
                )
        )
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(slot.position). \(slot.movementName)")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
                if slot.sets.contains(where: { $0.kind == .reps }) {
                    unitMenu
                }
                Text(slot.pattern.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(GarageTheme.mutedText)
            }
            HStack(spacing: 6) {
                Text(slot.plannedPrescription)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(GarageTheme.secondaryText)
                if let adapted = slot.adaptedLabel {
                    Text(adapted)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(GarageTheme.steelBright)
                }
            }
        }
    }

    private var unitMenu: some View {
        Menu {
            ForEach(WeightUnit.allCases) { option in
                Button(option.rawValue) { setUnit(option) }
            }
        } label: {
            Text(unit.rawValue)
                .font(.caption.weight(.semibold))
                .foregroundStyle(GarageTheme.steelBright)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().stroke(GarageTheme.divider, lineWidth: 1))
        }
        .accessibilityLabel("Load unit, \(unit.rawValue)")
    }

    private func lastTimeRow(_ hint: LastTimeHint) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(hint.line())
                    .font(.caption)
                    .foregroundStyle(GarageTheme.secondaryText)
                if hint.isEstimated {
                    Text("From notes")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(GarageTheme.mutedText)
                }
            }
            Spacer(minLength: 4)
            if !hint.sets.isEmpty {
                Button("Fill") { fill(from: hint) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GarageTheme.steelBright)
                    .accessibilityLabel("Fill from last time")
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 16) {
            Button {
                addSet()
            } label: {
                Label("Set", systemImage: "plus")
            }
            .accessibilityLabel("Add set")

            Button("Copy last set") { copyLastSet() }
                .disabled(slot.sets.isEmpty)

            Spacer()

            Button(allDone ? "Clear done" : "All done") { toggleAllDone() }
                .disabled(!slot.sets.contains(where: \.hasValue))
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(GarageTheme.steelBright)
        .buttonStyle(.plain)
    }

    private var allDone: Bool {
        !slot.sets.isEmpty && slot.sets.allSatisfy(\.isCompleted)
    }

    private func addSet() {
        if let last = slot.sets.last {
            var next = last.duplicated()
            next.reps = last.kind == .reps ? last.reps : nil
            slot.sets.append(next)
        } else {
            slot.sets.append(SetEntry(kind: .reps, loadUnit: slot.loadUnit))
        }
    }

    private func copyLastSet() {
        guard let last = slot.sets.last else { return }
        slot.sets.append(last.duplicated(completed: last.isCompleted))
    }

    private func delete(_ id: String) {
        slot.sets.removeAll { $0.id == id }
    }

    private func toggleAllDone() {
        let target = !allDone
        for index in slot.sets.indices where slot.sets[index].hasValue || !target {
            slot.sets[index].isCompleted = target
        }
    }

    private func fill(from hint: LastTimeHint) {
        slot.sets = hint.sets.map { $0.duplicated() }
        if let unit = hint.sets.first(where: { $0.loadValue != nil })?.loadUnit {
            slot.loadUnit = unit
        }
    }

    private func setUnit(_ option: WeightUnit) {
        slot.loadUnit = option.rawValue
        for index in slot.sets.indices {
            slot.sets[index].loadUnit = option.rawValue
        }
    }
}

struct LogFieldBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(GarageTheme.charcoalMid.opacity(0.8))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(GarageTheme.divider, lineWidth: 1)
            )
    }
}
