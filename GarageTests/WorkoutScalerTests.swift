import XCTest
@testable import Garage

final class WorkoutScalerTests: XCTestCase {
    func testMethodologyAndFitnessLabelsMatchAndroid() {
        XCTAssertEqual(
            TrainingMethodology.allCases.map(\.label),
            ["Strength", "Hypertrophy", "Power", "General conditioning", "Endurance", "HIIT · fat loss"]
        )
        XCTAssertEqual(TrainingMethodology.default, .generalConditioning)
        XCTAssertEqual(FitnessLevel.allCases.map(\.label), ["Starting", "Building", "Training", "Advanced"])
        XCTAssertEqual(FitnessLevel.default, .training)
    }

    func testTrainingKeepsBlueprintMinutesAndStartingShortensThem() {
        XCTAssertEqual(WorkoutScaler.scaleMinutes(40, fitness: .training), 40)
        XCTAssertEqual(WorkoutScaler.scaleMinutes(40, fitness: .starting), 32)

        let starting = WorkoutScaler.applyFitness("5×5 @ RPE 7", fitness: .starting)
        XCTAssertTrue(starting.hasPrefix("4×5"), starting)
        XCTAssertTrue(starting.contains("RPE 6"), starting)
    }

    func testTimeBiasIsOneBoundedStepAndSeparateFromLoggedDomain() {
        XCTAssertEqual(WorkoutScaler.applyTimeBias(minutes: 40, bias: .shorter), 32)
        XCTAssertEqual(WorkoutScaler.applyTimeBias(minutes: 40, bias: .longer), 48)
        XCTAssertEqual(WorkoutScaler.applyTimeBias("15 min easy", bias: .shorter), "12 min easy")
        XCTAssertEqual(ScalingEvaluator.timeFit(plannedMinutes: 40, durationSeconds: 40 * 60), .matched)
        XCTAssertEqual(ScalingEvaluator.timeFit(plannedMinutes: 40, durationSeconds: nil), .unknown)
    }

    func testHeavierLoadSnapsToStoredGymValueAndDoesNotInventGear() {
        let profile = GymInventoryProfile(
            enabledKeys: ["dumbbells"],
            valuesByKey: ["dumbbells": [10, 15, 20, 25]],
            unitByKey: ["dumbbells": .lb]
        )
        let heavier = WorkoutScaler.applyLoadBias(
            "4×8 · 20 lb",
            bias: .heavier,
            profile: profile,
            requiredEquipmentKeys: ["dumbbells"]
        )
        XCTAssertEqual(heavier, "4×8 · 25 lb")

        let noGear = WorkoutScaler.applyLoadBias(
            "4×8",
            bias: .heavier,
            profile: .empty,
            requiredEquipmentKeys: ["dumbbells"]
        )
        XCTAssertEqual(noGear, "4×8")
    }
}
