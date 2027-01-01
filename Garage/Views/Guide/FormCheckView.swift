import SwiftData
import SwiftUI

/// Sheet opened from Today and from the guided session. Not a tab.
struct FormCheckSheet: View {
    var initialMovementKey: String? = nil
    var sessionMovementKeys: [String] = []

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Movement.sortOrder) private var movements: [Movement]
    @Query private var settings: [UserSettings]
    @Query private var gyms: [Gym]

    private var activeGym: Gym? {
        if let id = settings.first?.activeGymId, let match = gyms.first(where: { $0.id == id }) {
            return match
        }
        return gyms.first(where: \.isDefault) ?? gyms.first
    }

    var body: some View {
        NavigationStack {
            FormCheckView(
                initialMovementKey: initialMovementKey,
                sessionMovementKeys: sessionMovementKeys,
                movements: movements,
                context: MovementGuideContext(movements: movements, gym: activeGym)
            )
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// One coaching cue on the orange card, then the fault, fix, and gym-checked options.
struct FormCheckView: View {
    var initialMovementKey: String? = nil
    var sessionMovementKeys: [String] = []
    var movements: [Movement]
    var context: MovementGuideContext
    var catalog: MovementGuideCatalog = .shared

    @State private var selectedKey: String = ""
    @State private var cueIndex = 0

    private var catalogKeys: [String] { movements.map(\.key) }

    private var selectedMovement: Movement? {
        movements.first { $0.key == selectedKey }
    }

    private var guide: MovementGuide? { catalog.guide(for: selectedKey) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("FORM CHECK")
                    .font(GarageTheme.display(30, weight: .heavy))
                    .foregroundStyle(GarageTheme.primaryText)
                    .tracking(0.4)

                Text("One cue at a time. Options are checked against \(context.gymName ?? "the active gym") and never change today’s slot.")
                    .font(GarageTheme.body(14))
                    .foregroundStyle(GarageTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                movementPicker

                if let guide, let cue = FormCheckRules.cue(at: cueIndex, cues: guide.cues) {
                    cueCard(cue, count: guide.cues.count)
                    GarageGhostButton(title: "Another cue") {
                        cueIndex = FormCheckRules.nextCueIndex(cueIndex, count: guide.cues.count)
                    }
                    .accessibilityIdentifier("form-check-another-cue")
                    .accessibilityHint("Shows the next coaching cue for this movement.")

                    faultsSection(guide.faults)
                    optionsSection(title: "Easier", options: guide.easier)
                    optionsSection(title: "Harder", options: guide.harder)
                } else {
                    GarageEmptyState(
                        title: "No guide yet",
                        message: "This movement has no guide entry.",
                        systemImage: "book.closed"
                    )
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .garageScreen()
        .navigationTitle("Form check")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("form-check")
        .onAppear(perform: selectInitial)
        .onChange(of: catalogKeys) { _, _ in
            if selectedKey.isEmpty { selectInitial() }
        }
        .onChange(of: selectedKey) { _, _ in
            cueIndex = 0
        }
    }

    private var movementPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("MOVEMENT")
                .font(GarageTheme.eyebrow(11))
                .tracking(1.3)
                .foregroundStyle(GarageTheme.mutedText)

            if !sessionMovementKeys.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(sessionMovementKeys, id: \.self) { key in
                            if let movement = movements.first(where: { $0.key == key }) {
                                movementChip(movement)
                            }
                        }
                    }
                }
            }

            Menu {
                ForEach(MovementPattern.allCases) { pattern in
                    let rows = movements.filter { $0.movementPattern == pattern }
                    if !rows.isEmpty {
                        Section(pattern.label.capitalized) {
                            ForEach(rows, id: \.key) { movement in
                                Button(movement.name) { selectedKey = movement.key }
                            }
                        }
                    }
                }
            } label: {
                HStack {
                    Text(selectedMovement?.name ?? "Pick a movement")
                        .font(GarageTheme.body(15, weight: .semibold))
                        .foregroundStyle(GarageTheme.primaryText)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GarageTheme.mutedText)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: GarageTheme.buttonRadius, style: .continuous)
                        .stroke(GarageTheme.controlBorder, lineWidth: 1)
                )
            }
            .accessibilityIdentifier("form-check-movement")
            .accessibilityLabel("Movement, \(selectedMovement?.name ?? "none")")
        }
    }

    private func movementChip(_ movement: Movement) -> some View {
        let selected = movement.key == selectedKey
        return Button {
            selectedKey = movement.key
        } label: {
            Text(movement.name)
                .font(GarageTheme.body(13, weight: .heavy))
                .foregroundStyle(selected ? .white : GarageTheme.primaryText)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Capsule().fill(selected ? GarageTheme.accent : Color.clear)
                )
                .overlay(
                    Capsule().stroke(selected ? Color.clear : GarageTheme.controlBorder, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func cueCard(_ cue: String, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("CUE \(FormCheckRules.cueLabel(index: cueIndex, count: count).uppercased())")
                .font(GarageTheme.display(16, weight: .heavy))
                .foregroundStyle(.white.opacity(0.9))
                .tracking(0.8)
            Text(cue.uppercased())
                .font(GarageTheme.display(28, weight: .heavy))
                .foregroundStyle(.white)
                .tracking(0.3)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("form-check-cue")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: GarageTheme.cardRadius, style: .continuous)
                .fill(GarageTheme.accent)
        )
    }

    private func faultsSection(_ faults: [MovementGuideFault]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text((faults.count == 1 ? "Common fault" : "Common faults").uppercased())
                .font(GarageTheme.display(20, weight: .bold))
                .foregroundStyle(GarageTheme.primaryText)
            ForEach(faults, id: \.self) { fault in
                VStack(alignment: .leading, spacing: 4) {
                    Text(fault.fault)
                        .font(GarageTheme.body(15, weight: .semibold))
                        .foregroundStyle(GarageTheme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Fix: \(fault.fix)")
                        .font(GarageTheme.body(14))
                        .foregroundStyle(GarageTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .garageCard()
            }
        }
    }

    @ViewBuilder
    private func optionsSection(title: String, options: [MovementGuideOption]) -> some View {
        let resolved = GuideOptionResolver.resolve(options, movements: context.movements, inventory: context.inventory)
        if !resolved.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title.uppercased())
                    .font(GarageTheme.display(20, weight: .bold))
                    .foregroundStyle(GarageTheme.primaryText)
                ForEach(resolved) { option in
                    optionRow(option)
                }
            }
        }
    }

    private func optionRow(_ option: ResolvedGuideOption) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: option.isAvailable ? "checkmark.circle.fill" : "minus.circle")
                .foregroundStyle(option.isAvailable ? GarageTheme.success : GarageTheme.mutedText)
            VStack(alignment: .leading, spacing: 2) {
                Text(option.title)
                    .font(GarageTheme.body(14, weight: .medium))
                    .foregroundStyle(GarageTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(option.availabilityLabel())
                    .font(.caption)
                    .foregroundStyle(option.isAvailable ? GarageTheme.success : GarageTheme.mutedText)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .garageCard(radius: 10)
        .accessibilityElement(children: .combine)
    }

    private func selectInitial() {
        guard selectedKey.isEmpty else { return }
        selectedKey = FormCheckRules.initialMovementKey(
            preferred: initialMovementKey,
            sessionKeys: sessionMovementKeys,
            catalogKeys: catalogKeys
        ) ?? ""
    }
}

extension ScreenshotLaunch {
    /// `-GarageFormCheck back_squat` opens Form Check on that movement.
    static var formCheckMovementKey: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-GarageFormCheck") else { return nil }
        if args.indices.contains(idx + 1), !args[idx + 1].hasPrefix("-") {
            return args[idx + 1]
        }
        return ""
    }
}
