import SwiftUI

/// Gym-aware inputs shared by every guide screen.
struct MovementGuideContext {
    var movements: [String: GuideMovementInfo]
    var inventory: Set<String>
    var gymName: String?

    init(movements: [Movement], gym: Gym?) {
        self.movements = Dictionary(
            movements.map { ($0.key, GuideMovementInfo(movement: $0)) },
            uniquingKeysWith: { first, _ in first }
        )
        inventory = gym?.inventoryProfile.enabledKeys ?? []
        gymName = gym?.name
    }
}

/// Sheet opened from the Today slot row menu.
struct MovementGuideSheet: View {
    let movementKey: String
    let context: MovementGuideContext
    var adaptationNote: String?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            MovementGuideDetailView(
                movementKey: movementKey,
                context: context,
                adaptationNote: adaptationNote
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

struct MovementGuideDetailView: View {
    let movementKey: String
    let context: MovementGuideContext
    var adaptationNote: String?
    var catalog: MovementGuideCatalog = .shared

    private var movement: GuideMovementInfo? { context.movements[movementKey] }
    private var guide: MovementGuide? { catalog.guide(for: movementKey) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if let guide {
                    header(guide)
                    if let adaptationNote {
                        adaptedCallout(adaptationNote)
                    }
                    Text(guide.summary)
                        .font(.body)
                        .foregroundStyle(GarageTheme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    cuesSection(guide.cues)
                    faultsSection(guide.faults)
                    optionsSection(title: "Easier", options: guide.easier)
                    optionsSection(title: "Harder", options: guide.harder)
                    Text("Options are for reference and never change today’s slot.")
                        .font(.caption)
                        .foregroundStyle(GarageTheme.mutedText)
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
        .navigationTitle(movement?.name ?? "Movement guide")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func header(_ guide: MovementGuide) -> some View {
        HStack(alignment: .center, spacing: 16) {
            PatternArtView(pattern: guide.artPattern, size: 88)
            VStack(alignment: .leading, spacing: 6) {
                Text(movement?.name ?? guide.key)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(GarageTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(guide.artPattern.label.uppercased())
                    .font(.caption.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(GarageTheme.steelBright)
                if let gymName = context.gymName {
                    Label(gymName, systemImage: "mappin.and.ellipse")
                        .font(.caption)
                        .foregroundStyle(GarageTheme.secondaryText)
                }
            }
        }
    }

    private func adaptedCallout(_ note: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Why it was adapted")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GarageTheme.primaryText)
            Text(note)
                .font(.subheadline)
                .foregroundStyle(GarageTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(GarageTheme.steelAccent.opacity(0.22))
        )
    }

    private func cuesSection(_ cues: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Cues")
            ForEach(Array(cues.enumerated()), id: \.offset) { index, cue in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(index + 1)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(GarageTheme.steelBright)
                        .frame(width: 18, alignment: .leading)
                    Text(cue)
                        .font(.subheadline)
                        .foregroundStyle(GarageTheme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func faultsSection(_ faults: [MovementGuideFault]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(faults.count == 1 ? "Common fault" : "Common faults")
            ForEach(faults, id: \.self) { fault in
                VStack(alignment: .leading, spacing: 4) {
                    Text(fault.fault)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(GarageTheme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Fix: \(fault.fix)")
                        .font(.subheadline)
                        .foregroundStyle(GarageTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private func optionsSection(title: String, options: [MovementGuideOption]) -> some View {
        let resolved = GuideOptionResolver.resolve(options, movements: context.movements, inventory: context.inventory)
        if !resolved.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                sectionTitle(title)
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
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(GarageTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(option.availabilityLabel())
                    .font(.caption)
                    .foregroundStyle(option.isAvailable ? GarageTheme.success : GarageTheme.mutedText)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(GarageTheme.charcoalMid.opacity(0.6))
        )
        .accessibilityElement(children: .combine)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(GarageTheme.primaryText)
    }
}
