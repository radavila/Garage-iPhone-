import Foundation
import SwiftData

/// Seeds a calm Mon–Sun plan for the current week. Today still follows methodology.
/// Does nothing until first-run setup is finished or skipped; after setup with a
/// days-per-week choice, missing days come from `WeekPlanGenerator` instead.
enum WeekPlanSeeder {
    struct DaySpec {
        let title: String
        let estimatedMinutes: Int
        let slots: [TodaySessionSeeder.SlotSpec]
    }

    static func ensureCurrentWeek(context: ModelContext) throws {
        let settings = try fetchSettings(context: context)
        guard settings.hasCompletedOnboarding else { return }
        if settings.trainingDaysPerWeek > 0 {
            try WeekPlanGenerator.fillMissingDays(context: context)
            try WorkoutRebuildService.ensureTodayFitsSettings(context: context)
            try context.save()
            return
        }
        let methodology = settings.methodology
        let fitness = settings.fitnessLevel
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        guard let weekStart = mondayStart(containing: today, calendar: calendar) else { return }

        let movements = try context.fetch(FetchDescriptor<Movement>())
        let byKey = Dictionary(uniqueKeysWithValues: movements.map { ($0.key, $0) })

        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: weekStart) else { continue }
            let existing = try fetchWorkout(on: day, context: context)

            if calendar.isDate(day, inSameDayAs: today) {
                if existing != nil {
                    try WorkoutRebuildService.ensureTodayFitsSettings(context: context)
                } else {
                    try insert(
                        daySpec: todaySpec(for: methodology),
                        on: day,
                        methodologyKey: methodology.rawValue,
                        fitness: fitness,
                        movements: byKey,
                        context: context
                    )
                }
                continue
            }

            if existing != nil { continue }

            let spec = weekTemplate[offset]
            try insert(
                daySpec: spec,
                on: day,
                methodologyKey: methodology.rawValue,
                fitness: fitness,
                movements: byKey,
                context: context
            )
        }

        try context.save()
    }

    // MARK: - Templates

    /// Calm week overview aligned with Phase 0 Week mockup (other days).
    private static let weekTemplate: [DaySpec] = [
        // Mon — overwritten for "today" when Monday; otherwise a power-style lower day
        DaySpec(
            title: "Lower Power",
            estimatedMinutes: 45,
            slots: [
                .init(movementKey: "back_squat", prescription: "5×3 @ RPE 8"),
                .init(movementKey: "romanian_deadlift", prescription: "3×8"),
            ]
        ),
        DaySpec(
            title: "Upper Push",
            estimatedMinutes: 40,
            slots: [
                .init(movementKey: "strict_press", prescription: "5×5"),
                .init(movementKey: "push_up", prescription: "3×15"),
                .init(movementKey: "ring_dip", prescription: "3×8"),
            ]
        ),
        DaySpec(
            title: "Engine",
            estimatedMinutes: 35,
            slots: [
                .init(movementKey: "row", prescription: "2000 m"),
                .init(movementKey: "bike", prescription: "10 min"),
                .init(movementKey: "run", prescription: "1 mile"),
            ]
        ),
        DaySpec(
            title: "Full Body",
            estimatedMinutes: 45,
            slots: [
                .init(movementKey: "goblet_squat", prescription: "4×8"),
                .init(movementKey: "dumbbell_press", prescription: "4×8"),
                .init(movementKey: "pull_up", prescription: "4×6"),
            ]
        ),
        DaySpec(
            title: "Pull Focus",
            estimatedMinutes: 40,
            slots: [
                .init(movementKey: "pull_up", prescription: "5×5"),
                .init(movementKey: "barbell_row", prescription: "4×8"),
                .init(movementKey: "romanian_deadlift", prescription: "3×8"),
            ]
        ),
        DaySpec(title: "Rest", estimatedMinutes: 0, slots: []),
        DaySpec(
            title: "Easy Aerobic",
            estimatedMinutes: 40,
            slots: [
                .init(movementKey: "run", prescription: "30 min easy"),
                .init(movementKey: "row", prescription: "1000 m"),
            ]
        ),
    ]

    private static func todaySpec(for methodology: TrainingMethodology) -> DaySpec {
        let session = TodaySessionSeeder.spec(for: methodology)
        return DaySpec(
            title: session.title,
            estimatedMinutes: session.estimatedMinutes,
            slots: session.slots
        )
    }

    // MARK: - Helpers

    private static func mondayStart(containing date: Date, calendar: Calendar) -> Date? {
        let start = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: start) // 1 = Sunday
        let daysFromMonday = (weekday + 5) % 7
        return calendar.date(byAdding: .day, value: -daysFromMonday, to: start)
    }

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

    private static func insert(
        daySpec: DaySpec,
        on day: Date,
        methodologyKey: String,
        fitness: FitnessLevel,
        movements: [String: Movement],
        context: ModelContext
    ) throws {
        let gym = try GymFactory.activeGym(context: context)
        let profile = gym?.inventoryProfile ?? .empty
        let pairs: [(Movement, String)] = daySpec.slots.compactMap { slot in
            guard let movement = movements[slot.movementKey] else { return nil }
            return (movement, slot.prescription)
        }
        let prepared = WorkoutPlanWriter.prepare(
            title: daySpec.title,
            estimatedMinutes: daySpec.estimatedMinutes,
            slots: pairs,
            fitness: fitness,
            timeBias: .planned,
            profile: profile
        )
        _ = WorkoutPlanWriter.insert(
            day: prepared,
            on: day,
            methodology: TrainingMethodology(rawValue: methodologyKey) ?? .default,
            methodologySource: .settings,
            fitness: fitness,
            timeBias: .planned,
            loadBias: .prescribed,
            context: context
        )
    }
}
