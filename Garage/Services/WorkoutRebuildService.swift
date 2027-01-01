import Foundation
import SwiftData

/// Rebuilds incomplete unstarted days and persists scale / methodology overrides.
enum WorkoutRebuildService {
    static func ensureTodayFitsSettings(context: ModelContext) throws {
        let settings = try WorkoutPlanWriter.fetchSettings(context: context)
        let today = Calendar.current.startOfDay(for: .now)
        guard let existing = try WorkoutPlanWriter.fetchWorkout(on: today, context: context) else { return }
        guard !existing.isCompleted, existing.startedAt == nil else { return }

        let followsSettings = existing.methodologySourceValue == .settings
        let methodologyChanged = followsSettings && existing.methodologyKey != settings.methodologyKey
        let fitnessChanged = existing.fitnessLevelKey != settings.fitnessLevelKey
        guard methodologyChanged || fitnessChanged else { return }

        try rebuild(
            workout: existing,
            methodology: followsSettings ? settings.methodology : existing.methodology,
            source: existing.methodologySourceValue,
            fitness: settings.fitnessLevel,
            keepScale: fitnessChanged && !methodologyChanged,
            context: context
        )
    }

    static func setFitnessLevel(_ level: FitnessLevel, context: ModelContext) throws {
        let settings = try WorkoutPlanWriter.fetchSettings(context: context)
        settings.fitnessLevel = level
        try ensureTodayFitsSettings(context: context)
        try context.save()
    }

    static func setMethodologyOverride(
        workout: Workout,
        methodology: TrainingMethodology?,
        context: ModelContext
    ) throws {
        guard workout.canEditScale else { return }
        let settings = try WorkoutPlanWriter.fetchSettings(context: context)
        if let methodology {
            try rebuild(
                workout: workout,
                methodology: methodology,
                source: .override,
                fitness: settings.fitnessLevel,
                keepScale: false,
                context: context
            )
        } else {
            try rebuild(
                workout: workout,
                methodology: settings.methodology,
                source: .settings,
                fitness: settings.fitnessLevel,
                keepScale: false,
                context: context
            )
        }
        try context.save()
    }

    static func setTimeBias(_ workout: Workout, bias: TimeBias, context: ModelContext) throws {
        WorkoutPlanWriter.applyTimeBias(workout, bias: bias)
        try context.save()
    }

    static func setLoadBias(_ workout: Workout, bias: LoadBias, context: ModelContext) throws {
        guard workout.canEditScale else { return }
        workout.loadBias = bias.rawValue
        try context.save()
    }

    static func rebuild(
        workout: Workout,
        methodology: TrainingMethodology,
        source: MethodologySource,
        fitness: FitnessLevel,
        keepScale: Bool,
        context: ModelContext
    ) throws {
        let settings = try WorkoutPlanWriter.fetchSettings(context: context)
        let timeBias = keepScale ? workout.timeBiasValue : settings.defaultTimeBias
        let loadBias = keepScale ? workout.loadBiasValue : .prescribed
        let date = workout.scheduledDate
        let takenThisSession = workout.unavailableEquipmentKeys
        let warmUpJSON = workout.warmUpJSON
        context.delete(workout)

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let isToday = calendar.isDate(date, inSameDayAs: today)
        let movements = try context.fetch(FetchDescriptor<Movement>())
        let byKey = Dictionary(uniqueKeysWithValues: movements.map { ($0.key, $0) })
        let gym = try GymFactory.activeGym(context: context)
        if let gym {
            for row in gym.equipment where row.enabled {
                row.ensureDefaultAttributesIfNeeded()
            }
        }
        let profile = gym?.inventoryProfile ?? .empty

        if source == .settings && isToday && settings.trainingDaysPerWeek == 0 {
            let spec = TodaySessionSeeder.spec(for: methodology)
            let pairs: [(Movement, String)] = spec.slots.compactMap { slot in
                guard let movement = byKey[slot.movementKey] else { return nil }
                return (movement, slot.prescription)
            }
            let prepared = WorkoutPlanWriter.prepare(
                title: spec.title,
                estimatedMinutes: spec.estimatedMinutes,
                slots: pairs,
                fitness: fitness,
                timeBias: timeBias,
                profile: profile
            )
            let rebuilt = WorkoutPlanWriter.insert(
                day: prepared,
                on: date,
                methodology: methodology,
                methodologySource: source,
                fitness: fitness,
                timeBias: timeBias,
                loadBias: loadBias,
                context: context
            )
            rebuilt.unavailableEquipmentKeys = takenThisSession
            rebuilt.warmUpJSON = warmUpJSON
        } else {
            let offset = weekdayOffset(for: date)
            let plan = try WeekPlanGenerator.dayPlan(
                offset: offset,
                methodology: methodology,
                fitness: fitness,
                timeBias: timeBias,
                context: context
            )
            let pairs: [(Movement, String)] = plan.slots.compactMap { slot in
                guard let movement = byKey[slot.movementKey] else { return nil }
                return (movement, slot.blueprintPrescription)
            }
            let prepared = WorkoutPlanWriter.prepare(
                title: plan.title,
                estimatedMinutes: plan.blueprintMinutes,
                slots: pairs,
                fitness: fitness,
                timeBias: timeBias,
                profile: profile
            )
            let rebuilt = WorkoutPlanWriter.insert(
                day: prepared,
                on: date,
                methodology: methodology,
                methodologySource: source,
                fitness: fitness,
                timeBias: timeBias,
                loadBias: loadBias,
                context: context
            )
            rebuilt.unavailableEquipmentKeys = takenThisSession
            rebuilt.warmUpJSON = warmUpJSON
        }
    }

    static func weekdayOffset(for date: Date) -> Int {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: date)
        return (weekday + 5) % 7
    }
}
