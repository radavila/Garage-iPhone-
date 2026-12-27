import SwiftData
import XCTest
@testable import Garage

/// Same input table as Android `BusyGymParityTest`.
@MainActor
final class SessionOverlayTests: XCTestCase {
    private var container: ModelContainer!
    private var movements: [Movement] = []
    private var substitutions: [MovementSubstitution] = []

    private let homeGarage = GymInventoryProfile(
        enabledKeys: Set(GymTemplateKey.fullGarageGym.equipmentKeys),
        valuesByKey: [:],
        unitByKey: [:]
    )

    override func setUpWithError() throws {
        container = try GarageModelContainer.make(inMemory: true)
        movements = try container.mainContext.fetch(FetchDescriptor<Movement>())
        substitutions = try container.mainContext.fetch(FetchDescriptor<MovementSubstitution>())
    }

    override func tearDown() {
        container = nil
        movements = []
        substitutions = []
    }

    func testBenchTakenSwapsBenchPressWithinThePressPattern() {
        let adapted = render(strengthDay, unavailable: ["bench"])

        XCTAssertEqual(adapted.count, 6)
        let press = adapted[2]
        XCTAssertEqual(press.renderedMovementKey, "dumbbell_press")
        XCTAssertEqual(press.pattern, "press")
        XCTAssertEqual(press.reason, .takenThisSession)
        XCTAssertEqual(press.takenEquipmentKeys, ["bench"])
        XCTAssertEqual(press.adaptedLabel, "Swapped · bench taken")
        XCTAssertEqual(
            adapted.map(\.renderedMovementKey),
            ["back_squat", "deadlift", "dumbbell_press", "pull_up", "row", "v_up"]
        )
    }

    func testQuietCornerNeverDropsASlotAndUsesOnlyFreeGear() {
        let taken = SessionOverlay.keys(for: .quietCorner, gymKeys: homeGarage.enabledKeys)
        XCTAssertEqual(
            taken,
            ["barbell", "bench", "bike", "box", "bumper_plates", "jump_rope", "plates", "pull_up_bar", "rack", "rings", "rower"]
        )

        let adapted = render(strengthDay, unavailable: taken)
        let free = homeGarage.enabledKeys.subtracting(taken)
        let byKey = Dictionary(uniqueKeysWithValues: movements.map { ($0.key, $0) })

        XCTAssertEqual(adapted.map(\.position), [1, 2, 3, 4, 5, 6])
        XCTAssertEqual(
            adapted.map(\.renderedMovementKey),
            ["goblet_squat", "kettlebell_swing", "dumbbell_press", "band_pull_apart", "run", "v_up"]
        )
        for (planned, slot) in zip(strengthDay, adapted) {
            XCTAssertEqual(slot.pattern, planned.pattern)
            XCTAssertTrue(byKey[slot.renderedMovementKey]?.isEquipped(in: free) == true, slot.renderedMovementKey)
        }
        XCTAssertEqual(
            adapted.map(\.adaptedLabel),
            [
                "Swapped · barbell, plates and rack taken",
                "Swapped · barbell and plates taken",
                "Swapped · barbell, plates and bench taken",
                "Swapped · pull-up bar taken",
                "Swapped · rower taken",
                "Adapted · was GHD sit-up",
            ]
        )
    }

    func testCardioTakenSwapsRowerAndBikeToRun() {
        let taken = SessionOverlay.keys(for: .cardioTaken, gymKeys: homeGarage.enabledKeys)
        XCTAssertEqual(taken, ["bike", "rower"])

        let slots = [
            slot(1, "row", "Row", .monostructural, "500 m"),
            slot(2, "bike", "Bike", .monostructural, "12 min easy"),
            slot(3, "goblet_squat", "Goblet squat", .squat, "4×8"),
        ]
        let adapted = render(slots, unavailable: taken)

        XCTAssertEqual(adapted.map(\.renderedMovementKey), ["run", "run", "goblet_squat"])
        XCTAssertEqual(adapted.map(\.adaptedLabel), ["Swapped · rower taken", "Swapped · bike taken", nil])
    }

    func testSwappedBodyweightMovementDropsThePlannedLoad() {
        let slots = [
            slot(1, "goblet_squat", "Goblet squat", .squat, "4×8 · 30 lb"),
            slot(2, "kettlebell_swing", "Kettlebell swing", .hinge, "4×12 · 35 lb"),
        ]
        let taken = render(slots, unavailable: ["dumbbells"])
        XCTAssertEqual(taken.map(\.renderedMovementKey), ["air_squat", "kettlebell_swing"])
        XCTAssertEqual(taken.map(\.prescription), ["4×8", "4×12 · 35 lb"])

        let bodyweightGym = SessionOverlay.render(
            slots: slots,
            profile: GymInventoryProfile(enabledKeys: Set(GymTemplateKey.bodyweightOnly.equipmentKeys), valuesByKey: [:], unitByKey: [:]),
            unavailable: [],
            movements: movements,
            substitutions: substitutions
        )
        XCTAssertEqual(bodyweightGym.map(\.renderedMovementKey), ["air_squat", "hip_hinge"])
        XCTAssertEqual(bodyweightGym.map(\.prescription), ["4×8", "4×12"])
    }

    func testResetRestoresTheOriginalRender() {
        let original = render(strengthDay, unavailable: [])
        let swapped = render(strengthDay, unavailable: ["bench", "rower"])
        XCTAssertNotEqual(swapped, original)

        let reset = render(strengthDay, unavailable: SessionOverlay.keys(for: .reset, gymKeys: homeGarage.enabledKeys))
        XCTAssertEqual(reset, original)
        XCTAssertTrue(reset.allSatisfy { $0.reason != .takenThisSession })
    }

    func testReasonSeparatesGymLacksFromTakenThisSession() {
        let adapted = render(strengthDay, unavailable: ["rower"])

        XCTAssertNil(adapted[0].reason)
        XCTAssertNil(adapted[0].adaptedLabel)
        XCTAssertEqual(adapted[4].reason, .takenThisSession)
        XCTAssertEqual(adapted[5].reason, .gymLacksEquipment)
        XCTAssertEqual(adapted[5].adaptedLabel, "Adapted · was GHD sit-up")
    }

    func testTakingGearTheGymLacksChangesNothing() {
        let original = render(strengthDay, unavailable: [])
        XCTAssertEqual(render(strengthDay, unavailable: ["ghd", "ski_erg"]), original)
        XCTAssertEqual(SessionOverlay.normalized(["ghd", "floor_space", "bench", "bench"], gymKeys: homeGarage.enabledKeys), ["bench"])
    }

    func testPresetsOnlyUseThisGymsEquipment() {
        let hotel = Set(GymTemplateKey.hotelGym.equipmentKeys)
        XCTAssertEqual(
            SessionOverlay.keys(for: .quietCorner, gymKeys: hotel),
            ["bike", "cable_machine", "medicine_ball", "pull_up_bar", "treadmill"]
        )
        XCTAssertEqual(SessionOverlay.keys(for: .cardioTaken, gymKeys: hotel), ["bike"])
        XCTAssertFalse(SessionOverlay.takeableKeys(gymKeys: hotel).contains("floor_space"))
    }

    func testExcludingOnlyRemovesGearAndItsValues() {
        let profile = GymInventoryProfile(
            enabledKeys: ["dumbbells", "kettlebells", "floor_space"],
            valuesByKey: ["dumbbells": [15, 25, 35], "kettlebells": [35, 53]],
            unitByKey: ["dumbbells": .lb, "kettlebells": .lb]
        )
        let overlaid = profile.excluding(["dumbbells", "rower"])

        XCTAssertEqual(overlaid.enabledKeys, ["kettlebells", "floor_space"])
        XCTAssertEqual(overlaid.values(for: "dumbbells"), [])
        XCTAssertEqual(overlaid.values(for: "kettlebells"), [35, 53])
        XCTAssertEqual(profile.enabledKeys, ["dumbbells", "kettlebells", "floor_space"])
    }

    func testLoadScaleKeepsTheSwapMark() {
        let workout = Workout(
            title: "Upper strength",
            scheduledDate: .now,
            estimatedMinutes: 40,
            methodologyKey: TrainingMethodology.strength.rawValue,
            loadBias: LoadBias.heavier.rawValue
        )
        let scaled = WorkoutScaler.applyRenderScale(
            slots: render(strengthDay, unavailable: ["bench"]),
            workout: workout,
            profile: homeGarage.excluding(["bench"]),
            movements: movements
        )
        XCTAssertEqual(scaled[2].adaptedLabel, "Swapped · bench taken")
    }

    func testOverlayIsSavedOnTheWorkoutAndNeverChangesTheGym() throws {
        let context = container.mainContext
        let gym = try XCTUnwrap(try context.fetch(FetchDescriptor<Gym>()).first { $0.enabledEquipmentKeys.contains("bench") })
        let before = gym.equipment.map { "\($0.equipmentKey):\($0.enabled)" }.sorted()
        let workout = Workout(title: "Upper strength", scheduledDate: .now, estimatedMinutes: 40, methodologyKey: "strength")
        context.insert(workout)

        try BusyGymService.setUnavailable(["bench", "floor_space", "not_in_gym"], on: workout, gym: gym, context: context)
        XCTAssertEqual(workout.unavailableEquipmentKeys, ["bench"])
        XCTAssertEqual(gym.equipment.map { "\($0.equipmentKey):\($0.enabled)" }.sorted(), before)
        XCTAssertTrue(gym.enabledEquipmentKeys.contains("bench"))

        try BusyGymService.update(keys: ["bench"], taken: [], on: workout, gym: gym, context: context)
        XCTAssertEqual(workout.unavailableEquipmentKeys, [])

        workout.isCompleted = true
        try BusyGymService.setUnavailable(["bench"], on: workout, gym: gym, context: context)
        XCTAssertEqual(workout.unavailableEquipmentKeys, [])
    }

    func testSlotSheetListsShownAndTakenGear() {
        let swapped = render(strengthDay, unavailable: ["bench"])[2]
        XCTAssertEqual(
            SessionOverlay.slotEquipmentKeys(for: swapped, movements: movements, gymKeys: homeGarage.enabledKeys),
            ["bench", "dumbbells"]
        )
        let bodyweight = render([slot(1, "push_up", "Push-up", .press, "3×12")], unavailable: [])[0]
        XCTAssertEqual(
            SessionOverlay.slotEquipmentKeys(for: bodyweight, movements: movements, gymKeys: homeGarage.enabledKeys),
            []
        )
    }

    func testExplanationSaysTakenThisSessionNotGymLacks() {
        let adapted = render(strengthDay, unavailable: ["bench"])
        XCTAssertEqual(
            AdaptationExplanation.note(for: adapted[2], movements: movements, substitutions: substitutions, inventory: homeGarage.enabledKeys),
            "Dumbbell press keeps the press pattern. Taken this session: bench."
        )
        XCTAssertEqual(
            AdaptationExplanation.note(for: adapted[5], movements: movements, substitutions: substitutions, inventory: homeGarage.enabledKeys),
            "V-up keeps the core pattern. This gym has no GHD."
        )
    }

    func testTakenPhrase() {
        XCTAssertEqual(SessionOverlay.takenPhrase(["bench"]), "bench")
        XCTAssertEqual(SessionOverlay.takenPhrase(["barbell", "plates"]), "barbell and plates")
        XCTAssertEqual(SessionOverlay.takenPhrase(["barbell", "plates", "rack"]), "barbell, plates and rack")
        XCTAssertEqual(SessionOverlay.takenPhrase(["ski_erg", "climbing_rope"]), "ski erg and rope")
    }

    // MARK: - Helpers

    private var strengthDay: [WorkoutSlot] {
        [
            slot(1, "back_squat", "Back squat", .squat, "5×5"),
            slot(2, "deadlift", "Deadlift", .hinge, "5×3"),
            slot(3, "bench_press", "Bench press", .press, "5×5"),
            slot(4, "pull_up", "Pull-up", .pull, "4×6"),
            slot(5, "row", "Row", .monostructural, "500 m"),
            slot(6, "ghd_sit_up", "GHD sit-up", .core, "3×15"),
        ]
    }

    private func render(_ slots: [WorkoutSlot], unavailable: [String]) -> [AdaptedSlot] {
        SessionOverlay.render(
            slots: slots,
            profile: homeGarage,
            unavailable: unavailable,
            movements: movements,
            substitutions: substitutions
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
