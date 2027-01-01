import Foundation
import SwiftData

/// Answers from the four first-run setup steps.
struct OnboardingChoices: Equatable {
    var methodology: TrainingMethodology = .default
    var fitnessLevel: FitnessLevel = .default
    var gymName: String = ""
    var template: GymTemplateKey = .fullGarageGym
    /// Enabled equipment for a new gym. Starts as the template's list; the optional equipment check edits it.
    var equipmentKeys: Set<String> = Set(GymTemplateKey.fullGarageGym.equipmentKeys)
    /// Run setup again only: reuse this gym instead of creating one.
    var existingGymId: String? = nil
    var trainingDaysPerWeek: Int = 3
    var timeBias: TimeBias = .planned
    var limitationFlags: Set<LimitationFlag> = []

    mutating func selectTemplate(_ template: GymTemplateKey) {
        self.template = template
        equipmentKeys = Set(template.equipmentKeys)
    }

    var resolvedGymName: String {
        let trimmed = gymName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? template.label : trimmed
    }
}

/// First-run setup: who sees it, Skip, and Finish. Shared rule with Android `OnboardingRepository`.
enum OnboardingService {
    static func hasCompletedOnboarding(context: ModelContext) throws -> Bool {
        try WorkoutPlanWriter.fetchSettings(context: context).hasCompletedOnboarding
    }

    /// Users upgrading from a build without onboarding already have gyms, a week, or results
    /// (older builds seeded gyms and a week on first launch), so they never see setup.
    @discardableResult
    static func markExistingUsersComplete(context: ModelContext, now: Date = .now) throws -> Bool {
        let settings = try WorkoutPlanWriter.fetchSettings(context: context)
        guard !settings.hasCompletedOnboarding else { return false }
        let hasData = try context.fetchCount(FetchDescriptor<Gym>()) > 0
            || context.fetchCount(FetchDescriptor<SessionResult>()) > 0
            || context.fetchCount(FetchDescriptor<Workout>()) > 0
        guard hasData else { return false }
        settings.onboardingCompletedAt = now
        try context.save()
        return true
    }

    /// Skip keeps the pre-onboarding behavior: sample gyms and the General conditioning week.
    static func skip(context: ModelContext) throws {
        let settings = try WorkoutPlanWriter.fetchSettings(context: context)
        settings.onboardingCompletedAt = .now
        try GymSeedData.seedSampleGymsIfEmpty(context: context)
        try context.save()
        try WeekPlanSeeder.ensureCurrentWeek(context: context)
    }

    /// Saves the answers, creates (or reuses) the gym and makes it active, then generates the week.
    @discardableResult
    static func finish(_ choices: OnboardingChoices, context: ModelContext) throws -> Gym {
        let settings = try WorkoutPlanWriter.fetchSettings(context: context)
        settings.methodology = choices.methodology
        settings.fitnessLevel = choices.fitnessLevel
        settings.trainingDaysPerWeek = TrainingDaySchedule.clamp(choices.trainingDaysPerWeek)
        settings.defaultTimeBias = choices.timeBias
        if LimitationAccess.isEnabled {
            settings.limitationFlags = choices.limitationFlags
        }

        let gyms = try context.fetch(FetchDescriptor<Gym>())
        let gym: Gym
        if let existingId = choices.existingGymId,
           let existing = gyms.first(where: { $0.id == existingId }) {
            gym = existing
        } else {
            gym = GymFactory.makeGym(
                name: choices.resolvedGymName,
                template: choices.template,
                isDefault: gyms.isEmpty
            )
            applyEquipmentSelection(choices.equipmentKeys, to: gym)
            for row in gym.equipment {
                context.insert(row)
            }
            context.insert(gym)
        }

        settings.activeGymId = gym.id
        settings.onboardingCompletedAt = .now
        settings.updatedAt = .now
        try context.save()
        try WeekPlanGenerator.generateCurrentWeek(context: context)
        return gym
    }

    /// Template rows outside the selection stay as disabled rows; extra picks become enabled rows.
    private static func applyEquipmentSelection(_ keys: Set<String>, to gym: Gym) {
        let existing = Set(gym.equipment.map(\.equipmentKey))
        for row in gym.equipment {
            row.enabled = keys.contains(row.equipmentKey)
        }
        for key in keys.sorted() where !existing.contains(key) {
            let row = GymEquipment(equipmentKey: key, quantity: 1, enabled: true)
            row.ensureDefaultAttributesIfNeeded()
            row.gym = gym
            gym.equipment.append(row)
        }
    }
}

extension TrainingMethodology {
    /// One plain-language line for the setup Goal step.
    var goalSummary: String {
        switch self {
        case .strength: return "Get stronger on the big lifts with heavier sets and longer rest."
        case .hypertrophy: return "Build muscle with moderate weights and more sets."
        case .power: return "Move fast and explosive with jumps and quick, crisp lifts."
        case .generalConditioning: return "A balanced mix of strength and cardio across the week."
        case .endurance: return "Build your engine with longer steady cardio and light strength."
        case .hiitFatLoss: return "Short, hard intervals that keep your heart rate up."
        }
    }
}

extension TimeBias {
    /// Labels for the setup "usual session length" question.
    var sessionLengthLabel: String {
        switch self {
        case .shorter: return "Shorter sessions"
        case .planned: return "As planned"
        case .longer: return "Longer sessions"
        }
    }

    var sessionLengthDetail: String {
        switch self {
        case .shorter: return "About 20% less time than each day’s plan."
        case .planned: return "Each day’s planned time, usually 30–55 minutes."
        case .longer: return "About 20% more time than each day’s plan."
        }
    }
}
