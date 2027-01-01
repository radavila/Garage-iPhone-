import Foundation
import SwiftData

enum SeedData {
    /// Catalog, movements, and substitutions seed on every launch. Sample gyms and the
    /// default week wait for first-run setup: they seed for existing users, on Skip, or
    /// immediately when `skipOnboarding` is true (previews, tests, screenshot runs).
    static func seedIfNeeded(context: ModelContext, skipOnboarding: Bool = false) throws {
        try seedUserSettings(context: context)
        try seedEquipment(context: context)
        try seedMovements(context: context)
        try context.save()
        try GymSeedData.seedSubstitutions(context: context)
        try context.save()

        try OnboardingService.markExistingUsersComplete(context: context)
        guard try OnboardingService.hasCompletedOnboarding(context: context) else {
            if skipOnboarding {
                try OnboardingService.skip(context: context)
            }
            return
        }
        try GymSeedData.seedSampleGymsIfEmpty(context: context)
        try context.save()
        try WeekPlanSeeder.ensureCurrentWeek(context: context)
    }

    // MARK: - User settings

    private static func seedUserSettings(context: ModelContext) throws {
        let descriptor = FetchDescriptor<UserSettings>(
            predicate: #Predicate { $0.id == "default" }
        )
        if try context.fetch(descriptor).first != nil { return }
        context.insert(UserSettings())
    }

    // MARK: - Equipment catalog

    static let equipment: [(key: String, name: String, category: String)] = [
        ("barbell", "Barbell", "barbell"),
        ("plates", "Plates", "barbell"),
        ("bumper_plates", "Bumper plates", "barbell"),
        ("rack", "Squat / power rack", "barbell"),
        ("pull_up_bar", "Pull-up bar", "bodyweight"),
        ("rings", "Gymnastic rings", "bodyweight"),
        ("dumbbells", "Dumbbells", "free_weights"),
        ("kettlebells", "Kettlebells", "free_weights"),
        ("medicine_ball", "Medicine ball", "free_weights"),
        ("wall_ball", "Wall ball", "free_weights"),
        ("rower", "Rower", "cardio"),
        ("bike", "Assault / air bike", "cardio"),
        ("ski_erg", "Ski erg", "cardio"),
        ("treadmill", "Treadmill", "cardio"),
        ("box", "Plyo box", "accessories"),
        ("bands", "Resistance bands", "accessories"),
        ("climbing_rope", "Climbing rope", "accessories"),
        ("ghd", "GHD", "accessories"),
        ("bench", "Bench", "machines"),
        ("cable_machine", "Cable machine", "machines"),
        ("leg_press", "Leg press", "machines"),
        ("jump_rope", "Jump rope", "accessories"),
        ("ab_mat", "Ab mat", "accessories"),
        ("floor_space", "Floor space", "bodyweight"),
    ]

    static func equipmentName(for key: String) -> String {
        equipment.first { $0.key == key }?.name ?? key
    }

    private static func seedEquipment(context: ModelContext) throws {
        let existing = try context.fetch(FetchDescriptor<EquipmentCatalogItem>())
        let byKey = Dictionary(uniqueKeysWithValues: existing.map { ($0.key, $0) })
        for (index, item) in equipment.enumerated() {
            let kind = EquipmentAttributeDefaults.kind(for: item.key)
            let unit = EquipmentAttributeDefaults.unit(for: item.key)
            if let row = byKey[item.key] {
                // Backfill attribute metadata on catalog upgrades.
                row.attributeKind = kind
                row.defaultUnit = unit
                if row.sortOrder != index { row.sortOrder = index }
            } else {
                context.insert(
                    EquipmentCatalogItem(
                        key: item.key,
                        name: item.name,
                        category: item.category,
                        sortOrder: index,
                        attributeKind: kind,
                        defaultUnit: unit
                    )
                )
            }
        }
    }

    // MARK: - Movements

    static let movements: [(
        key: String,
        name: String,
        pattern: MovementPattern,
        equipment: [String]
    )] = [
        // Squat
        ("back_squat", "Back squat", .squat, ["barbell", "plates", "rack"]),
        ("front_squat", "Front squat", .squat, ["barbell", "plates", "rack"]),
        ("goblet_squat", "Goblet squat", .squat, ["dumbbells"]),
        ("air_squat", "Air squat", .squat, ["floor_space"]),
        ("box_squat", "Box squat", .squat, ["barbell", "plates", "rack", "box"]),
        ("lunges", "Walking lunges", .squat, ["floor_space"]),
        ("dumbbell_thruster", "Dumbbell thruster", .squat, ["dumbbells"]),
        ("glute_bridge", "Glute bridge", .squat, ["floor_space"]),
        ("step_up", "Step-up", .squat, ["box", "floor_space"]),

        // Hinge
        ("deadlift", "Deadlift", .hinge, ["barbell", "plates"]),
        ("romanian_deadlift", "Romanian deadlift", .hinge, ["barbell", "plates"]),
        ("kettlebell_swing", "Kettlebell swing", .hinge, ["kettlebells"]),
        ("good_morning", "Good morning", .hinge, ["barbell", "plates"]),
        ("hip_hinge", "Bodyweight hip hinge", .hinge, ["floor_space"]),
        ("farmer_carry", "Farmer carry", .hinge, ["dumbbells", "floor_space"]),

        // Press
        ("strict_press", "Strict press", .press, ["barbell", "plates"]),
        ("push_press", "Push press", .press, ["barbell", "plates"]),
        ("bench_press", "Bench press", .press, ["barbell", "plates", "bench"]),
        ("dumbbell_press", "Dumbbell press", .press, ["dumbbells"]),
        ("push_up", "Push-up", .press, ["floor_space"]),
        ("landmine_press", "Landmine press", .press, ["barbell", "plates", "floor_space"]),
        ("floor_press", "Floor press", .press, ["dumbbells", "floor_space"]),
        ("handstand_push_up", "Handstand push-up", .press, ["floor_space"]),
        ("ring_dip", "Ring dip", .press, ["rings"]),

        // Pull
        ("pull_up", "Pull-up", .pull, ["pull_up_bar"]),
        ("chin_up", "Chin-up", .pull, ["pull_up_bar"]),
        ("barbell_row", "Barbell row", .pull, ["barbell", "plates"]),
        ("dumbbell_row", "Dumbbell row", .pull, ["dumbbells"]),
        ("ring_row", "Ring row", .pull, ["rings"]),
        ("rope_climb", "Rope climb", .pull, ["climbing_rope"]),
        ("towel_pull_up", "Towel pull-up", .pull, ["pull_up_bar"]),
        ("band_pull_apart", "Band pull-apart", .pull, ["bands"]),

        // Monostructural
        ("row", "Row", .monostructural, ["rower"]),
        ("run", "Run", .monostructural, ["floor_space"]),
        ("bike", "Bike", .monostructural, ["bike"]),
        ("ski", "Ski erg", .monostructural, ["ski_erg"]),
        ("jump_rope", "Jump rope", .monostructural, ["jump_rope"]),
        ("burpee", "Burpee", .monostructural, ["floor_space"]),
        ("box_jump", "Box jump", .monostructural, ["box"]),
        ("wall_ball", "Wall ball", .monostructural, ["wall_ball"]),

        // Core
        ("ghd_sit_up", "GHD sit-up", .core, ["ghd"]),
        ("v_up", "V-up", .core, ["floor_space"]),
        ("plank", "Plank", .core, ["floor_space"]),
        ("hanging_knee_raise", "Hanging knee raise", .core, ["pull_up_bar"]),
        ("ab_mat_sit_up", "Ab-mat sit-up", .core, ["ab_mat"]),
        ("hollow_hold", "Hollow hold", .core, ["floor_space"]),
    ]

    private static func seedMovements(context: ModelContext) throws {
        let existing = try context.fetch(FetchDescriptor<Movement>())
        let existingKeys = Set(existing.map(\.key))
        for (index, item) in movements.enumerated() where !existingKeys.contains(item.key) {
            context.insert(
                Movement(
                    key: item.key,
                    name: item.name,
                    pattern: item.pattern,
                    requiredEquipmentKeys: item.equipment,
                    sortOrder: index
                )
            )
        }
    }
}
