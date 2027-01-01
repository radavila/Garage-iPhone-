import Foundation
import SwiftData

/// Compares logged duration and parseable loads with the scaled, adapted plan.
/// Shows fit only. Does not change fitness level, methodology, or the next workout.
enum ScalingEvaluator {
    @discardableResult
    static func evaluate(workoutId: String, context: ModelContext) -> SessionResult? {
        var workoutDescriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.id == workoutId }
        )
        workoutDescriptor.fetchLimit = 1
        guard let workout = try? context.fetch(workoutDescriptor).first else { return nil }

        let resultDescriptor = FetchDescriptor<SessionResult>(
            predicate: #Predicate { $0.workoutId == workoutId }
        )
        let matches = (try? context.fetch(resultDescriptor)) ?? []
        guard let result = matches.max(by: { $0.loggedAt < $1.loggedAt }) else { return nil }

        result.plannedMinutes = workout.estimatedMinutes
        result.timeBias = workout.timeBias
        result.loadBias = workout.loadBias
        result.fitnessLevelKey = workout.fitnessLevelKey
        result.methodologyKey = workout.methodologyKey
        result.timeFit = timeFit(plannedMinutes: workout.estimatedMinutes, durationSeconds: result.durationSeconds).rawValue
        result.loadFit = loadFit(workout: workout, result: result, context: context).rawValue
        try? context.save()
        return result
    }

    static func timeFit(plannedMinutes: Int, durationSeconds: Int?) -> TimeFit {
        guard let durationSeconds, plannedMinutes > 0 else { return .unknown }
        let plannedSeconds = Double(plannedMinutes * 60)
        let logged = Double(durationSeconds)
        let delta = abs(logged - plannedSeconds) / plannedSeconds
        if delta <= 0.20 { return .matched }
        return logged < plannedSeconds ? .shorter : .longer
    }

    static func loadFit(workout: Workout, result: SessionResult, context: ModelContext) -> LoadFit {
        let gyms = (try? context.fetch(FetchDescriptor<Gym>())) ?? []
        let gym: Gym? = {
            if let gymId = result.gymId {
                return gyms.first { $0.id == gymId }
            }
            return try? GymFactory.activeGym(context: context)
        }()
        let movements = (try? context.fetch(FetchDescriptor<Movement>())) ?? []
        let substitutions = (try? context.fetch(FetchDescriptor<MovementSubstitution>())) ?? []

        let adapted: [AdaptedSlot]
        if let gym {
            adapted = WorkoutAdaptation.render(
                workout: workout,
                gym: gym,
                movements: movements,
                substitutions: substitutions,
                limitations: WorkoutAdaptation.appliedLimitations(context: context),
                preset: ScalingPresetStore.preset(for: gym.id, context: context)
            )
        } else {
            adapted = workout.orderedSlots.map(WorkoutAdaptation.passthrough)
        }

        var ratios: [Double] = []
        for logged in result.orderedSlotResults {
            guard let loggedPounds = loggedLoadPounds(logged) else { continue }
            guard let plan = adapted.first(where: { $0.position == logged.position }) else { continue }
            if SlotValueParser.parseTime(plan.prescription) != nil { continue }
            if SlotValueParser.parseDistance(plan.prescription) { continue }
            guard let plannedLoad = SlotValueParser.parseLoad(plan.prescription) else { continue }
            guard plannedLoad.pounds > 0 else { continue }
            ratios.append(loggedPounds / plannedLoad.pounds)
        }

        guard !ratios.isEmpty else { return .unknown }
        let average = ratios.reduce(0, +) / Double(ratios.count)
        if average < 0.95 { return .lighter }
        if average > 1.05 { return .heavier }
        return .matched
    }

    /// Top completed set when set rows exist, otherwise the load in the summary text.
    static func loggedLoadPounds(_ slot: SlotResult) -> Double? {
        let completed = slot.setEntries.filter { $0.isCompleted }.compactMap(\.loadPounds)
        if !completed.isEmpty { return completed.max() }
        return SlotValueParser.parseLoad(slot.loadText)?.pounds
    }
}
