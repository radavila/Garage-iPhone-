import SwiftData
import XCTest
@testable import Garage

/// Same input table as Android `BarbellStampParityTest`.
@MainActor
final class BarbellStampTests: XCTestCase {
    private let barbellKeys = ["barbell", "plates", "rack"]

    private let homeGarage = GymInventoryProfile(
        enabledKeys: ["barbell", "plates", "rack", "dumbbells"],
        valuesByKey: ["plates": [2.5, 5, 10, 25, 35, 45], "dumbbells": [10, 15, 20, 25, 30, 35, 40, 45, 50]],
        unitByKey: ["plates": .lb, "dumbbells": .lb, "barbell": .lb]
    )

    private let kgGym = GymInventoryProfile(
        enabledKeys: ["barbell", "plates", "rack"],
        valuesByKey: ["plates": [1.25, 2.5, 5, 10, 15, 20, 25]],
        unitByKey: ["plates": .kg, "barbell": .lb]
    )

    func testBarbellLiftsGetNoPlateSizeStamp() {
        let table: [(String, GymInventoryProfile, String)] = [
            ("5×5 @ RPE 7", homeGarage, "5×5 @ RPE 7"),
            ("5×5 @ RPE 7 · 25 lb", homeGarage, "5×5 @ RPE 7"),
            ("3×5 · 35 lb", homeGarage, "3×5"),
            ("5×5 · 135 lb", homeGarage, "5×5 · 135 lb"),
            ("5×5 · 45 lb", homeGarage, "5×5 · 45 lb"),
            ("5×5 · 10 kg", kgGym, "5×5"),
            ("5×5 · 60 kg", kgGym, "5×5 · 60 kg"),
            ("5×5 · 25 lb", kgGym, "5×5"),
        ]
        for (base, profile, expected) in table {
            XCTAssertEqual(
                PrescriptionTuning.apply(base: base, requiredEquipmentKeys: barbellKeys, profile: profile),
                expected,
                base
            )
        }
    }

    func testHeavierBarsRaiseTheThreshold() {
        let gym = GymInventoryProfile(
            enabledKeys: homeGarage.enabledKeys,
            valuesByKey: homeGarage.valuesByKey.merging(["barbell": [55]]) { $1 },
            unitByKey: homeGarage.unitByKey
        )
        XCTAssertEqual(PrescriptionTuning.apply(base: "5×5 · 45 lb", requiredEquipmentKeys: barbellKeys, profile: gym), "5×5")
    }

    func testFreeWeightStampsAreUnchanged() {
        XCTAssertEqual(
            PrescriptionTuning.apply(base: "4×8", requiredEquipmentKeys: ["dumbbells"], profile: homeGarage),
            "4×8 · 30 lb"
        )
        XCTAssertFalse(PrescriptionTuning.canCarryStamp(requiredEquipmentKeys: barbellKeys))
        XCTAssertTrue(PrescriptionTuning.canCarryStamp(requiredEquipmentKeys: ["dumbbells"]))
    }

    func testLoadBiasNeverStepsABarbellLoadIntoPlateSizes() {
        for bias in [LoadBias.lighter, .heavier] {
            XCTAssertEqual(
                WorkoutScaler.applyLoadBias("5×5 · 135 lb", bias: bias, profile: homeGarage, requiredEquipmentKeys: barbellKeys),
                "5×5 · 135 lb"
            )
        }
    }

    func testRenderDropsAnOldPlateStampFromTheStoredPlan() throws {
        let container = try GarageModelContainer.make(inMemory: true)
        let movements = try container.mainContext.fetch(FetchDescriptor<Movement>())
        let substitutions = try container.mainContext.fetch(FetchDescriptor<MovementSubstitution>())
        let slots = [
            WorkoutSlot(position: 1, movementKey: "back_squat", movementName: "Back squat", pattern: .squat, prescription: "5×5 @ RPE 7 · 25 lb"),
            WorkoutSlot(position: 2, movementKey: "goblet_squat", movementName: "Goblet squat", pattern: .squat, prescription: "4×8"),
        ]
        let adapted = AdaptationEngine.render(slots: slots, profile: homeGarage, movements: movements, substitutions: substitutions)
        XCTAssertEqual(adapted.map(\.prescription), ["5×5 @ RPE 7", "4×8 · 30 lb"])
    }
}
