import SwiftData
import XCTest
@testable import Garage

/// Same tables as Android `LimitationParityTest`.
@MainActor
final class LimitationRulesTests: XCTestCase {
    private var container: ModelContainer!
    private var movements: [Movement] = []
    private var substitutions: [MovementSubstitution] = []

    override func setUpWithError() throws {
        container = try GarageModelContainer.make(inMemory: true)
        movements = try container.mainContext.fetch(FetchDescriptor<Movement>())
        substitutions = try container.mainContext.fetch(FetchDescriptor<MovementSubstitution>())
        LimitationAccess.unlockedForTests = true
    }

    override func tearDown() {
        LimitationAccess.unlockedForTests = false
        container = nil
        movements = []
        substitutions = []
    }

    func testChipToggleNoneIsExclusive() {
        var flags: Set<LimitationFlag> = []
        XCTAssertTrue(LimitationFlag.isSelected(.none, in: flags))
        flags = LimitationFlag.toggling(.knees, in: flags)
        XCTAssertEqual(flags, [.knees])
        flags = LimitationFlag.toggling(.shoulders, in: flags)
        XCTAssertEqual(flags, [.knees, .shoulders])
        flags = LimitationFlag.toggling(.none, in: flags)
        XCTAssertTrue(flags.isEmpty)
        XCTAssertEqual(LimitationFlag.parse("knees,shoulders,none"), [.knees, .shoulders])
        XCTAssertEqual(LimitationFlag.store([.shoulders, .knees]), "knees,shoulders")
    }

    func testRuleTableCoversEveryBodyArea() {
        XCTAssertEqual(Set(LimitationRules.table.map(\.flag)), Set(LimitationFlag.bodyAreas))
        for rule in LimitationRules.table {
            XCTAssertFalse(rule.blocked.isEmpty, rule.flag.rawValue)
            XCTAssertFalse(rule.preferred.isEmpty, rule.flag.rawValue)
        }
    }

    func testKneesSwapBackSquatAndNeverDropSlots() {
        let slots = sampleSlots()
        let adapted = AdaptationEngine.render(
            slots: slots,
            inventory: Set(GymTemplateKey.fullGarageGym.equipmentKeys),
            movements: movements,
            substitutions: substitutions,
            limitations: [.knees]
        )
        XCTAssertEqual(adapted.count, slots.count)
        XCTAssertEqual(adapted[0].renderedMovementKey, "box_squat")
        XCTAssertEqual(adapted[0].adaptedLabel, "Adapted · was Back squat")
        XCTAssertEqual(adapted[0].reason, .limitationFlags)
        XCTAssertFalse(adapted.contains { $0.renderedMovementName.isEmpty })
    }

    func testShouldersSwapStrictPressToLandmineOrFloor() {
        let slots = [
            slot(1, "strict_press", "Strict press", .press, "5×5"),
            slot(2, "push_up", "Push-up", .press, "3×12"),
        ]
        let adapted = AdaptationEngine.render(
            slots: slots,
            inventory: Set(GymTemplateKey.fullGarageGym.equipmentKeys),
            movements: movements,
            substitutions: substitutions,
            limitations: [.shoulders]
        )
        XCTAssertEqual(adapted.count, 2)
        XCTAssertEqual(adapted[0].renderedMovementKey, "landmine_press")
        XCTAssertEqual(adapted[1].renderedMovementKey, "push_up")
    }

    func testLowerBackPrefersHingeCarryAndBridgeWithoutDropping() {
        let slots = [
            slot(1, "deadlift", "Deadlift", .hinge, "3×5"),
            slot(2, "good_morning", "Good morning", .hinge, "3×8"),
            slot(3, "v_up", "V-up", .core, "3×12"),
        ]
        let adapted = AdaptationEngine.render(
            slots: slots,
            inventory: Set(GymTemplateKey.fullGarageGym.equipmentKeys),
            movements: movements,
            substitutions: substitutions,
            limitations: [.lowerBack]
        )
        XCTAssertEqual(adapted.count, 3)
        XCTAssertEqual(adapted[0].renderedMovementKey, "hip_hinge")
        XCTAssertEqual(adapted[1].renderedMovementKey, "hip_hinge")
        XCTAssertEqual(adapted[2].renderedMovementKey, "plank")
    }

    func testEmptyFlagsLeaveHomeGarageUnchanged() {
        let slots = sampleSlots()
        let adapted = AdaptationEngine.render(
            slots: slots,
            inventory: Set(GymTemplateKey.fullGarageGym.equipmentKeys),
            movements: movements,
            substitutions: substitutions
        )
        XCTAssertEqual(adapted.map(\.renderedMovementKey), slots.map(\.movementKey))
    }

    func testWeekGenerationNeverDropsSlotsWhenKneesAreFlagged() throws {
        let settings = try WorkoutPlanWriter.fetchSettings(context: container.mainContext)
        settings.limitationFlags = [.knees]
        try container.mainContext.save()
        try WeekPlanGenerator.generateCurrentWeek(context: container.mainContext)
        let workouts = try container.mainContext.fetch(FetchDescriptor<Workout>())
        let training = workouts.filter { !$0.isRestDay }
        XCTAssertFalse(training.isEmpty)
        for workout in training {
            XCTAssertFalse(workout.orderedSlots.isEmpty, workout.title)
            let blocked = LimitationRules.blockedKeys([.knees])
            XCTAssertFalse(workout.orderedSlots.contains { blocked.contains($0.movementKey) }, workout.title)
        }
    }

    func testFreeInstallDoesNotApplyStoredFlags() throws {
        LimitationAccess.unlockedForTests = false
        let settings = try WorkoutPlanWriter.fetchSettings(context: container.mainContext)
        settings.limitationFlags = [.knees]
        try container.mainContext.save()
        XCTAssertTrue(WorkoutAdaptation.appliedLimitations(context: container.mainContext).isEmpty)
    }

    private func sampleSlots() -> [WorkoutSlot] {
        [
            slot(1, "back_squat", "Back squat", .squat, "5×5"),
            slot(2, "deadlift", "Deadlift", .hinge, "3×5"),
            slot(3, "bench_press", "Bench press", .press, "4×5"),
            slot(4, "row", "Row", .monostructural, "500 m"),
        ]
    }

    private func slot(
        _ position: Int,
        _ key: String,
        _ name: String,
        _ pattern: MovementPattern,
        _ prescription: String
    ) -> WorkoutSlot {
        WorkoutSlot(
            position: position,
            movementKey: key,
            movementName: name,
            pattern: pattern,
            prescription: prescription
        )
    }
}
