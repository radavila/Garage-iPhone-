import Foundation
import SwiftData

/// Writes prescribed sessions after methodology, fitness, time, and gym stamping.
enum WorkoutPlanWriter {
    struct PreparedSlot {
        var movement: Movement
        var basePrescription: String
        var prescription: String
    }

    struct PreparedDay {
        var title: String
        var baseEstimatedMinutes: Int
        var estimatedMinutes: Int
        var slots: [PreparedSlot]
        var isRest: Bool { slots.isEmpty }
    }

    static func prepare(
        title: String,
        estimatedMinutes: Int,
        slots: [(movement: Movement, prescription: String)],
        fitness: FitnessLevel,
        timeBias: TimeBias,
        profile: GymInventoryProfile
    ) -> PreparedDay {
        if slots.isEmpty {
            return PreparedDay(
                title: title,
                baseEstimatedMinutes: 0,
                estimatedMinutes: 0,
                slots: []
            )
        }
        let baseMinutes = WorkoutScaler.scaleMinutes(estimatedMinutes, fitness: fitness)
        let prepared = slots.map { item -> PreparedSlot in
            let fitnessText = WorkoutScaler.applyFitness(item.prescription, fitness: fitness)
            let stamped = PrescriptionTuning.apply(
                base: fitnessText,
                movement: item.movement,
                profile: profile,
                fitness: fitness
            )
            let timed = WorkoutScaler.applyTimeBias(stamped, bias: timeBias)
            return PreparedSlot(
                movement: item.movement,
                basePrescription: stamped,
                prescription: timed
            )
        }
        return PreparedDay(
            title: title,
            baseEstimatedMinutes: baseMinutes,
            estimatedMinutes: WorkoutScaler.applyTimeBias(minutes: baseMinutes, bias: timeBias),
            slots: prepared
        )
    }

    static func insert(
        day: PreparedDay,
        on date: Date,
        methodology: TrainingMethodology,
        methodologySource: MethodologySource,
        fitness: FitnessLevel,
        timeBias: TimeBias,
        loadBias: LoadBias,
        context: ModelContext
    ) -> Workout {
        let workout = Workout(
            title: day.title,
            scheduledDate: date,
            estimatedMinutes: day.estimatedMinutes,
            methodologyKey: methodology.rawValue,
            methodologySource: methodologySource.rawValue,
            timeBias: timeBias.rawValue,
            loadBias: loadBias.rawValue,
            baseEstimatedMinutes: day.baseEstimatedMinutes,
            fitnessLevelKey: fitness.rawValue
        )
        for (index, slotSpec) in day.slots.enumerated() {
            let slot = WorkoutSlot(
                position: index + 1,
                movementKey: slotSpec.movement.key,
                movementName: slotSpec.movement.name,
                pattern: slotSpec.movement.movementPattern,
                prescription: slotSpec.prescription,
                basePrescription: slotSpec.basePrescription
            )
            slot.workout = workout
            workout.slots.append(slot)
            context.insert(slot)
        }
        context.insert(workout)
        return workout
    }

    static func applyTimeBias(_ workout: Workout, bias: TimeBias) {
        guard workout.canEditScale else { return }
        workout.timeBias = bias.rawValue
        let baseMinutes = workout.baseEstimatedMinutes > 0 ? workout.baseEstimatedMinutes : workout.estimatedMinutes
        workout.estimatedMinutes = WorkoutScaler.applyTimeBias(minutes: baseMinutes, bias: bias)
        for slot in workout.orderedSlots {
            let base = slot.basePrescription.isEmpty ? slot.prescription : slot.basePrescription
            slot.prescription = WorkoutScaler.applyTimeBias(base, bias: bias)
        }
    }

    static func fetchSettings(context: ModelContext) throws -> UserSettings {
        let descriptor = FetchDescriptor<UserSettings>(
            predicate: #Predicate { $0.id == "default" }
        )
        if let existing = try context.fetch(descriptor).first {
            return existing
        }
        let created = UserSettings()
        context.insert(created)
        return created
    }

    static func fetchWorkout(on day: Date, context: ModelContext) throws -> Workout? {
        let start = Calendar.current.startOfDay(for: day)
        guard let end = Calendar.current.date(byAdding: .day, value: 1, to: start) else { return nil }
        let descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { workout in
                workout.scheduledDate >= start && workout.scheduledDate < end
            }
        )
        return try context.fetch(descriptor).first
    }
}
