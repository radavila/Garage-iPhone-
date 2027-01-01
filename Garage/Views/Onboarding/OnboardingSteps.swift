import SwiftData
import SwiftUI

// MARK: - Step 1: Goal

struct OnboardingGoalStep: View {
    @Binding var selection: TrainingMethodology
    var showWelcome: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if showWelcome {
                GarageWordmark(size: 40)
                Text("A few quick questions, then your first week is ready.")
                    .font(.subheadline)
                    .foregroundStyle(GarageTheme.secondaryText)
            }
            OnboardingHeading(
                title: "What’s your main goal?",
                detail: "This sets your training methodology: how each week is shaped. You can change it any time in More."
            )
            ForEach(TrainingMethodology.allCases) { option in
                OnboardingOptionCard(
                    title: option.label,
                    detail: option.goalSummary,
                    isSelected: selection == option
                ) {
                    selection = option
                }
                .accessibilityIdentifier("goal-\(option.rawValue)")
            }
        }
    }
}

// MARK: - Step 2: Experience

struct OnboardingExperienceStep: View {
    @Binding var selection: FitnessLevel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            OnboardingHeading(
                title: "Where are you starting from?",
                detail: "Pick what feels right. This is your choice, not a test, and Sweat Buddy never assesses or diagnoses. It only changes sets, minutes, effort, and loads."
            )
            ForEach(FitnessLevel.allCases) { option in
                OnboardingOptionCard(
                    title: option.label,
                    detail: option.detail,
                    isSelected: selection == option
                ) {
                    selection = option
                }
                .accessibilityIdentifier("fitness-\(option.rawValue)")
            }
        }
    }
}

// MARK: - Step 3: Where you train

struct OnboardingGymStep: View {
    @Binding var choices: OnboardingChoices
    var existingGyms: [Gym]
    var onAddGymLocked: () -> Void = {}
    var canAddGym: Bool = true

    @Query(sort: \EquipmentCatalogItem.sortOrder) private var catalog: [EquipmentCatalogItem]
    @State private var showEquipment = ScreenshotLaunch.onboardingShowsEquipment

    private var creatingNewGym: Bool { choices.existingGymId == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            OnboardingHeading(
                title: "Where do you train?",
                detail: "Your gym’s equipment is a hard limit. Sweat Buddy only plans what this gym has and swaps anything it doesn’t, without dropping a slot."
            )
            HStack(spacing: 6) {
                Text("Swapped slots are marked Adapted on Today.")
                    .font(.caption)
                    .foregroundStyle(GarageTheme.secondaryText)
                GlossaryInfoButton(termKey: "adapted")
            }

            if !existingGyms.isEmpty {
                sectionLabel("Use a gym you already have")
                ForEach(existingGyms) { gym in
                    OnboardingOptionCard(
                        title: gym.name,
                        detail: "\(gym.enabledPieceCount) pieces of equipment",
                        isSelected: choices.existingGymId == gym.id
                    ) {
                        choices.existingGymId = gym.id
                    }
                }
                OnboardingOptionCard(
                    title: canAddGym ? "Add a new gym" : "Add a new gym  ·  Paid",
                    detail: canAddGym
                        ? "Name it and pick a starting template."
                        : "Extra gyms need Monthly or Sweat Buddy Lifetime.",
                    isSelected: creatingNewGym
                ) {
                    if canAddGym {
                        choices.existingGymId = nil
                    } else {
                        onAddGymLocked()
                    }
                }
            }

            if creatingNewGym {
                newGymFields
            }
        }
    }

    @ViewBuilder
    private var newGymFields: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Gym name")
            TextField(choices.template.label, text: $choices.gymName)
                .textInputAutocapitalization(.words)
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(GarageTheme.charcoalMid)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(GarageTheme.divider, lineWidth: 1)
                        )
                )
                .foregroundStyle(GarageTheme.primaryText)
                .accessibilityIdentifier("onboarding-gym-name")
        }

        sectionLabel("Starting template")
        ForEach(GymTemplateKey.allCases) { template in
            OnboardingOptionCard(
                title: template.label,
                detail: "\(template.equipmentKeys.count) pieces · \(templateHint(template))",
                isSelected: choices.template == template
            ) {
                choices.selectTemplate(template)
            }
            .accessibilityIdentifier("template-\(template.rawValue)")
        }

        Button {
            withAnimation(.easeInOut(duration: 0.2)) { showEquipment.toggle() }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Check equipment (optional)")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(GarageTheme.primaryText)
                    Text("\(choices.equipmentKeys.count) of \(catalog.count) selected. Edit details later in Gyms.")
                        .font(.caption)
                        .foregroundStyle(GarageTheme.secondaryText)
                }
                Spacer()
                Image(systemName: showEquipment ? "chevron.up" : "chevron.down")
                    .foregroundStyle(GarageTheme.steelBright)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(GarageTheme.divider, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("onboarding-equipment-toggle")

        if showEquipment {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                ForEach(catalog) { item in
                    equipmentChip(item)
                }
            }
        }
    }

    private func equipmentChip(_ item: EquipmentCatalogItem) -> some View {
        let isOn = choices.equipmentKeys.contains(item.key)
        return Button {
            if isOn {
                choices.equipmentKeys.remove(item.key)
            } else {
                choices.equipmentKeys.insert(item.key)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isOn ? GarageTheme.success : GarageTheme.mutedText)
                Text(item.name)
                    .font(.footnote.weight(isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? .white : GarageTheme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isOn ? GarageTheme.steelAccent.opacity(0.22) : GarageTheme.charcoalMid.opacity(0.55))
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func templateHint(_ template: GymTemplateKey) -> String {
        switch template {
        case .fullGarageGym: return "barbell, rack, rower, bike"
        case .commercialGym: return "barbell, machines, cardio"
        case .functionalFitnessBox: return "barbell, rings, rope, GHD"
        case .hotelGym: return "dumbbells, cable, treadmill"
        case .bodyweightOnly: return "floor space and a pull-up bar"
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(GarageTheme.mutedText)
            .textCase(.uppercase)
    }
}

// MARK: - Step 4: Schedule

struct OnboardingScheduleStep: View {
    @Binding var choices: OnboardingChoices
    var isRerun: Bool

    private static let dayNames = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            OnboardingHeading(
                title: "How often can you train?",
                detail: "Pick days per week. Rest days are planned recovery, not missed days."
            )

            HStack(spacing: 8) {
                ForEach(Array(TrainingDaySchedule.allowedDays), id: \.self) { count in
                    let selected = choices.trainingDaysPerWeek == count
                    Button {
                        choices.trainingDaysPerWeek = count
                    } label: {
                        Text("\(count)")
                            .font(.title3.weight(.bold).monospacedDigit())
                            .foregroundStyle(selected ? .white : GarageTheme.secondaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(selected ? GarageTheme.steelAccent : GarageTheme.charcoalMid.opacity(0.55))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(selected ? GarageTheme.steelBright.opacity(0.6) : GarageTheme.divider, lineWidth: 1)
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(count) days per week")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("days-\(count)")
                }
            }

            Text("Training on \(trainingDaysLabel). \(planPreview)")
                .font(.footnote)
                .foregroundStyle(GarageTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            Text("Usual session length")
                .font(.headline)
                .foregroundStyle(GarageTheme.primaryText)
                .padding(.top, 8)

            ForEach(TimeBias.allCases) { bias in
                OnboardingOptionCard(
                    title: bias.sessionLengthLabel,
                    detail: bias.sessionLengthDetail,
                    isSelected: choices.timeBias == bias
                ) {
                    choices.timeBias = bias
                }
                .accessibilityIdentifier("length-\(bias.rawValue)")
            }

            Text(isRerun
                 ? "Updating refreshes this week’s incomplete days. Completed sessions, results, and gyms stay."
                 : "Sweat Buddy builds this week from your goal, level, and gym, then opens Today.")
                .font(.caption)
                .foregroundStyle(GarageTheme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var trainingDaysLabel: String {
        TrainingDaySchedule.trainingOffsets(daysPerWeek: choices.trainingDaysPerWeek)
            .map { Self.dayNames[$0] }
            .joined(separator: " · ")
    }

    private var planPreview: String {
        let titles = WeekPlanGenerator.scheduledDayTitles(
            methodology: choices.methodology,
            trainingDaysPerWeek: choices.trainingDaysPerWeek
        ).filter { $0 != "Rest" }
        return "\(choices.methodology.label) week: \(titles.joined(separator: ", "))."
    }
}

// MARK: - Step 5: Limitation flags

struct OnboardingFlagsStep: View {
    @Binding var selection: Set<LimitationFlag>
    @ObservedObject private var entitlements = EntitlementManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !LimitationAccess.isEnabled {
                Text("Limitation flags are part of Monthly and Sweat Buddy Lifetime. You can skip this step; the rest of setup stays free.")
                    .font(.footnote)
                    .foregroundStyle(GarageTheme.secondaryText)
            }
            LimitationFlagsEditor(
                selection: $selection,
                locked: !LimitationAccess.isEnabled,
                onLockedTap: { _ = entitlements.request(.limitationFlags) }
            )
        }
    }
}

// MARK: - Shared pieces

struct OnboardingHeading: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(GarageTheme.display(28, weight: .heavy))
                .foregroundStyle(GarageTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(GarageTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct OnboardingOptionCard: View {
    let title: String
    let detail: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? GarageTheme.success : GarageTheme.mutedText)
                    .font(.title3)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(GarageTheme.primaryText)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(GarageTheme.secondaryText)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? GarageTheme.steelAccent.opacity(0.22) : GarageTheme.charcoalMid.opacity(0.55))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isSelected ? GarageTheme.steelAccent.opacity(0.7) : GarageTheme.divider, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension ScreenshotLaunch {
    /// `-GarageOnboardingEquipment` opens the optional equipment check on the gym step.
    static var onboardingShowsEquipment: Bool {
        ProcessInfo.processInfo.arguments.contains("-GarageOnboardingEquipment")
    }
}
