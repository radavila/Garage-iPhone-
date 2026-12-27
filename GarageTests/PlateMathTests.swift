import XCTest
@testable import Garage

/// Same input table as Android `GuidedSessionParityTest`.
final class PlateMathTests: XCTestCase {
    private let defaultPlates: [Double] = [2.5, 5, 10, 25, 35, 45]
    private let kgPlates: [Double] = [1.25, 2.5, 5, 10, 15, 20, 25]

    private func profile(
        bars: [Double] = [],
        barUnit: EquipmentAttributeUnit = .lb,
        plates: [Double]? = nil,
        plateUnit: EquipmentAttributeUnit = .lb,
        bumpers: [Double]? = nil
    ) -> GymInventoryProfile {
        var keys: Set<String> = ["barbell", "rack"]
        var values: [String: [Double]] = [:]
        var units: [String: EquipmentAttributeUnit] = ["barbell": barUnit]
        if !bars.isEmpty { values["barbell"] = bars }
        if let plates {
            keys.insert("plates")
            values["plates"] = plates
            units["plates"] = plateUnit
        }
        if let bumpers {
            keys.insert("bumper_plates")
            values["bumper_plates"] = bumpers
            units["bumper_plates"] = plateUnit
        }
        return GymInventoryProfile(enabledKeys: keys, valuesByKey: values, unitByKey: units)
    }

    private func solve(_ target: Double, _ profile: GymInventoryProfile, unit: WeightUnit = .lb) -> PlateMathResult {
        PlateMath.solve(target: target, inventory: PlateInventory.from(profile: profile, unit: unit)!)
    }

    func testDefaultPlatesOnA45PoundBar() {
        let gym = profile(plates: defaultPlates)
        let table: [(Double, [Double], String)] = [
            (185, [45, 25], "Per side: 45 + 25 · bar 45 lb"),
            (225, [45, 45], "Per side: 45 + 45 · bar 45 lb"),
            (135, [45], "Per side: 45 · bar 45 lb"),
            (95, [25], "Per side: 25 · bar 45 lb"),
            (100, [25, 2.5], "Per side: 25 + 2.5 · bar 45 lb"),
            (45, [], "Just the bar · 45 lb"),
        ]
        for (target, perSide, hint) in table {
            let result = solve(target, gym)
            XCTAssertEqual(result.exact?.perSide, perSide, "\(target)")
            XCTAssertEqual(result.exact?.bar, 45, "\(target)")
            XCTAssertEqual(result.exact?.total, target, "\(target)")
            XCTAssertEqual(result.hint, hint, "\(target)")
        }
    }

    func testKilogramGymUsesTheDefault20KilogramBar() {
        let result = solve(100, profile(plates: kgPlates, plateUnit: .kg), unit: .kg)
        XCTAssertEqual(result.exact?.bar, 20)
        XCTAssertEqual(result.exact?.perSide, [25, 15])
        XCTAssertEqual(result.hint, "Per side: 25 + 15 · bar 20 kg")
    }

    func testUnreachableTargetSnapsToNearestTotals() {
        let result = solve(182.5, profile(plates: defaultPlates))
        XCTAssertNil(result.exact)
        XCTAssertEqual(result.below?.total, 180)
        XCTAssertEqual(result.below?.perSide, [45, 10, 10, 2.5])
        XCTAssertEqual(result.above?.total, 185)
        XCTAssertEqual(result.closest?.total, 180)
        XCTAssertEqual(result.hint, "Closest here: 180 lb or 185 lb")
    }

    func testLimitedPlateSetsNeverUseUnlistedSizes() {
        let result = solve(160, profile(plates: [45, 25]))
        XCTAssertNil(result.exact)
        XCTAssertEqual(result.below?.total, 145)
        XCTAssertEqual(result.below?.perSide, [25, 25])
        XCTAssertEqual(result.above?.total, 185)
        XCTAssertEqual(result.above?.perSide, [45, 25])

        let sixty = solve(165, profile(plates: [25, 35, 45]))
        XCTAssertEqual(sixty.exact?.perSide, [35, 25])
    }

    func testEmptyBarWeightsReadAsTheDefaultBar() {
        XCTAssertEqual(PlateInventory.from(profile: profile(plates: defaultPlates), unit: .lb)?.bars, [45])
        XCTAssertEqual(PlateInventory.from(profile: profile(plates: kgPlates, plateUnit: .kg), unit: .kg)?.bars, [20])
        XCTAssertEqual(PlateInventory.from(profile: profile(), unit: .lb)?.bars, [45])
    }

    func testMissingPlatesGiveBarOnlyLoads() {
        let gym = profile()
        XCTAssertEqual(PlateInventory.from(profile: gym, unit: .lb)?.plates, [])
        let heavy = solve(95, gym)
        XCTAssertNil(heavy.exact)
        XCTAssertEqual(heavy.below, PlateLoad(bar: 45, perSide: [], total: 45))
        XCTAssertNil(heavy.above)
        XCTAssertEqual(heavy.hint, "Closest here: 45 lb")
        XCTAssertEqual(solve(45, gym).hint, "Just the bar · 45 lb")
    }

    func testNoBarbellMeansNoPlateMath() {
        let noBar = GymInventoryProfile(enabledKeys: ["plates", "dumbbells"], valuesByKey: ["plates": defaultPlates], unitByKey: [:])
        XCTAssertNil(PlateInventory.from(profile: noBar, unit: .lb))
        XCTAssertNil(PlateInventory.from(profile: profile(plates: defaultPlates).excluding(["barbell"]), unit: .lb))
    }

    func testTakenPlatesAreNotUsed() {
        let gym = profile(plates: defaultPlates).excluding(["plates"])
        XCTAssertEqual(PlateInventory.from(profile: gym, unit: .lb)?.plates, [])
    }

    func testBumperPlatesJoinThePlateSizes() {
        let inventory = PlateInventory.from(profile: profile(plates: [45, 25], bumpers: [10, 45]), unit: .lb)
        XCTAssertEqual(inventory?.plates, [45, 25, 10])
        XCTAssertEqual(solve(115, profile(plates: [45, 25], bumpers: [10, 45])).exact?.perSide, [25, 10])
    }

    func testSeveralBarsPreferTheHeaviestThatBuildsTheTarget() {
        let gym = profile(bars: [35, 45], plates: defaultPlates)
        XCTAssertEqual(PlateInventory.from(profile: gym, unit: .lb)?.bars, [45, 35])
        XCTAssertEqual(solve(135, gym).exact?.bar, 45)
        XCTAssertEqual(solve(35, gym).exact, PlateLoad(bar: 35, perSide: [], total: 35))
    }

    func testBarWeightsAreAWeightSetThatStaysEmptyByDefault() {
        XCTAssertEqual(EquipmentAttributeDefaults.kind(for: "barbell"), .weightSet)
        XCTAssertEqual(EquipmentAttributeDefaults.editorTitle(for: "barbell"), "Bar weights")
        XCTAssertTrue(EquipmentAttributeDefaults.suggestedValues(for: "barbell", plateUnit: .lb) == (.lb, [45]))
        XCTAssertTrue(EquipmentAttributeDefaults.suggestedValues(for: "barbell", plateUnit: .kg) == (.kg, [20]))
        let row = GymEquipment(equipmentKey: "barbell")
        row.ensureDefaultAttributesIfNeeded()
        XCTAssertEqual(row.attributeValues, [])
    }

    func testPlatesNotTheBarDecideTheLoadUnit() {
        let gym = profile(barUnit: .lb, plates: kgPlates, plateUnit: .kg)
        XCTAssertEqual(LogDraftBuilder.defaultUnit(requiredEquipmentKeys: ["barbell", "plates", "rack"], profile: gym), .kg)
    }

    func testKilogramPlatesConvertForAPoundTarget() {
        let inventory = PlateInventory.from(profile: profile(bars: [20], barUnit: .kg, plates: [20, 10], plateUnit: .kg), unit: .lb)
        XCTAssertEqual(inventory?.bars, [44.09])
        XCTAssertEqual(inventory?.plates, [44.09, 22.05])
    }
}
