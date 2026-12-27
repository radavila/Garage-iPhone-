import XCTest
@testable import Garage

/// Same input table as Android `SetLoggingParityTest.legacyTable`.
final class LegacyLoadInterpreterTests: XCTestCase {
    private struct Row {
        var input: String
        var count: Int
        var kind: SetKind? = nil
        var reps: Int? = nil
        var load: Double? = nil
        var unit: String = "lb"
        var seconds: Int? = nil
        var meters: Double? = nil
        var rpe: Double? = nil
    }

    private let table: [Row] = [
        Row(input: "3×5 @ 185 lb", count: 3, kind: .reps, reps: 5, load: 185),
        Row(input: "185 lb × 5", count: 1, kind: .reps, reps: 5, load: 185),
        Row(input: "225 lb", count: 1, kind: .reps, load: 225),
        Row(input: "30 kg", count: 1, kind: .reps, load: 30, unit: "kg"),
        Row(input: "3:42", count: 1, kind: .time, seconds: 222),
        Row(input: "3×12", count: 3, kind: .reps, reps: 12),
        Row(input: "3×45 s", count: 3, kind: .time, seconds: 45),
        Row(input: "5×5 @ RPE 7", count: 5, kind: .reps, reps: 5, rpe: 7),
        Row(input: "4×8 · 35 lb", count: 4, kind: .reps, reps: 8, load: 35),
        Row(input: "15 min easy", count: 1, kind: .time, seconds: 900),
        Row(input: "1000 m in 3:45", count: 1, kind: .distance, seconds: 225, meters: 1000),
        Row(input: "12", count: 1, kind: .reps, reps: 12),
        Row(input: "strong pace", count: 0),
        Row(input: "", count: 0),
        Row(input: "185x5", count: 0),
    ]

    func testLegacyTable() {
        for row in table {
            let sets = LegacyLoadInterpreter.interpret(row.input)
            XCTAssertEqual(sets.count, row.count, row.input)
            for set in sets {
                XCTAssertEqual(set.kind, row.kind, row.input)
                XCTAssertEqual(set.reps, row.reps, row.input)
                XCTAssertEqual(set.loadValue, row.load, row.input)
                XCTAssertEqual(set.loadUnit, row.unit, row.input)
                XCTAssertEqual(set.durationSeconds, row.seconds, row.input)
                XCTAssertEqual(set.distanceMeters, row.meters, row.input)
                XCTAssertEqual(set.rpe, row.rpe, row.input)
                XCTAssertTrue(set.isCompleted, row.input)
            }
        }
    }

    func testSlashedLoadsBecomeOneSetEach() {
        let sets = LegacyLoadInterpreter.interpret("185/195/205 lb × 5")
        XCTAssertEqual(sets.compactMap(\.loadValue), [185, 195, 205])
        XCTAssertEqual(sets.compactMap(\.reps), [5, 5, 5])
    }

    func testEffectiveSetsPreferCompletedRowsOverText() {
        let rows = [SetEntry(kind: .reps, reps: 5, loadValue: 195, isCompleted: true)]
        let fromRows = EffectiveSets.resolve(sets: rows, loadText: "185 lb")
        XCTAssertFalse(fromRows.isEstimated)
        XCTAssertEqual(fromRows.sets.first?.loadValue, 195)

        let notDone = [SetEntry(kind: .reps, reps: 5, loadValue: 195, isCompleted: false)]
        let fromText = EffectiveSets.resolve(sets: notDone, loadText: "185 lb")
        XCTAssertTrue(fromText.isEstimated)
        XCTAssertEqual(fromText.sets.first?.loadValue, 185)
    }
}
