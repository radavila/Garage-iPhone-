import SwiftUI

/// One set: load stepper and reps (or time / distance), optional effort chip, and a done check.
/// Swipe left to reveal Delete.
struct SetRowView: View {
    let index: Int
    @Binding var entry: SetEntry
    let effortScale: EffortScale
    /// Active gym inventory for barbell slots; shows plates per side under the load. Nil for other slots.
    var plateProfile: GymInventoryProfile?
    /// Replaces the plain done toggle (the guided view starts rest when a set is marked done).
    var onToggleDone: (() -> Void)?
    var onDelete: () -> Void

    @State private var loadText: String
    @State private var repsText: String
    @State private var durationText: String
    @State private var distanceText: String
    @State private var offset: CGFloat = 0

    private let revealWidth: CGFloat = 76

    init(
        index: Int,
        entry: Binding<SetEntry>,
        effortScale: EffortScale,
        plateProfile: GymInventoryProfile? = nil,
        onToggleDone: (() -> Void)? = nil,
        onDelete: @escaping () -> Void
    ) {
        self.index = index
        self._entry = entry
        self.effortScale = effortScale
        self.plateProfile = plateProfile
        self.onToggleDone = onToggleDone
        self.onDelete = onDelete
        let value = entry.wrappedValue
        _loadText = State(initialValue: value.loadValue.map(SetNumberFormat.number) ?? "")
        _repsText = State(initialValue: value.reps.map(String.init) ?? "")
        _durationText = State(initialValue: value.durationSeconds.map(SetNumberFormat.clock) ?? "")
        _distanceText = State(initialValue: value.distanceMeters.map(SetNumberFormat.number) ?? "")
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            Button(role: .destructive, action: onDelete) {
                Label("Delete", systemImage: "trash")
                    .labelStyle(.iconOnly)
                    .frame(width: revealWidth - 8, height: 40)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.red.opacity(0.8)))
                    .foregroundStyle(GarageTheme.primaryText)
            }
            .opacity(offset < 0 ? 1 : 0)
            .accessibilityHidden(offset == 0)

            VStack(alignment: .leading, spacing: 2) {
                rowContent
                if let plateInventory, let load = entry.loadValue {
                    PlateMathHintView(load: load, inventory: plateInventory) { total in
                        entry.loadValue = total
                    }
                    .padding(.leading, 24)
                }
            }
            .background(GarageTheme.charcoal.opacity(0.001))
            .offset(x: offset)
            .gesture(swipe)
        }
        .onChange(of: entry.loadValue) { _, newValue in
            guard Double(loadText) != newValue else { return }
            loadText = newValue.map(SetNumberFormat.number) ?? ""
        }
        .contextMenu {
            Button(role: .destructive, action: onDelete) {
                Label("Delete set", systemImage: "trash")
            }
        }
        .accessibilityAction(named: "Delete set", onDelete)
    }

    private var rowContent: some View {
        HStack(spacing: 8) {
            Text("\(index)")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(GarageTheme.mutedText)
                .frame(width: 16)

            switch entry.kind {
            case .reps:
                loadStepper
                numberField("reps", text: $repsText, width: 52, keyboard: .numberPad) { text in
                    entry.reps = Int(text)
                }
                .accessibilityLabel("Set \(index) reps")
            case .time:
                numberField("m:ss", text: $durationText, width: 84, keyboard: .numbersAndPunctuation) { text in
                    entry.durationSeconds = Self.parseDuration(text)
                }
                .accessibilityLabel("Set \(index) time")
                Spacer(minLength: 0)
            case .distance:
                numberField("m", text: $distanceText, width: 72, keyboard: .decimalPad) { text in
                    entry.distanceMeters = Double(text).flatMap { $0 > 0 ? $0 : nil }
                }
                .accessibilityLabel("Set \(index) distance in meters")
                numberField("time", text: $durationText, width: 72, keyboard: .numbersAndPunctuation) { text in
                    entry.durationSeconds = Self.parseDuration(text)
                }
                .accessibilityLabel("Set \(index) time")
                Spacer(minLength: 0)
            }

            if effortScale != .off {
                effortChip
            }

            Button {
                if let onToggleDone {
                    onToggleDone()
                } else {
                    entry.isCompleted.toggle()
                }
            } label: {
                Image(systemName: entry.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(entry.isCompleted ? GarageTheme.success : GarageTheme.mutedText)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(entry.isCompleted ? "Set \(index) done" : "Mark set \(index) done")
        }
        .padding(.vertical, 2)
    }

    private var plateInventory: PlateInventory? {
        guard entry.kind == .reps, let plateProfile else { return nil }
        return PlateInventory.from(profile: plateProfile, unit: entry.weightUnit)
    }

    private var loadStepper: some View {
        HStack(spacing: 2) {
            stepButton("minus") { stepLoad(by: -entry.weightUnit.step) }
                .accessibilityLabel("Decrease load")
            numberField(entry.loadUnit, text: $loadText, width: 58, keyboard: .decimalPad) { text in
                entry.loadValue = Double(text).flatMap { $0 > 0 ? $0 : nil }
            }
            .accessibilityLabel("Set \(index) load in \(entry.loadUnit)")
            stepButton("plus") { stepLoad(by: entry.weightUnit.step) }
                .accessibilityLabel("Increase load")
        }
    }

    private var effortChip: some View {
        Menu {
            ForEach(effortScale.options) { option in
                Button(option.label) { entry.rpe = option.rpe }
            }
            if entry.rpe != nil {
                Button("Clear", role: .destructive) { entry.rpe = nil }
            }
        } label: {
            Text(entry.rpe.map { effortScale.label(forRPE: $0) } ?? effortPlaceholder)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(entry.rpe == nil ? GarageTheme.mutedText : GarageTheme.background)
                .frame(width: 52)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(entry.rpe == nil ? Color.clear : GarageTheme.primaryText)
                        .overlay(Capsule().stroke(entry.rpe == nil ? GarageTheme.controlBorder : Color.clear, lineWidth: 1))
                )
        }
        .accessibilityLabel("Set \(index) effort")
    }

    private var effortPlaceholder: String {
        effortScale == .rir ? "RIR" : "RPE"
    }

    private func stepButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.caption.weight(.bold))
                .frame(width: 24, height: 30)
                .foregroundStyle(GarageTheme.steelBright)
        }
        .buttonStyle(.plain)
    }

    private func numberField(
        _ placeholder: String,
        text: Binding<String>,
        width: CGFloat,
        keyboard: UIKeyboardType,
        onCommit: @escaping (String) -> Void
    ) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(keyboard)
            .multilineTextAlignment(.center)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(GarageTheme.primaryText)
            .frame(width: width)
            .padding(.vertical, 7)
            .background(LogFieldBackground())
            .onChange(of: text.wrappedValue) { _, newValue in
                onCommit(newValue.trimmingCharacters(in: .whitespaces))
            }
    }

    private func stepLoad(by delta: Double) {
        let next = max(0, (entry.loadValue ?? 0) + delta)
        entry.loadValue = next > 0 ? next : nil
        loadText = entry.loadValue.map(SetNumberFormat.number) ?? ""
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onChanged { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                offset = min(0, max(-revealWidth, value.translation.width + (offset < 0 ? -revealWidth : 0)))
            }
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                withAnimation(.easeOut(duration: 0.18)) {
                    offset = value.translation.width < -revealWidth / 2 ? -revealWidth : 0
                }
            }
    }

    /// `3:42`, `1:02:03`, or plain seconds.
    static func parseDuration(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        if let seconds = Int(trimmed) { return seconds > 0 ? seconds : nil }
        let parts = trimmed.split(separator: ":").map { Int($0) }
        guard parts.count >= 2, parts.count <= 3, !parts.contains(where: { $0 == nil }) else { return nil }
        let values = parts.compactMap { $0 }
        let seconds = values.reduce(0) { $0 * 60 + $1 }
        return seconds > 0 ? seconds : nil
    }
}
