import XCTest
@testable import Garage

/// Same input table as Android `SetLoggingParityTest.summaryTable`.
final class SetSummaryFormatterTests: XCTestCase {
    private func reps(_ reps: Int?, _ load: Double? = nil, _ unit: String = "lb", done: Bool = true) -> SetEntry {
        SetEntry(kind: .reps, reps: reps, loadValue: load, loadUnit: unit, isCompleted: done)
    }

    private func time(_ seconds: Int) -> SetEntry {
        SetEntry(kind: .time, durationSeconds: seconds, isCompleted: true)
    }

    private func distance(_ meters: Double, _ seconds: Int? = nil) -> SetEntry {
        SetEntry(kind: .distance, durationSeconds: seconds, distanceMeters: meters, isCompleted: true)
    }

    func testSummaryTable() {
        let table: [(String, [SetEntry], String)] = [
            ("same load and reps", [reps(5, 185), reps(5, 185), reps(5, 185)], "3×5 @ 185 lb"),
            ("rising load", [reps(5, 185), reps(5, 195), reps(5, 205)], "185/195/205 lb × 5"),
            ("falling reps", [reps(5, 185), reps(5, 185), reps(4, 185)], "185 lb × 5/5/4"),
            ("bodyweight", [reps(12), reps(12), reps(12)], "3×12"),
            ("bodyweight drop", [reps(12), reps(10), reps(8)], "12/10/8"),
            ("kilograms", [reps(5, 102.5, "kg"), reps(5, 102.5, "kg")], "2×5 @ 102.5 kg"),
            ("mixed units", [reps(5, 100, "kg"), reps(5, 225)], "100 kg × 5, 225 lb × 5"),
            ("load and reps both change", [reps(5, 185), reps(3, 195)], "185 lb × 5, 195 lb × 3"),
            ("load only", [reps(nil, 225)], "225 lb"),
            ("timed sets", [time(45), time(45), time(45)], "3×45 s"),
            ("timed minutes", [time(240), time(240)], "2×4 min"),
            ("duration block", [time(900)], "15:00"),
            ("distance with time", [distance(1000, 222)], "1000 m in 3:42"),
            ("distance repeats", [distance(400), distance(400), distance(400)], "3×400 m"),
            ("mile", [distance(1609.344, 480)], "1 mile in 8:00"),
            ("only done sets count", [reps(5, 185), reps(5, 195, done: false)], "1×5 @ 185 lb"),
            ("nothing done", [reps(5, 185, done: false)], ""),
        ]
        for (name, sets, expected) in table {
            XCTAssertEqual(SetSummaryFormatter.summary(sets), expected, name)
        }
    }

    func testSummaryStaysReadableByTextParsers() throws {
        let text = SetSummaryFormatter.summary([reps(5, 185), reps(5, 195), reps(5, 205)])
        XCTAssertEqual(try XCTUnwrap(SlotValueParser.parseLoad(text)).pounds, 205, accuracy: 0.001)
        XCTAssertEqual(SlotValueParser.parseReps(SetSummaryFormatter.summary([reps(12), reps(12)]))?.count, 12)
        XCTAssertEqual(SlotValueParser.parseTime(SetSummaryFormatter.summary([time(900)]))?.seconds, 900)
    }
}
