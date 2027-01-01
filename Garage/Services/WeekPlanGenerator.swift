import Foundation
import SwiftData

/// Builds a Mon–Sun plan from active methodology, active-gym equipment, and recent
/// session results. Writes **prescribed** slots into SwiftData; `AdaptationEngine`
/// still adapts at render time for the active gym.
enum WeekPlanGenerator {
    enum GeneratorError: LocalizedError {
        case missingWeekStart

        var errorDescription: String? {
            switch self {
            case .missingWeekStart:
                return "Could not resolve the current week start."
            }
        }
    }

    struct SlotSpec: Equatable {
        var movementKey: String
        var prescription: String
        var blueprintPrescription: String
        var basePrescription: String
    }

    struct DayPlan: Equatable {
        var title: String
        var estimatedMinutes: Int
        var blueprintMinutes: Int
        var methodology: TrainingMethodology
        var slots: [SlotSpec]
        var timeBias: TimeBias = .planned

        var isRest: Bool { slots.isEmpty }
    }

    struct DayOutcome: Identifiable, Equatable {
        enum Action: String {
            case willRefresh
            case willKeepCompleted
            case willInsert
        }

        var id: String { "\(offset)-\(action.rawValue)" }
        var offset: Int
        var dayLabel: String
        var title: String
        var action: Action
        var detail: String
    }

    struct Preview: Equatable {
        var methodology: TrainingMethodology
        var fitnessLevel: FitnessLevel
        var gymName: String?
        var days: [DayOutcome]
        var plans: [DayPlan]
        var refreshCount: Int
        var keepCompletedCount: Int
        var insertCount: Int
        var notes: [String]
    }

    struct ApplyResult: Equatable {
        var refreshed: Int
        var inserted: Int
        var keptCompleted: Int
        var methodologyLabel: String
        var gymName: String?
    }

    private static let dayLabels = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    // MARK: - Public

    static func preview(context: ModelContext) throws -> Preview {
        let ctx = try loadContext(context: context)
        let plans = makeWeekPlans(ctx: ctx)
        var days: [DayOutcome] = []
        var refresh = 0, keep = 0, insert = 0

        for offset in 0..<7 {
            let day = ctx.calendar.date(byAdding: .day, value: offset, to: ctx.weekStart) ?? ctx.weekStart
            let plan = plans[offset]
            let existing = ctx.workoutsByDay[ctx.calendar.startOfDay(for: day)]

            if let existing, existing.isCompleted {
                keep += 1
                days.append(
                    DayOutcome(
                        offset: offset,
                        dayLabel: dayLabels[offset],
                        title: existing.title,
                        action: .willKeepCompleted,
                        detail: "Completed — left alone (results stay)"
                    )
                )
            } else if existing != nil {
                refresh += 1
                days.append(
                    DayOutcome(
                        offset: offset,
                        dayLabel: dayLabels[offset],
                        title: plan.title,
                        action: .willRefresh,
                        detail: plan.isRest
                            ? "Refresh incomplete → Rest · \(plan.methodology.label)"
                            : "Refresh incomplete → \(plan.slots.count) slots · \(plan.methodology.label)"
                    )
                )
            } else {
                insert += 1
                days.append(
                    DayOutcome(
                        offset: offset,
                        dayLabel: dayLabels[offset],
                        title: plan.title,
                        action: .willInsert,
                        detail: plan.isRest
                            ? "Insert Rest · \(plan.methodology.label)"
                            : "Insert \(plan.slots.count) slots · \(plan.methodology.label)"
                    )
                )
            }
        }

        var notes: [String] = [
            "Prescribed from Settings \(ctx.methodology.label) and fitness \(ctx.fitness.label), with per-day methodology overrides kept. AdaptationEngine still adapts on Today for \(ctx.gym?.name ?? "active gym")."
        ]
        if ctx.trainingDaysPerWeek > 0 {
            notes.append("Trains \(TrainingDaySchedule.clamp(ctx.trainingDaysPerWeek)) days a week from setup; the other days are Rest.")
        }
        if !ctx.recentMovementKeys.isEmpty {
            notes.append("Variety bias avoids \(min(ctx.recentMovementKeys.count, 8)) recently logged movements when alternatives exist.")
        }
        if !ctx.limitations.isEmpty {
            let labels = LimitationFlag.bodyAreas.filter { ctx.limitations.contains($0) }.map(\.label)
            notes.append("Limitation flags train around \(labels.joined(separator: ", ")). Slots are never dropped.")
        }
        if let gym = ctx.gym {
            notes.append("Prefers movements equipped in \(gym.name) when choosing among pattern options.")
            let detailed = ctx.inventoryProfile.valuesByKey.keys.sorted()
            if !detailed.isEmpty {
                notes.append(
                    "Stamps loads/heights from gym attributes (\(detailed.joined(separator: ", "))) onto free-weight / box prescriptions."
                )
            }
        }

        return Preview(
            methodology: ctx.methodology,
            fitnessLevel: ctx.fitness,
            gymName: ctx.gym?.name,
            days: days,
            plans: plans,
            refreshCount: refresh,
            keepCompletedCount: keep,
            insertCount: insert,
            notes: notes
        )
    }

    @discardableResult
    static func generateCurrentWeek(context: ModelContext) throws -> ApplyResult {
        let ctx = try loadContext(context: context)
        let plans = makeWeekPlans(ctx: ctx)
        var refreshed = 0, inserted = 0, kept = 0

        for offset in 0..<7 {
            let day = ctx.calendar.date(byAdding: .day, value: offset, to: ctx.weekStart) ?? ctx.weekStart
            let plan = plans[offset]
            let existing = try fetchWorkout(on: day, context: context)

            if let existing, existing.isCompleted {
                kept += 1
                continue
            }

            let source: MethodologySource = existing?.methodologySourceValue == .override ? .override : .settings
            if let existing {
                context.delete(existing)
                refreshed += 1
            } else {
                inserted += 1
            }

            try insert(
                plan: plan,
                on: day,
                methodology: plan.methodology,
                source: source,
                fitness: ctx.fitness,
                movements: ctx.movementsByKey,
                context: context
            )
        }

        try context.save()
        return ApplyResult(
            refreshed: refreshed,
            inserted: inserted,
            keptCompleted: kept,
            methodologyLabel: ctx.methodology.label,
            gymName: ctx.gym?.name
        )
    }

    /// Inserts generated plans only for days of the current week that have no workout yet.
    @discardableResult
    static func fillMissingDays(context: ModelContext) throws -> Int {
        let ctx = try loadContext(context: context)
        let plans = makeWeekPlans(ctx: ctx)
        var inserted = 0
        for offset in 0..<7 {
            let day = ctx.calendar.date(byAdding: .day, value: offset, to: ctx.weekStart) ?? ctx.weekStart
            guard ctx.workoutsByDay[ctx.calendar.startOfDay(for: day)] == nil else { continue }
            let plan = plans[offset]
            try insert(
                plan: plan,
                on: day,
                methodology: plan.methodology,
                source: .settings,
                fitness: ctx.fitness,
                movements: ctx.movementsByKey,
                context: context
            )
            inserted += 1
        }
        try context.save()
        return inserted
    }

    // MARK: - Context

    private struct GeneratorContext {
        var methodology: TrainingMethodology
        var fitness: FitnessLevel
        var trainingDaysPerWeek: Int
        var defaultTimeBias: TimeBias
        var gym: Gym?
        var inventory: Set<String>
        var inventoryProfile: GymInventoryProfile
        var movements: [Movement]
        var movementsByKey: [String: Movement]
        var recentMovementKeys: Set<String>
        var weekStart: Date
        var calendar: Calendar
        var workoutsByDay: [Date: Workout]
        var limitations: Set<LimitationFlag>
    }

    private static func loadContext(context: ModelContext) throws -> GeneratorContext {
        let settings = try fetchSettings(context: context)
        let methodology = settings.methodology
        let fitness = settings.fitnessLevel
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        guard let weekStart = mondayStart(containing: today, calendar: calendar) else {
            throw GeneratorError.missingWeekStart
        }

        let gym = try GymFactory.activeGym(context: context)
        if let gym {
            for row in gym.equipment where row.enabled {
                row.ensureDefaultAttributesIfNeeded()
            }
        }
        let inventoryProfile = gym?.inventoryProfile ?? .empty
        let inventory = inventoryProfile.enabledKeys
        let movements = try context.fetch(FetchDescriptor<Movement>(sortBy: [SortDescriptor(\.sortOrder)]))
        let byKey = Dictionary(uniqueKeysWithValues: movements.map { ($0.key, $0) })

        let recentCutoff = calendar.date(byAdding: .day, value: -21, to: today) ?? today
        let results = try context.fetch(
            FetchDescriptor<SessionResult>(
                predicate: #Predicate { $0.loggedAt >= recentCutoff },
                sortBy: [SortDescriptor(\.loggedAt, order: .reverse)]
            )
        )

        var recentKeys = Set<String>()
        for result in results.prefix(12) {
            for slot in result.orderedSlotResults {
                recentKeys.insert(slot.movementKey)
            }
        }

        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart
        let weekWorkouts = try context.fetch(
            FetchDescriptor<Workout>(
                predicate: #Predicate { workout in
                    workout.scheduledDate >= weekStart && workout.scheduledDate < weekEnd
                }
            )
        )
        let byDay = Dictionary(uniqueKeysWithValues: weekWorkouts.map {
            (calendar.startOfDay(for: $0.scheduledDate), $0)
        })

        return GeneratorContext(
            methodology: methodology,
            fitness: fitness,
            trainingDaysPerWeek: settings.trainingDaysPerWeek,
            defaultTimeBias: settings.defaultTimeBias,
            gym: gym,
            inventory: inventory,
            inventoryProfile: inventoryProfile,
            movements: movements,
            movementsByKey: byKey,
            recentMovementKeys: recentKeys,
            weekStart: weekStart,
            calendar: calendar,
            workoutsByDay: byDay,
            limitations: LimitationAccess.isEnabled ? settings.limitationFlags : []
        )
    }

    // MARK: - Blueprints → plans

    private struct SlotBlueprint {
        var preferredKeys: [String]
        var pattern: MovementPattern
        var prescription: String
    }

    private struct DayBlueprint {
        var title: String
        var estimatedMinutes: Int
        var slots: [SlotBlueprint]
    }

    static func dayPlan(
        offset: Int,
        methodology: TrainingMethodology,
        fitness: FitnessLevel,
        timeBias: TimeBias,
        context: ModelContext
    ) throws -> DayPlan {
        let ctx = try loadContext(context: context)
        let index = min(max(offset, 0), 6)
        return makeDayPlan(
            blueprint: scheduledBlueprint(offset: index, methodology: methodology, ctx: ctx),
            methodology: methodology,
            fitness: fitness,
            timeBias: timeBias,
            ctx: ctx
        )
    }

    /// Pure week shape for tests and parity: titles per weekday after the days-per-week rule.
    static func scheduledDayTitles(
        methodology: TrainingMethodology,
        trainingDaysPerWeek: Int
    ) -> [String] {
        let days = blueprints(for: methodology)
        return (0..<7).map { offset in
            TrainingDaySchedule.blueprintIndex(
                offset: offset,
                daysPerWeek: trainingDaysPerWeek,
                methodology: methodology
            ).map { days[$0].title } ?? restDay.title
        }
    }

    private static let restDay = DayBlueprint(title: "Rest", estimatedMinutes: 0, slots: [])

    private static func scheduledBlueprint(
        offset: Int,
        methodology: TrainingMethodology,
        ctx: GeneratorContext
    ) -> DayBlueprint {
        let days = blueprints(for: methodology)
        guard let index = TrainingDaySchedule.blueprintIndex(
            offset: offset,
            daysPerWeek: ctx.trainingDaysPerWeek,
            methodology: methodology
        ) else { return restDay }
        return days[index]
    }

    private static func makeWeekPlans(ctx: GeneratorContext) -> [DayPlan] {
        (0..<7).map { offset in
            let day = ctx.calendar.date(byAdding: .day, value: offset, to: ctx.weekStart) ?? ctx.weekStart
            let existing = ctx.workoutsByDay[ctx.calendar.startOfDay(for: day)]
            let methodology: TrainingMethodology
            if let existing, existing.methodologySourceValue == .override, !existing.isCompleted {
                methodology = existing.methodology
            } else {
                methodology = ctx.methodology
            }
            return makeDayPlan(
                blueprint: scheduledBlueprint(offset: offset, methodology: methodology, ctx: ctx),
                methodology: methodology,
                fitness: ctx.fitness,
                timeBias: ctx.defaultTimeBias,
                ctx: ctx
            )
        }
    }

    private static func makeDayPlan(
        blueprint: DayBlueprint,
        methodology: TrainingMethodology,
        fitness: FitnessLevel,
        timeBias: TimeBias,
        ctx: GeneratorContext
    ) -> DayPlan {
        guard !blueprint.slots.isEmpty else {
            return DayPlan(
                title: blueprint.title,
                estimatedMinutes: 0,
                blueprintMinutes: 0,
                methodology: methodology,
                slots: [],
                timeBias: timeBias
            )
        }
        var used = Set<String>()
        let slots: [SlotSpec] = blueprint.slots.compactMap { slot in
            guard let key = pickMovement(
                preferredKeys: slot.preferredKeys,
                pattern: slot.pattern,
                inventory: ctx.inventory,
                profile: ctx.inventoryProfile,
                recentKeys: ctx.recentMovementKeys,
                usedThisDay: used,
                movements: ctx.movements
            ) else { return nil }
            let constrained = LimitationRules.preferredWeekKey(
                picked: key,
                pattern: slot.pattern,
                flags: ctx.limitations,
                inventory: ctx.inventory,
                movements: ctx.movements
            )
            used.insert(constrained)
            let movement = ctx.movementsByKey[constrained]
            let fitnessText = WorkoutScaler.applyFitness(slot.prescription, fitness: fitness)
            let stamped = PrescriptionTuning.apply(
                base: fitnessText,
                movement: movement,
                profile: ctx.inventoryProfile,
                fitness: fitness
            )
            let timed = WorkoutScaler.applyTimeBias(stamped, bias: timeBias)
            return SlotSpec(
                movementKey: constrained,
                prescription: timed,
                blueprintPrescription: slot.prescription,
                basePrescription: stamped
            )
        }
        let baseMinutes = WorkoutScaler.scaleMinutes(blueprint.estimatedMinutes, fitness: fitness)
        return DayPlan(
            title: blueprint.title,
            estimatedMinutes: WorkoutScaler.applyTimeBias(minutes: baseMinutes, bias: timeBias),
            blueprintMinutes: blueprint.estimatedMinutes,
            methodology: methodology,
            slots: slots,
            timeBias: timeBias
        )
    }

    private static func pickMovement(
        preferredKeys: [String],
        pattern: MovementPattern,
        inventory: Set<String>,
        profile: GymInventoryProfile,
        recentKeys: Set<String>,
        usedThisDay: Set<String>,
        movements: [Movement]
    ) -> String? {
        let catalog = movements.filter { $0.movementPattern == pattern }
        func score(_ movement: Movement) -> Int {
            var value = 0
            if preferredKeys.contains(movement.key) { value += 40 }
            if let idx = preferredKeys.firstIndex(of: movement.key) {
                value += max(0, 12 - idx)
            }
            if movement.isEquipped(in: inventory) { value += 25 }
            // Prefer movements whose required gear has detailed weight/height sets.
            if movement.requiredEquipmentKeys.contains(where: { profile.hasDetailedAttributes(for: $0) }) {
                value += 8
            }
            if !recentKeys.contains(movement.key) { value += 15 }
            if !usedThisDay.contains(movement.key) { value += 10 }
            // Slight preference for simpler equipment lists when both are equipped.
            value += max(0, 6 - movement.requiredEquipmentKeys.count)
            return value
        }

        let ranked = catalog
            .filter { !usedThisDay.contains($0.key) }
            .sorted { score($0) > score($1) }

        if let best = ranked.first {
            return best.key
        }
        // Allow reuse within the day only if catalog is tiny.
        if let preferred = preferredKeys.first(where: { key in
            catalog.contains(where: { $0.key == key })
        }) {
            return preferred
        }
        return preferredKeys.first ?? catalog.first?.key
    }

    // MARK: - Methodology week shapes

    private static func blueprints(for methodology: TrainingMethodology) -> [DayBlueprint] {
        switch methodology {
        case .strength:
            return [
                day("Lower Strength", 55, [
                    slot(["back_squat", "front_squat", "box_squat", "goblet_squat"], .squat, "5×5 @ RPE 7"),
                    slot(["deadlift", "romanian_deadlift", "good_morning"], .hinge, "3×5"),
                    slot(["plank", "hollow_hold", "hanging_knee_raise"], .core, "3×45 s"),
                ]),
                day("Upper Strength", 50, [
                    slot(["bench_press", "strict_press", "dumbbell_press"], .press, "5×5"),
                    slot(["pull_up", "barbell_row", "chin_up", "dumbbell_row"], .pull, "4×6"),
                    slot(["band_pull_apart", "ring_row"], .pull, "3×12"),
                ]),
                day("Engine Support", 35, [
                    slot(["row", "bike", "run", "ski"], .monostructural, "15 min easy"),
                    slot(["hip_hinge", "kettlebell_swing"], .hinge, "3×10"),
                ]),
                day("Lower Volume", 45, [
                    slot(["front_squat", "goblet_squat", "lunges"], .squat, "4×8"),
                    slot(["romanian_deadlift", "kettlebell_swing"], .hinge, "3×8"),
                    slot(["v_up", "ab_mat_sit_up", "plank"], .core, "3×12"),
                ]),
                day("Upper Volume", 45, [
                    slot(["dumbbell_press", "push_press", "push_up"], .press, "4×8"),
                    slot(["dumbbell_row", "ring_row", "pull_up"], .pull, "4×8"),
                    slot(["plank", "hollow_hold"], .core, "3×40 s"),
                ]),
                day("Rest", 0, []),
                day("Easy Aerobic", 40, [
                    slot(["run", "row", "bike"], .monostructural, "30 min easy"),
                    slot(["band_pull_apart", "push_up"], .pull, "2×15"),
                ]),
            ]
        case .hypertrophy:
            return [
                day("Volume Lower", 50, [
                    slot(["front_squat", "goblet_squat", "back_squat"], .squat, "4×10"),
                    slot(["romanian_deadlift", "kettlebell_swing"], .hinge, "3×12"),
                    slot(["lunges", "air_squat"], .squat, "3×12"),
                ]),
                day("Volume Upper", 50, [
                    slot(["dumbbell_press", "bench_press", "strict_press"], .press, "4×10"),
                    slot(["dumbbell_row", "barbell_row", "ring_row"], .pull, "4×10"),
                    slot(["push_up", "ring_dip"], .press, "3×12"),
                ]),
                day("Pull Accessories", 40, [
                    slot(["pull_up", "chin_up", "towel_pull_up"], .pull, "4×8"),
                    slot(["band_pull_apart", "ring_row"], .pull, "3×15"),
                    slot(["hanging_knee_raise", "v_up"], .core, "3×12"),
                ]),
                day("Push Accessories", 40, [
                    slot(["dumbbell_press", "push_press", "push_up"], .press, "4×10"),
                    slot(["dumbbell_thruster", "goblet_squat"], .squat, "3×12"),
                    slot(["plank", "hollow_hold"], .core, "3×45 s"),
                ]),
                day("Full Body Volume", 45, [
                    slot(["goblet_squat", "front_squat"], .squat, "4×8"),
                    slot(["kettlebell_swing", "hip_hinge"], .hinge, "4×12"),
                    slot(["dumbbell_row", "pull_up"], .pull, "3×10"),
                    slot(["row", "bike", "run"], .monostructural, "8 min"),
                ]),
                day("Rest", 0, []),
                day("Easy Engine", 35, [
                    slot(["run", "row", "bike"], .monostructural, "25 min easy"),
                    slot(["v_up", "plank"], .core, "3×12"),
                ]),
            ]
        case .power:
            return [
                day("Lower Power", 45, [
                    slot(["back_squat", "box_squat", "front_squat"], .squat, "5×3 @ RPE 8"),
                    slot(["romanian_deadlift", "deadlift"], .hinge, "3×5"),
                    slot(["box_jump", "burpee", "jump_rope"], .monostructural, "4×5"),
                ]),
                day("Upper Power", 40, [
                    slot(["push_press", "strict_press", "dumbbell_press"], .press, "5×3"),
                    slot(["pull_up", "barbell_row"], .pull, "4×5"),
                    slot(["plank", "hollow_hold"], .core, "3×40 s"),
                ]),
                day("Explosive Mix", 40, [
                    slot(["box_jump", "jump_rope", "burpee"], .monostructural, "6×4"),
                    slot(["kettlebell_swing", "hip_hinge"], .hinge, "5×6"),
                    slot(["dumbbell_thruster", "goblet_squat"], .squat, "4×6"),
                ]),
                day("Quality Strength", 45, [
                    slot(["front_squat", "back_squat"], .squat, "4×4"),
                    slot(["strict_press", "bench_press"], .press, "4×4"),
                    slot(["chin_up", "pull_up"], .pull, "4×5"),
                ]),
                day("Engine Light", 30, [
                    slot(["row", "bike", "run"], .monostructural, "12 min easy"),
                    slot(["band_pull_apart", "push_up"], .pull, "3×12"),
                ]),
                day("Rest", 0, []),
                day("Easy Aerobic", 35, [
                    slot(["run", "row"], .monostructural, "25 min easy"),
                    slot(["v_up", "plank"], .core, "3×10"),
                ]),
            ]
        case .generalConditioning:
            return [
                day("Full Body Mix", 40, [
                    slot(["goblet_squat", "front_squat", "air_squat"], .squat, "4×8"),
                    slot(["kettlebell_swing", "romanian_deadlift"], .hinge, "4×12"),
                    slot(["push_up", "dumbbell_press"], .press, "3×12"),
                    slot(["row", "run", "bike"], .monostructural, "500 m / 4 min"),
                ]),
                day("Upper Push", 40, [
                    slot(["strict_press", "dumbbell_press", "push_up"], .press, "5×5"),
                    slot(["ring_dip", "push_up"], .press, "3×8"),
                    slot(["pull_up", "ring_row"], .pull, "3×8"),
                ]),
                day("Engine", 35, [
                    slot(["row", "bike", "ski", "run"], .monostructural, "2000 m / 12 min"),
                    slot(["run", "burpee", "jump_rope"], .monostructural, "1 mile / 8 min"),
                ]),
                day("Full Body", 45, [
                    slot(["goblet_squat", "back_squat"], .squat, "4×8"),
                    slot(["dumbbell_press", "strict_press"], .press, "4×8"),
                    slot(["pull_up", "dumbbell_row"], .pull, "4×6"),
                ]),
                day("Pull Focus", 40, [
                    slot(["pull_up", "chin_up", "towel_pull_up"], .pull, "5×5"),
                    slot(["barbell_row", "dumbbell_row", "ring_row"], .pull, "4×8"),
                    slot(["romanian_deadlift", "kettlebell_swing"], .hinge, "3×8"),
                ]),
                day("Rest", 0, []),
                day("Easy Aerobic", 40, [
                    slot(["run", "row", "bike"], .monostructural, "30 min easy"),
                    slot(["plank", "v_up"], .core, "3×12"),
                ]),
            ]
        case .endurance:
            return [
                day("Long Aerobic", 55, [
                    slot(["run", "row", "bike", "ski"], .monostructural, "35 min easy"),
                    slot(["plank", "hollow_hold"], .core, "3×40 s"),
                ]),
                day("Strength Support", 40, [
                    slot(["goblet_squat", "air_squat", "lunges"], .squat, "3×10"),
                    slot(["dumbbell_press", "push_up"], .press, "3×10"),
                    slot(["dumbbell_row", "ring_row", "band_pull_apart"], .pull, "3×10"),
                ]),
                day("Threshold Mix", 45, [
                    slot(["row", "bike", "ski"], .monostructural, "5×4 min hard / 2 min easy"),
                    slot(["run", "burpee"], .monostructural, "10 min easy"),
                ]),
                day("Aerobic + Core", 40, [
                    slot(["bike", "row", "run"], .monostructural, "25 min"),
                    slot(["v_up", "hanging_knee_raise", "ab_mat_sit_up"], .core, "3×15"),
                ]),
                day("Easy Engine", 35, [
                    slot(["run", "row"], .monostructural, "30 min easy"),
                ]),
                day("Rest", 0, []),
                day("Long Easy", 50, [
                    slot(["run", "row", "bike"], .monostructural, "40 min easy"),
                    slot(["hip_hinge", "band_pull_apart"], .hinge, "2×12"),
                ]),
            ]
        case .hiitFatLoss:
            return [
                day("Density Intervals", 35, [
                    slot(["burpee", "jump_rope", "box_jump"], .monostructural, "8×30 s on / 30 s off"),
                    slot(["kettlebell_swing", "hip_hinge"], .hinge, "8×20"),
                    slot(["box_jump", "burpee"], .monostructural, "6×8"),
                ]),
                day("Mixed Density", 35, [
                    slot(["dumbbell_thruster", "goblet_squat"], .squat, "6×8"),
                    slot(["push_up", "dumbbell_press"], .press, "6×10"),
                    slot(["jump_rope", "row", "bike"], .monostructural, "5×45 s"),
                ]),
                day("Engine Intervals", 30, [
                    slot(["bike", "row", "ski", "run"], .monostructural, "10×1 min hard / 1 min easy"),
                    slot(["plank", "v_up"], .core, "3×30 s"),
                ]),
                day("Simple Strength", 40, [
                    slot(["goblet_squat", "air_squat"], .squat, "4×8"),
                    slot(["dumbbell_row", "ring_row"], .pull, "4×8"),
                    slot(["push_up", "dumbbell_press"], .press, "3×10"),
                ]),
                day("Density Finisher", 30, [
                    slot(["burpee", "jump_rope"], .monostructural, "5 rounds for time"),
                    slot(["kettlebell_swing", "hip_hinge"], .hinge, "5×15"),
                    slot(["v_up", "ab_mat_sit_up"], .core, "5×12"),
                ]),
                day("Rest", 0, []),
                day("Easy Aerobic", 30, [
                    slot(["run", "row", "bike"], .monostructural, "25 min easy"),
                ]),
            ]
        }
    }

    private static func day(_ title: String, _ minutes: Int, _ slots: [SlotBlueprint]) -> DayBlueprint {
        DayBlueprint(title: title, estimatedMinutes: minutes, slots: slots)
    }

    private static func slot(
        _ preferredKeys: [String],
        _ pattern: MovementPattern,
        _ prescription: String
    ) -> SlotBlueprint {
        SlotBlueprint(preferredKeys: preferredKeys, pattern: pattern, prescription: prescription)
    }

    // MARK: - Persist

    private static func insert(
        plan: DayPlan,
        on day: Date,
        methodology: TrainingMethodology,
        source: MethodologySource,
        fitness: FitnessLevel,
        movements: [String: Movement],
        context: ModelContext
    ) throws {
        let baseMinutes = WorkoutScaler.scaleMinutes(plan.blueprintMinutes, fitness: fitness)
        let workout = Workout(
            title: plan.title,
            scheduledDate: day,
            estimatedMinutes: plan.estimatedMinutes,
            methodologyKey: methodology.rawValue,
            methodologySource: source.rawValue,
            timeBias: plan.timeBias.rawValue,
            loadBias: LoadBias.prescribed.rawValue,
            baseEstimatedMinutes: baseMinutes,
            fitnessLevelKey: fitness.rawValue
        )

        for (index, slotSpec) in plan.slots.enumerated() {
            guard let movement = movements[slotSpec.movementKey] else { continue }
            let slot = WorkoutSlot(
                position: index + 1,
                movementKey: movement.key,
                movementName: movement.name,
                pattern: movement.movementPattern,
                prescription: slotSpec.prescription,
                basePrescription: slotSpec.basePrescription
            )
            slot.workout = workout
            workout.slots.append(slot)
            context.insert(slot)
        }

        context.insert(workout)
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

    private static func mondayStart(containing date: Date, calendar: Calendar) -> Date? {
        let start = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: start)
        let daysFromMonday = (weekday + 5) % 7
        return calendar.date(byAdding: .day, value: -daysFromMonday, to: start)
    }
}
