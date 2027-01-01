import SwiftData
import XCTest
@testable import Garage

@MainActor
final class ScalingPresetTests: XCTestCase {
    private var container: ModelContainer!
    private var movements: [Movement] = []
    private var substitutions: [MovementSubstitution] = []

    private let home = GymInventoryProfile(
        enabledKeys: Set(GymTemplateKey.fullGarageGym.equipmentKeys),
        valuesByKey: ["dumbbells": [20, 25, 30, 35]],
        unitByKey: ["dumbbells": .lb]
    )

    override func setUpWithError() throws {
        LimitationAccess.unlockedForTests = true
        container = try GarageModelContainer.make(inMemory: true)
        movements = try container.mainContext.fetch(FetchDescriptor<Movement>())
        substitutions = try container.mainContext.fetch(FetchDescriptor<MovementSubstitution>())
    }

    override func tearDown() {
        LimitationAccess.unlockedForTests = false
        container = nil
        movements = []
        substitutions = []
    }

    func testRxKeepsGeneratedMovements() {
        let adapted = render(strengthSlots, preset: .rx)
        XCTAssertEqual(adapted.map(\.renderedMovementKey), ["back_squat", "deadlift", "bench_press", "barbell_row"])
        XCTAssertTrue(adapted.allSatisfy { !$0.wasAdapted })
        XCTAssertEqual(adapted.map(\.prescription), ["5×5", "5×3", "5×5", "4×8"])
    }

    func testScaledUsesLighterLoadAndReducedVolume() {
        let slots = [slot(1, "goblet_squat", "Goblet squat", .squat, "4×8 · 30 lb")]
        let rx = render(slots, preset: .rx)
        let scaled = render(slots, preset: .scaled)
        XCTAssertEqual(rx[0].renderedMovementKey, "goblet_squat")
        XCTAssertEqual(rx[0].prescription, "4×8 · 30 lb")
        XCTAssertEqual(scaled[0].renderedMovementKey, "goblet_squat")
        XCTAssertEqual(scaled[0].prescription, "3×8 · 25 lb")
    }

    func testDumbbellOnlyAdaptsToDumbbellMovements() {
        let adapted = render(strengthSlots, preset: .dumbbellOnly)
        XCTAssertEqual(adapted.map(\.renderedMovementKey), [
            "goblet_squat", "farmer_carry", "dumbbell_press", "dumbbell_row",
        ])
        XCTAssertEqual(adapted.map(\.adaptedLabel), [
            "Adapted · was Back squat",
            "Adapted · was Deadlift",
            "Adapted · was Bench press",
            "Adapted · was Barbell row",
        ])
        XCTAssertEqual(adapted.count, strengthSlots.count)
    }

    func testBodyweightUsesNoEquipmentConstraint() {
        let adapted = render(strengthSlots, preset: .bodyweight)
        let byKey = Dictionary(uniqueKeysWithValues: movements.map { ($0.key, $0) })
        XCTAssertEqual(adapted.count, strengthSlots.count)
        XCTAssertEqual(adapted.prefix(3).map(\.renderedMovementKey), ["air_squat", "hip_hinge", "push_up"])
        for slot in adapted.prefix(3) {
            XCTAssertTrue(slot.wasAdapted, slot.originalMovementKey)
            let required = byKey[slot.renderedMovementKey]?.requiredEquipmentKeys ?? ["missing"]
            XCTAssertTrue(
                required.allSatisfy { $0 == "floor_space" },
                "\(slot.renderedMovementKey) still needs \(required)"
            )
            XCTAssertEqual(slot.adaptedLabel, "Adapted · was \(slot.originalMovementName)")
        }
        XCTAssertTrue(adapted[3].wasAdapted)
        XCTAssertEqual(adapted[3].adaptedLabel, "Adapted · was Barbell row")
    }

    func testPresetDoesNotRewriteStoredSlots() throws {
        let workout = try XCTUnwrap(
            try container.mainContext.fetch(FetchDescriptor<Workout>()).first { !$0.isRestDay }
        )
        let before = workout.orderedSlots.map { "\($0.movementKey)|\($0.prescription)" }
        let gym = try XCTUnwrap(try container.mainContext.fetch(FetchDescriptor<Gym>()).first { $0.isDefault })
        _ = WorkoutAdaptation.render(
            workout: workout,
            gym: gym,
            movements: movements,
            substitutions: substitutions,
            preset: .dumbbellOnly
        )
        let after = workout.orderedSlots.map { "\($0.movementKey)|\($0.prescription)" }
        XCTAssertEqual(before, after)
        XCTAssertEqual(workout.loadBias, LoadBias.prescribed.rawValue)
    }

    func testRxRestoresAfterAnotherPreset() {
        let scaled = render(strengthSlots, preset: .scaled)
        let restored = render(strengthSlots, preset: .rx)
        XCTAssertNotEqual(scaled.map(\.prescription), restored.map(\.prescription))
        XCTAssertEqual(restored.map(\.renderedMovementKey), strengthSlots.map(\.movementKey))
    }

    func testLimitationFlagsStillApplyUnderDumbbellOnly() {
        let adapted = render(strengthSlots, preset: .dumbbellOnly, limitations: [.knees])
        XCTAssertNotEqual(adapted[0].renderedMovementKey, "goblet_squat")
        XCTAssertNotEqual(adapted[0].renderedMovementKey, "dumbbell_thruster")
        XCTAssertTrue(adapted[0].wasAdapted)
        XCTAssertEqual(adapted.count, strengthSlots.count)
    }

    func testLastUsedPresetIsRememberedPerGym() throws {
        let context = container.mainContext
        try ScalingPresetStore.remember(.scaled, gymId: "gym-a", context: context)
        try ScalingPresetStore.remember(.bodyweight, gymId: "gym-b", context: context)
        XCTAssertEqual(ScalingPresetStore.preset(for: "gym-a", context: context), .scaled)
        XCTAssertEqual(ScalingPresetStore.preset(for: "gym-b", context: context), .bodyweight)
        try ScalingPresetStore.remember(.rx, gymId: "gym-a", context: context)
        XCTAssertEqual(ScalingPresetStore.preset(for: "gym-a", context: context), .rx)
        XCTAssertEqual(ScalingPresetStore.preset(for: "gym-b", context: context), .bodyweight)
    }

    func testLabelsAvoidBrandedMethodologyNames() {
        for preset in ScalingPreset.allCases {
            XCTAssertFalse(preset.label.localizedCaseInsensitiveContains("CrossFit"))
        }
    }

    private var strengthSlots: [WorkoutSlot] {
        [
            slot(1, "back_squat", "Back squat", .squat, "5×5"),
            slot(2, "deadlift", "Deadlift", .hinge, "5×3"),
            slot(3, "bench_press", "Bench press", .press, "5×5"),
            slot(4, "barbell_row", "Barbell row", .pull, "4×8"),
        ]
    }

    private func render(
        _ slots: [WorkoutSlot],
        preset: ScalingPreset,
        limitations: Set<LimitationFlag> = []
    ) -> [AdaptedSlot] {
        ScalingPresetOverlay.render(
            slots: slots,
            profile: home,
            unavailable: [],
            movements: movements,
            substitutions: substitutions,
            limitations: limitations,
            preset: preset,
            storedLoadBias: .prescribed
        )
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
