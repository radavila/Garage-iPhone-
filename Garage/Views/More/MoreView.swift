import SwiftUI
import SwiftData

struct MoreView: View {
    @Query private var settingsRows: [UserSettings]
    @Query(sort: \Movement.sortOrder) private var movements: [Movement]
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var healthKit = HealthKitService.shared
    @ObservedObject private var cloudSync = CloudSyncService.shared
    @ObservedObject private var entitlements = EntitlementManager.shared

    private var activeMethodology: TrainingMethodology {
        settingsRows.first?.methodology ?? .default
    }

    private var activeFitness: FitnessLevel {
        settingsRows.first?.fitnessLevel ?? .default
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                GarageWordmark()
                    .frame(maxWidth: .infinity)

                GarageSectionHeader(title: "More", subtitle: "Settings & catalog")

                MembershipSection(entitlements: entitlements)

                methodologySection

                fitnessSection

                LimitationFlagsSection()

                LoggingSettingsView()

                TimerCueSettingsView()

                MovementGuideMoreSection()

                SetupAgainSection()

                GenerateWeekSection()

                CloudSyncView(sync: cloudSync)

                CoachImportView()

                AppleHealthView(
                    healthKit: healthKit,
                    syncEnabled: Binding(
                        get: { settingsRows.first?.appleHealthSyncEnabled ?? false },
                        set: { newValue in
                            let row: UserSettings
                            if let existing = settingsRows.first {
                                row = existing
                            } else {
                                row = UserSettings()
                                modelContext.insert(row)
                            }
                            row.appleHealthSyncEnabled = newValue
                            row.updatedAt = .now
                            try? modelContext.save()
                        }
                    )
                )

                catalogSummary
            }
            .garageScrollContent()
        }
        .scrollDismissesKeyboard(.interactively)
        .garageScreen()
    }

    private var methodologySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Training methodology")
                .font(.headline)
                .foregroundStyle(GarageTheme.primaryText)
            Text("Settings default for new seeds and Generate week. Today and Week can override one incomplete workout. Changing it does not rewrite past results.")
                .font(.footnote)
                .foregroundStyle(GarageTheme.secondaryText)

            ForEach(TrainingMethodology.allCases) { option in
                Button {
                    selectMethodology(option)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: activeMethodology == option ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(
                                activeMethodology == option
                                    ? GarageTheme.success
                                    : GarageTheme.mutedText
                            )
                            .font(.title3)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(option.label)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(GarageTheme.primaryText)
                            Text(option.designIntent)
                                .font(.caption)
                                .foregroundStyle(GarageTheme.secondaryText)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                activeMethodology == option
                                    ? GarageTheme.steelAccent.opacity(0.22)
                                    : GarageTheme.charcoalMid.opacity(0.55)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(
                                        activeMethodology == option
                                            ? GarageTheme.steelAccent.opacity(0.7)
                                            : GarageTheme.divider,
                                        lineWidth: 1
                                    )
                            )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.label)
                .accessibilityAddTraits(activeMethodology == option ? .isSelected : [])
            }
        }
    }

    private func selectMethodology(_ option: TrainingMethodology) {
        let row: UserSettings
        if let existing = settingsRows.first {
            row = existing
        } else {
            row = UserSettings()
            modelContext.insert(row)
        }
        row.methodology = option
        try? modelContext.save()
        try? WeekPlanSeeder.ensureCurrentWeek(context: modelContext)
    }

    private var fitnessSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Fitness level")
                .font(.headline)
                .foregroundStyle(GarageTheme.primaryText)
            Text("You choose this preference. Sweat Buddy does not test or infer a medical category. Changing it retunes today’s incomplete unstarted session. Other days wait for Generate week.")
                .font(.footnote)
                .foregroundStyle(GarageTheme.secondaryText)

            ForEach(FitnessLevel.allCases) { option in
                Button {
                    selectFitness(option)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: activeFitness == option ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(
                                activeFitness == option
                                    ? GarageTheme.success
                                    : GarageTheme.mutedText
                            )
                            .font(.title3)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(option.label)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(GarageTheme.primaryText)
                            Text(option.detail)
                                .font(.caption)
                                .foregroundStyle(GarageTheme.secondaryText)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                activeFitness == option
                                    ? GarageTheme.steelAccent.opacity(0.22)
                                    : GarageTheme.charcoalMid.opacity(0.55)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(
                                        activeFitness == option
                                            ? GarageTheme.steelAccent.opacity(0.7)
                                            : GarageTheme.divider,
                                        lineWidth: 1
                                    )
                            )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.label)
                .accessibilityAddTraits(activeFitness == option ? .isSelected : [])
            }
        }
    }

    private func selectFitness(_ option: FitnessLevel) {
        let row: UserSettings
        if let existing = settingsRows.first {
            row = existing
        } else {
            row = UserSettings()
            modelContext.insert(row)
        }
        row.fitnessLevel = option
        try? WorkoutRebuildService.setFitnessLevel(option, context: modelContext)
    }

    private var catalogSummary: some View {
        let byPattern = Dictionary(grouping: movements, by: \.pattern)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Movement catalog")
                .font(.headline)
                .foregroundStyle(GarageTheme.primaryText)
            Text("\(movements.count) seeded movements across patterns.")
                .font(.footnote)
                .foregroundStyle(GarageTheme.secondaryText)

            ForEach(MovementPattern.allCases) { pattern in
                HStack {
                    Text(pattern.label)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(GarageTheme.steelBright)
                    Spacer()
                    Text("\(byPattern[pattern.rawValue]?.count ?? 0)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(GarageTheme.secondaryText)
                }
                .padding(.vertical, 4)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(GarageTheme.divider, lineWidth: 1)
        )
    }
}

#Preview {
    MoreView()
        .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
