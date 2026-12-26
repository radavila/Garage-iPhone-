import Foundation
import SwiftData

/// Ensures Today has a sample session shaped by the active methodology.
enum TodaySessionSeeder {
    struct SlotSpec {
        let movementKey: String
        let prescription: String
    }

    struct SessionSpec {
        let title: String
        let estimatedMinutes: Int
        let slots: [SlotSpec]
    }

    static func ensureTodaySession(context: ModelContext) throws {
        let settings = try fetchSettings(context: context)
        let methodology = settings.methodology
        let today = Calendar.current.startOfDay(for: .now)

        let existing = try fetchWorkout(on: today, context: context)

        if existing != nil {
            try WorkoutRebuildService.ensureTodayFitsSettings(context: context)
            try context.save()
            return
        }

        try insertSession(
            for: methodology,
            fitness: settings.fitnessLevel,
            on: today,
            context: context
        )
        try context.save()
    }

    // MARK: - Specs by methodology

    static func spec(for methodology: TrainingMethodology) -> SessionSpec {
        switch methodology {
        case .power:
            // Matches Phase 0 Today mockup.
            return SessionSpec(
                title: "Lower Power",
                estimatedMinutes: 45,
                slots: [
                    SlotSpec(movementKey: "back_squat", prescription: "5×3 @ RPE 8"),
                    SlotSpec(movementKey: "romanian_deadlift", prescription: "3×8"),
                    SlotSpec(movementKey: "strict_press", prescription: "4×6"),
                    SlotSpec(movementKey: "row", prescription: "1000 m"),
                ]
            )
        case .strength:
            return SessionSpec(
                title: "Lower Strength",
                estimatedMinutes: 55,
                slots: [
                    SlotSpec(movementKey: "back_squat", prescription: "5×5 @ RPE 7"),
                    SlotSpec(movementKey: "deadlift", prescription: "3×5"),
                    SlotSpec(movementKey: "bench_press", prescription: "4×5"),
                    SlotSpec(movementKey: "pull_up", prescription: "4×6"),
                ]
            )
        case .hypertrophy:
            return SessionSpec(
                title: "Volume Lower",
                estimatedMinutes: 50,
                slots: [
                    SlotSpec(movementKey: "front_squat", prescription: "4×10"),
                    SlotSpec(movementKey: "romanian_deadlift", prescription: "3×12"),
                    SlotSpec(movementKey: "dumbbell_press", prescription: "3×12"),
                    SlotSpec(movementKey: "dumbbell_row", prescription: "3×12"),
                    SlotSpec(movementKey: "plank", prescription: "3×45 s"),
                ]
            )
        case .generalConditioning:
            return SessionSpec(
                title: "Full Body Mix",
                estimatedMinutes: 40,
                slots: [
                    SlotSpec(movementKey: "goblet_squat", prescription: "4×8"),
                    SlotSpec(movementKey: "kettlebell_swing", prescription: "4×12"),
                    SlotSpec(movementKey: "push_up", prescription: "3×12"),
                    SlotSpec(movementKey: "row", prescription: "500 m"),
                    SlotSpec(movementKey: "v_up", prescription: "3×15"),
                ]
            )
        case .endurance:
            return SessionSpec(
                title: "Aerobic Focus",
                estimatedMinutes: 50,
                slots: [
                    SlotSpec(movementKey: "run", prescription: "20 min easy"),
                    SlotSpec(movementKey: "row", prescription: "1500 m"),
                    SlotSpec(movementKey: "bike", prescription: "10 min"),
                    SlotSpec(movementKey: "plank", prescription: "3×40 s"),
                ]
            )
        case .hiitFatLoss:
            return SessionSpec(
                title: "Density Intervals",
                estimatedMinutes: 35,
                slots: [
                    SlotSpec(movementKey: "burpee", prescription: "8×30 s on / 30 s off"),
                    SlotSpec(movementKey: "kettlebell_swing", prescription: "8×20"),
                    SlotSpec(movementKey: "box_jump", prescription: "6×8"),
                    SlotSpec(movementKey: "jump_rope", prescription: "5×45 s"),
                ]
            )
        }
    }

    // MARK: - Private

    private static func fetchSettings(context: ModelContext) throws -> UserSettings {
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

    private static func fetchWorkout(on day: Date, context: ModelContext) throws -> Workout? {
        let start = Calendar.current.startOfDay(for: day)
        guard let end = Calendar.current.date(byAdding: .day, value: 1, to: start) else { return nil }
        let descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { workout in
                workout.scheduledDate >= start && workout.scheduledDate < end
            }
        )
        return try context.fetch(descriptor).first
    }

    static func insertSession(
        for methodology: TrainingMethodology,
        fitness: FitnessLevel,
        on day: Date,
        context: ModelContext,
        methodologySource: MethodologySource = .settings,
        timeBias: TimeBias = .planned,
        loadBias: LoadBias = .prescribed
    ) throws {
        let movements = try context.fetch(FetchDescriptor<Movement>())
        let byKey = Dictionary(uniqueKeysWithValues: movements.map { ($0.key, $0) })
        let session = spec(for: methodology)
        let gym = try GymFactory.activeGym(context: context)
        let profile = gym?.inventoryProfile ?? .empty
        let pairs: [(Movement, String)] = session.slots.compactMap { slot in
            guard let movement = byKey[slot.movementKey] else { return nil }
            return (movement, slot.prescription)
        }
        let prepared = WorkoutPlanWriter.prepare(
            title: session.title,
            estimatedMinutes: session.estimatedMinutes,
            slots: pairs,
            fitness: fitness,
            timeBias: timeBias,
            profile: profile
        )
        _ = WorkoutPlanWriter.insert(
            day: prepared,
            on: day,
            methodology: methodology,
            methodologySource: methodologySource,
            fitness: fitness,
            timeBias: timeBias,
            loadBias: loadBias,
            context: context
        )
    }
}
