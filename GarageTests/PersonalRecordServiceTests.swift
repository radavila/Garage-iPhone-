import XCTest
@testable import Garage

final class PersonalRecordServiceTests: XCTestCase {
    private func sets(_ pairs: [(reps: Int?, load: Double?)], unit: String = "lb", done: Bool = true) -> [SetEntry] {
        pairs.map { SetEntry(kind: .reps, reps: $0.reps, loadValue: $0.load, loadUnit: unit, isCompleted: done) }
    }

    private func records(
        current: [SetEntry] = [],
        currentText: String = "",
        prior: [(sets: [SetEntry], text: String)]
    ) -> [PersonalRecord] {
        SlotRecordRules.records(
            current: EffectiveSets.resolve(sets: current, loadText: currentText),
            prior: prior.map { EffectiveSets.resolve(sets: $0.sets, loadText: $0.text) },
            slotId: "slot",
            movementName: "Back squat"
        )
    }

    func testFirstLogIsABaseline() {
        XCTAssertTrue(records(current: sets([(5, 185)]), prior: []).isEmpty)
    }

    func testSetsBeatTextOnTheSameSlot() {
        let found = records(
            current: sets([(5, 195)]),
            currentText: "185 lb",
            prior: [(sets([(5, 190)]), "")]
        )
        XCTAssertEqual(found.map(\.kind), [.load])
        XCTAssertEqual(found.first?.newValue, "195 lb")
        XCTAssertEqual(found.first?.previousBest, "190 lb")
    }

    func testLegacyTextIsTheFallbackForOlderLogs() {
        let found = records(current: sets([(5, 195)]), prior: [([], "3×5 @ 185 lb")])
        XCTAssertEqual(found.first { $0.kind == .load }?.previousBest, "185 lb")
    }

    func testRepsRecordCountsOnlyAtOrAboveThePreviousBestLoad() {
        let more = records(current: sets([(6, 185)]), prior: [(sets([(5, 185)]), "")])
        XCTAssertEqual(more.map(\.kind), [.reps])
        XCTAssertEqual(more.first?.newValue, "6 × 185 lb")
        XCTAssertEqual(more.first?.previousBest, "5 × 185 lb")

        let lighter = records(current: sets([(8, 175)]), prior: [(sets([(5, 185)]), "")])
        XCTAssertTrue(lighter.isEmpty)
    }

    func testUnloadedRepsCompareMostReps() {
        let found = records(current: sets([(15, nil), (12, nil)]), prior: [([], "3×12")])
        XCTAssertEqual(found.map(\.kind), [.reps])
        XCTAssertEqual(found.first?.newValue, "15")
        XCTAssertEqual(found.first?.previousBest, "12")
    }

    func testKilogramsCompareInPounds() {
        let found = records(current: sets([(3, 100)], unit: "kg"), prior: [(sets([(3, 215)]), "")])
        XCTAssertEqual(found.first?.newValue, "100 kg")
        XCTAssertEqual(found.first?.previousBest, "215 lb")
    }

    func testFastestTimeOverTheSameDistance() {
        let row = { (seconds: Int, meters: Double) in
            [SetEntry(kind: .distance, durationSeconds: seconds, distanceMeters: meters, isCompleted: true)]
        }
        let faster = records(current: row(222, 1000), prior: [(row(230, 1000), "")])
        XCTAssertEqual(faster.map(\.kind), [.time])
        XCTAssertEqual(faster.first?.newValue, "3:42")
        XCTAssertEqual(faster.first?.previousBest, "3:50")

        XCTAssertTrue(records(current: row(222, 1000), prior: [(row(110, 500), "")]).isEmpty)

        let legacy = records(current: row(222, 1000), prior: [([], "3:50")])
        XCTAssertEqual(legacy.first?.previousBest, "3:50")
    }

    func testSetsNotMarkedDoneDoNotCount() {
        XCTAssertTrue(records(current: sets([(5, 225)], done: false), prior: [(sets([(5, 185)]), "")]).isEmpty)
    }
}
