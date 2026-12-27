import XCTest
@testable import Garage

/// Same table as Android `ProgressParityTest.oneRepMaxTable`.
final class OneRepMaxEstimatorTests: XCTestCase {
    private struct Row {
        var load: Double?
        var unit: String = "lb"
        var reps: Int
        var rpe: Double? = nil
        var done: Bool = true
        var barbell: Bool = true
        var expected: Double?
    }

    private let table: [Row] = [
        Row(load: 185, reps: 5, expected: 215.8333),
        Row(load: 185, reps: 5, rpe: 8, expected: 228.1667),
        Row(load: 225, reps: 1, expected: 225),
        Row(load: 225, reps: 1, rpe: 9, expected: 240),
        Row(load: 135, reps: 10, expected: 180),
        Row(load: 135, reps: 12, expected: nil),
        Row(load: 185, reps: 0, expected: nil),
        Row(load: 100, unit: "kg", reps: 3, expected: 110),
        Row(load: 100, reps: 5, rpe: 6, expected: 130),
        Row(load: 185, reps: 5, done: false, expected: nil),
        Row(load: 50, reps: 10, barbell: false, expected: nil),
        Row(load: nil, reps: 5, expected: nil),
    ]

    func testEpleyTable() {
        for row in table {
            let set = SetEntry(kind: .reps, reps: row.reps, loadValue: row.load, loadUnit: row.unit, rpe: row.rpe, isCompleted: row.done)
            let estimate = OneRepMaxEstimator.estimate(set, isBarbell: row.barbell)
            if let expected = row.expected {
                XCTAssertEqual(estimate?.value ?? -1, expected, accuracy: 0.001, "\(row)")
                XCTAssertEqual(estimate?.unit.rawValue, row.unit)
            } else {
                XCTAssertNil(estimate, "\(row)")
            }
        }
    }

    func testRepsInReserveIsCappedAtFour() {
        XCTAssertEqual(OneRepMaxEstimator.effectiveReps(reps: 5, rpe: 8), 7)
        XCTAssertEqual(OneRepMaxEstimator.effectiveReps(reps: 5, rpe: 5), 9)
        XCTAssertEqual(OneRepMaxEstimator.effectiveReps(reps: 5, rpe: nil), 5)
    }

    func testBestComparesInPoundsAndRoundsTheLabel() {
        let sets = [
            SetEntry(kind: .reps, reps: 5, loadValue: 185, isCompleted: true),
            SetEntry(kind: .reps, reps: 3, loadValue: 205, isCompleted: true),
            SetEntry(kind: .reps, reps: 2, loadValue: 100, loadUnit: "kg", isCompleted: true),
        ]
        let best = OneRepMaxEstimator.best(sets, isBarbell: true)
        XCTAssertEqual(best?.unit, .kg)
        XCTAssertEqual(best?.text, "107 kg")
        XCTAssertNil(OneRepMaxEstimator.best(sets, isBarbell: false))
    }
}
