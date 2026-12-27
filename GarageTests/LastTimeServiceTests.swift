import XCTest
@testable import Garage

final class LastTimeServiceTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    private let locale = Locale(identifier: "en_US")

    private func date(_ day: Int) -> Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = day
        components.hour = 12
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        return calendar.date(from: components)!
    }

    private func snapshot(
        _ movementKey: String,
        day: Int,
        gym: String? = "home",
        workout: String = UUID().uuidString,
        sets: [SetEntry] = [],
        text: String = ""
    ) -> LoggedSlotSnapshot {
        LoggedSlotSnapshot(
            resultId: UUID().uuidString,
            workoutId: workout,
            movementKey: movementKey,
            loggedAt: date(day),
            gymId: gym,
            sets: sets,
            loadText: text
        )
    }

    private func squat(_ load: Double, done: Bool = true) -> [SetEntry] {
        (0..<3).map { _ in SetEntry(kind: .reps, reps: 5, loadValue: load, isCompleted: done) }
    }

    private let names = ["home": "Home Garage", "hotel": "Hotel Downtown"]

    func testMostRecentSameMovementAtAnyGym() throws {
        let history = [
            snapshot("back_squat", day: 12, sets: squat(175)),
            snapshot("back_squat", day: 19, gym: "hotel", sets: squat(185)),
            snapshot("goblet_squat", day: 22, sets: squat(50)),
        ]
        let hint = try XCTUnwrap(LastTimeService.hint(
            movementKey: "back_squat", history: history, activeGymId: "home", gymNames: names
        ))
        XCTAssertEqual(hint.summary, "3×5 @ 185 lb")
        XCTAssertEqual(hint.gymName, "Hotel Downtown")
        XCTAssertFalse(hint.isEstimated)
        XCTAssertEqual(hint.line(locale: locale, timeZone: utc), "Last time: 3×5 @ 185 lb · Hotel Downtown · Dec 19")
        XCTAssertEqual(hint.watchLine, "Last: 3×5 @ 185 lb")
    }

    func testGymNameHiddenAtTheActiveGym() throws {
        let history = [snapshot("back_squat", day: 19, sets: squat(185))]
        let hint = try XCTUnwrap(LastTimeService.hint(
            movementKey: "back_squat", history: history, activeGymId: "home", gymNames: names
        ))
        XCTAssertNil(hint.gymName)
        XCTAssertEqual(hint.line(locale: locale, timeZone: utc), "Last time: 3×5 @ 185 lb · Dec 19")
    }

    func testSkipsTheCurrentWorkoutAndEmptyLogs() throws {
        let history = [
            snapshot("back_squat", day: 10, sets: squat(165)),
            snapshot("back_squat", day: 18, sets: squat(185, done: false)),
            snapshot("back_squat", day: 20, workout: "today", sets: squat(195)),
        ]
        let hint = try XCTUnwrap(LastTimeService.hint(
            movementKey: "back_squat", history: history, activeGymId: "home", gymNames: names,
            excludingWorkoutId: "today"
        ))
        XCTAssertEqual(hint.summary, "3×5 @ 165 lb")
    }

    func testOldTextShowsAsWrittenAndIsMarkedEstimated() throws {
        let history = [snapshot("row", day: 19, text: "3:42")]
        let hint = try XCTUnwrap(LastTimeService.hint(
            movementKey: "row", history: history, activeGymId: "home", gymNames: names
        ))
        XCTAssertEqual(hint.summary, "3:42")
        XCTAssertTrue(hint.isEstimated)
        XCTAssertEqual(hint.sets.first?.durationSeconds, 222)
    }

    func testUnknownMovementHasNoHint() {
        XCTAssertNil(LastTimeService.hint(movementKey: "rope_climb", history: [], activeGymId: nil, gymNames: [:]))
    }
}
