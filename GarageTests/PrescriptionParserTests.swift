import XCTest
@testable import Garage

/// Same input table as Android `SetLoggingParityTest.plannedSetsTable`.
final class PrescriptionParserTests: XCTestCase {
    private struct Row {
        var input: String
        var count: Int
        var kind: SetKind
        var reps: Int? = nil
        var load: Double? = nil
        var unit: String = "lb"
        var seconds: Int? = nil
        var meters: Double? = nil
        var rpe: Double? = nil
    }

    private let table: [Row] = [
        Row(input: "5×5 @ RPE 7", count: 5, kind: .reps, reps: 5, rpe: 7),
        Row(input: "5×3 @ RPE 8", count: 5, kind: .reps, reps: 3, rpe: 8),
        Row(input: "4×8 · 35 lb", count: 4, kind: .reps, reps: 8, load: 35),
        Row(input: "3×10 @ 20 kg", count: 3, kind: .reps, reps: 10, load: 20, unit: "kg"),
        Row(input: "3×12 · 20 in", count: 3, kind: .reps, reps: 12),
        Row(input: "4x6", count: 4, kind: .reps, reps: 6),
        Row(input: "3×45 s", count: 3, kind: .time, seconds: 45),
        Row(input: "8×30 s on / 30 s off", count: 8, kind: .time, seconds: 30),
        Row(input: "5×4 min hard / 2 min easy", count: 5, kind: .time, seconds: 240),
        Row(input: "15 min easy", count: 1, kind: .time, seconds: 900),
        Row(input: "10 min", count: 1, kind: .time, seconds: 600),
        Row(input: "1000 m", count: 1, kind: .distance, meters: 1000),
        Row(input: "500 m / 4 min", count: 1, kind: .distance, meters: 500),
        Row(input: "1 mile", count: 1, kind: .distance, meters: 1609.344),
        Row(input: "Partner choice", count: 1, kind: .reps),
        Row(input: "30×5", count: 1, kind: .reps),
    ]

    func testPlannedSetsTable() {
        for row in table {
            let sets = PrescriptionParser.plannedSets(from: row.input)
            XCTAssertEqual(sets.count, row.count, row.input)
            for set in sets {
                XCTAssertEqual(set.kind, row.kind, row.input)
                XCTAssertEqual(set.reps, row.reps, row.input)
                XCTAssertEqual(set.loadValue, row.load, row.input)
                XCTAssertEqual(set.loadUnit, row.unit, row.input)
                XCTAssertEqual(set.durationSeconds, row.seconds, row.input)
                XCTAssertEqual(set.distanceMeters ?? -1, row.meters ?? -1, accuracy: 0.001, row.input)
                XCTAssertEqual(set.rpe, row.rpe, row.input)
                XCTAssertFalse(set.isCompleted, "Planned rows start not done: \(row.input)")
            }
        }
    }

    func testDefaultUnitFollowsTheGymWhenTextHasNoLoad() {
        let sets = PrescriptionParser.plannedSets(from: "3×12", defaultUnit: .kg)
        XCTAssertEqual(sets.map(\.loadUnit), ["kg", "kg", "kg"])

        let explicit = PrescriptionParser.plannedSets(from: "4×8 · 35 lb", defaultUnit: .kg)
        XCTAssertEqual(explicit.first?.loadUnit, "lb")
    }

    func testPlannedSetsHaveDistinctIds() {
        let sets = PrescriptionParser.plannedSets(from: "5×5")
        XCTAssertEqual(Set(sets.map(\.id)).count, 5)
    }
}
