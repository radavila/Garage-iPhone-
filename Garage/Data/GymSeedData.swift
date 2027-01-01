import Foundation
import SwiftData

enum GymSeedData {
    static func seedIfNeeded(context: ModelContext) throws {
        try seedSampleGymsIfEmpty(context: context)
        try seedSubstitutions(context: context)
        try context.save()
    }

    // MARK: - Sample gyms

    /// Sample gyms seed only for existing users and after Skip in first-run setup.
    static func seedSampleGymsIfEmpty(context: ModelContext) throws {
        let existing = try context.fetch(FetchDescriptor<Gym>())
        if !existing.isEmpty {
            try ensureActiveGymPointer(context: context, gyms: existing)
            return
        }

        let home = GymFactory.makeGym(
            name: "Home Garage",
            template: .fullGarageGym,
            isDefault: true
        )
        let hotel = GymFactory.makeGym(
            name: "Hotel Downtown",
            template: .hotelGym,
            isDefault: false
        )
        let travel = GymFactory.makeGym(
            name: "Travel Box",
            template: .functionalFitnessBox,
            isDefault: false
        )

        for gym in [home, hotel, travel] {
            for row in gym.equipment {
                context.insert(row)
            }
            context.insert(gym)
        }

        let settings = try fetchSettings(context: context)
        settings.activeGymId = home.id
    }

    private static func ensureActiveGymPointer(context: ModelContext, gyms: [Gym]) throws {
        let settings = try fetchSettings(context: context)
        if let activeId = settings.activeGymId, gyms.contains(where: { $0.id == activeId }) {
            return
        }
        let preferred = gyms.first(where: \.isDefault) ?? gyms.first
        settings.activeGymId = preferred?.id
    }

    // MARK: - Substitutions

    /// Priority-ordered stimulus-preserving swaps (lower priority runs first).
    private static let substitutions: [(from: String, to: String, priority: Int, notes: String)] = [
        // Required seed examples
        ("row", "run", 10, "No rower → run"),
        ("rope_climb", "towel_pull_up", 10, "No rope → towel pull-up"),
        ("ghd_sit_up", "v_up", 10, "No GHD → V-up"),
        ("wall_ball", "dumbbell_thruster", 10, "No wall ball → dumbbell thruster"),

        // Additional equipped-aware options
        ("row", "bike", 20, "No rower → bike"),
        ("row", "burpee", 30, "Cardio fallback"),
        ("ski", "run", 10, "No ski erg → run"),
        ("bike", "run", 10, "No bike → run"),
        ("rope_climb", "pull_up", 20, "No rope → pull-up"),
        ("rope_climb", "ring_row", 30, "Pull fallback"),
        ("ghd_sit_up", "hollow_hold", 20, "Core fallback"),
        ("ghd_sit_up", "plank", 30, "Core fallback"),
        ("wall_ball", "goblet_squat", 20, "Squat stimulus without wall ball"),
        ("wall_ball", "air_squat", 30, "Bodyweight squat fallback"),

        ("back_squat", "goblet_squat", 10, "No barbell/rack → goblet"),
        ("back_squat", "air_squat", 20, "Bodyweight squat"),
        ("front_squat", "goblet_squat", 10, "No barbell → goblet"),
        ("front_squat", "air_squat", 20, "Bodyweight squat"),
        ("deadlift", "kettlebell_swing", 10, "Hinge without barbell"),
        ("deadlift", "hip_hinge", 20, "Bodyweight hinge"),
        ("romanian_deadlift", "kettlebell_swing", 10, "Hinge without barbell"),
        ("romanian_deadlift", "hip_hinge", 20, "Bodyweight hinge"),
        ("strict_press", "dumbbell_press", 10, "No barbell → DB press"),
        ("strict_press", "push_up", 20, "Bodyweight press"),
        ("push_press", "dumbbell_press", 10, "No barbell → DB press"),
        ("push_press", "push_up", 20, "Bodyweight press"),
        ("bench_press", "dumbbell_press", 10, "No bench/barbell → DB press"),
        ("bench_press", "push_up", 20, "Bodyweight press"),
        ("pull_up", "towel_pull_up", 10, "Pull-up variation"),
        ("pull_up", "ring_row", 20, "Horizontal pull"),
        ("pull_up", "band_pull_apart", 30, "Band pull"),
        ("barbell_row", "dumbbell_row", 10, "No barbell → DB row"),
        ("barbell_row", "ring_row", 20, "Horizontal pull"),
        ("box_jump", "burpee", 10, "No box → burpee"),
        ("ring_dip", "push_up", 10, "No rings → push-up"),
        ("handstand_push_up", "push_up", 10, "Press fallback"),
        ("hanging_knee_raise", "v_up", 10, "No bar → V-up"),
        ("jump_rope", "burpee", 10, "No rope → burpee"),
        ("dumbbell_thruster", "air_squat", 20, "No DBs → air squat"),
        ("kettlebell_swing", "hip_hinge", 10, "No KB → hip hinge"),
        ("step_up", "glute_bridge", 10, "No box → glute bridge"),
        ("landmine_press", "floor_press", 10, "No barbell → floor press"),
        ("landmine_press", "push_up", 20, "Press fallback"),
        ("floor_press", "push_up", 10, "No dumbbells → push-up"),
        ("farmer_carry", "hip_hinge", 10, "No dumbbells → hip hinge"),
    ]

    static func seedSubstitutions(context: ModelContext) throws {
        let existing = try context.fetch(FetchDescriptor<MovementSubstitution>())
        let existingPairs = Set(existing.map { "\($0.fromMovementKey)->\($0.toMovementKey)" })

        for (index, row) in substitutions.enumerated() {
            let pair = "\(row.from)->\(row.to)"
            guard !existingPairs.contains(pair) else { continue }
            context.insert(
                MovementSubstitution(
                    id: "sub-\(index)-\(row.from)-\(row.to)",
                    fromMovementKey: row.from,
                    toMovementKey: row.to,
                    priority: row.priority,
                    notes: row.notes
                )
            )
        }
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
}
