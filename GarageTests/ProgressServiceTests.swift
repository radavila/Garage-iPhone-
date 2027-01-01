import XCTest
@testable import Garage

/// Same fixtures and expectations as Android `ProgressParityTest`.
final class ProgressServiceTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 18) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    /// Saturday 26 Dec 2026; the current Monday week starts 21 Dec.
    private var now: Date { date(2026, 12, 26, hour: 12) }

    private let gymNames = ["home": "Home Garage", "hotel": "Hotel Downtown"]
    private let barbellKeys: Set<String> = ["back_squat", "deadlift"]

    private func reps(_ count: Int, _ reps: Int, load: Double? = nil, lastRPE: Double? = nil) -> [SetEntry] {
        (0..<count).map { index in
            SetEntry(kind: .reps, reps: reps, loadValue: load, rpe: index == count - 1 ? lastRPE : nil, isCompleted: true)
        }
    }

    private func slot(
        _ id: String, _ key: String, _ name: String, _ pattern: MovementPattern,
        sets: [SetEntry] = [], text: String = "", planned: String? = nil
    ) -> ProgressSlot {
        ProgressSlot(
            id: id, position: 1, movementKey: key, movementName: name, pattern: pattern.rawValue,
            plannedMovementKey: planned, loadText: text.isEmpty ? SetSummaryFormatter.summary(sets) : text, sets: sets
        )
    }

    private var sessions: [ProgressSession] {
        [
            ProgressSession(id: "s1", workoutId: "w1", title: "Squat + press", loggedAt: date(2026, 12, 21), gymId: "home", slots: [
                slot("s1a", "back_squat", "Back squat", .squat, sets: reps(3, 5, load: 205, lastRPE: 8), planned: "back_squat"),
                slot("s1b", "row", "Row", .monostructural,
                     sets: [SetEntry(kind: .distance, durationSeconds: 230, distanceMeters: 1000, isCompleted: true)], planned: "row"),
            ]),
            ProgressSession(id: "s2", workoutId: "w2", title: "Hotel session", loggedAt: date(2026, 12, 14), gymId: "hotel", slots: [
                slot("s2a", "goblet_squat", "Goblet squat", .squat, sets: reps(3, 10, load: 50), planned: "back_squat"),
                slot("s2b", "run", "Run", .monostructural,
                     sets: [SetEntry(kind: .distance, durationSeconds: 540, distanceMeters: 1609.344, isCompleted: true)], planned: "row"),
            ]),
            ProgressSession(id: "s3", workoutId: "w3", title: "Squat + pull", loggedAt: date(2026, 12, 7), gymId: "home", slots: [
                slot("s3a", "back_squat", "Back squat", .squat, sets: reps(3, 5, load: 200), planned: "back_squat"),
                slot("s3b", "pull_up", "Pull-up", .pull, sets: [8, 7, 6].map {
                    SetEntry(kind: .reps, reps: $0, isCompleted: true)
                }, planned: "pull_up"),
            ]),
            ProgressSession(id: "s4", workoutId: "w4", title: "Strength", loggedAt: date(2026, 11, 2), gymId: nil, slots: [
                slot("s4a", "back_squat", "Back squat", .squat, text: "3×5 @ 185 lb"),
                slot("s4b", "row", "Row", .monostructural, text: "3:58"),
            ]),
            ProgressSession(id: "s5", workoutId: "w5", title: "Hinge", loggedAt: date(2026, 10, 26), gymId: "gone", slots: [
                slot("s5a", "deadlift", "Deadlift", .hinge, sets: reps(3, 5, load: 275), planned: "deadlift"),
            ]),
            ProgressSession(id: "s6", workoutId: "w6", title: "Hinge", loggedAt: date(2026, 6, 1), gymId: "home", slots: [
                slot("s6a", "deadlift", "Deadlift", .hinge, sets: reps(1, 5, load: 225), planned: "deadlift"),
            ]),
        ]
    }

    private func ids(_ filter: ProgressFilter) -> [String] {
        ProgressService.apply(filter, to: sessions, knownGymIds: Set(gymNames.keys), now: now, calendar: calendar).map(\.id)
    }

    func testGymFilterIncludesDeletedAndUnknownGyms() {
        XCTAssertEqual(ids(ProgressFilter(gym: .all, range: .all)), ["s1", "s2", "s3", "s4", "s5", "s6"])
        XCTAssertEqual(ids(ProgressFilter(gym: .gym("home"), range: .all)), ["s1", "s3", "s6"])
        XCTAssertEqual(ids(ProgressFilter(gym: .gym("hotel"), range: .all)), ["s2"])
        XCTAssertEqual(ids(ProgressFilter(gym: .deleted, range: .all)), ["s5"])
        XCTAssertEqual(ids(ProgressFilter(gym: .unknown, range: .all)), ["s4"])
    }

    func testGymOptionsAddDeletedAndUnknownOnlyWhenNeeded() {
        XCTAssertEqual(
            ProgressService.gymOptions(sessions: sessions, gymNames: gymNames).map(\.label),
            ["All gyms", "Home Garage", "Hotel Downtown", "Deleted gym", "Unknown gym"]
        )
        XCTAssertEqual(
            ProgressService.gymOptions(sessions: Array(sessions.prefix(3)), gymNames: gymNames).map(\.label),
            ["All gyms", "Home Garage", "Hotel Downtown"]
        )
        XCTAssertEqual(ProgressService.gymLabel("gone", gymNames: gymNames), "Deleted gym")
        XCTAssertEqual(ProgressService.gymLabel(nil, gymNames: gymNames), "Unknown gym")
    }

    func testRangesStartOnMondayWeeksAndCalendarMonths() {
        XCTAssertEqual(ids(ProgressFilter(range: .eightWeeks)), ["s1", "s2", "s3", "s4"])
        XCTAssertEqual(ids(ProgressFilter(range: .sixMonths)), ["s1", "s2", "s3", "s4", "s5"])
        XCTAssertEqual(ProgressRange.eightWeeks.start(now: now, calendar: calendar), date(2026, 11, 2, hour: 0))
    }

    func testPatternFilterKeepsOnlyMatchingSlots() {
        let hinge = ProgressService.apply(
            ProgressFilter(range: .all, pattern: .hinge), to: sessions,
            knownGymIds: Set(gymNames.keys), now: now, calendar: calendar
        )
        XCTAssertEqual(hinge.map(\.id), ["s5", "s6"])
        let conditioning = ProgressService.apply(
            ProgressFilter(range: .all, pattern: .monostructural), to: sessions,
            knownGymIds: Set(gymNames.keys), now: now, calendar: calendar
        )
        XCTAssertEqual(conditioning.map(\.id), ["s1", "s2", "s4"])
        XCTAssertEqual(conditioning.map(\.slots.count), [1, 1, 1])
    }

    func testBoardRecordsAndOrder() {
        let board = ProgressService.board(sessions, barbellKeys: barbellKeys)
        XCTAssertEqual(board.map(\.movementKey), ["back_squat", "row", "goblet_squat", "run", "pull_up", "deadlift"])

        let squat = board[0]
        XCTAssertEqual(squat.bestLoad?.text, "205 lb")
        XCTAssertEqual(squat.bestOneRepMax?.text, "253 lb")
        XCTAssertEqual(squat.mostReps?.text, "5 × 205 lb")
        XCTAssertEqual(squat.entryCount, 3)
        XCTAssertEqual(squat.bestLoad?.isEstimated, false)

        let goblet = board.first { $0.movementKey == "goblet_squat" }
        XCTAssertNil(goblet?.bestOneRepMax)
        XCTAssertEqual(goblet?.bestLoad?.text, "50 lb")
        XCTAssertEqual(goblet?.mostReps?.text, "10 × 50 lb")

        let pullUp = board.first { $0.movementKey == "pull_up" }
        XCTAssertNil(pullUp?.bestLoad)
        XCTAssertEqual(pullUp?.mostReps?.text, "8 reps")

        XCTAssertEqual(board.first { $0.movementKey == "row" }?.fastestTime?.text, "3:50 · 1000 m")
        XCTAssertEqual(board.first { $0.movementKey == "run" }?.fastestTime?.text, "9:00 · 1 mile")
        XCTAssertEqual(board.first { $0.movementKey == "deadlift" }?.bestOneRepMax?.text, "321 lb")
    }

    func testLegacyRowsAreMarkedEstimated() {
        let unknown = ProgressService.apply(
            ProgressFilter(gym: .unknown, range: .all), to: sessions,
            knownGymIds: Set(gymNames.keys), now: now, calendar: calendar
        )
        let board = ProgressService.board(unknown, barbellKeys: barbellKeys)
        let squat = board.first { $0.movementKey == "back_squat" }
        XCTAssertEqual(squat?.bestLoad?.text, "185 lb")
        XCTAssertEqual(squat?.bestLoad?.isEstimated, true)
        XCTAssertEqual(squat?.bestOneRepMax?.isEstimated, true)
        XCTAssertEqual(board.first { $0.movementKey == "row" }?.fastestTime?.text, "3:58")

        let lines = ProgressService.topLines(unknown[0])
        XCTAssertEqual(lines.map(\.summary), ["3×5 @ 185 lb", "3:58"])
        XCTAssertEqual(lines.map(\.isFromNotes), [true, true])
    }

    func testAdaptedOnlyWhenThePlannedMovementDiffers() {
        XCTAssertTrue(sessions[1].slots[0].isAdapted)
        XCTAssertFalse(sessions[0].slots[0].isAdapted)
        XCTAssertFalse(sessions[3].slots[0].isAdapted)
    }

    func testHistoryGroupsByMondayWeekNewestFirst() {
        let groups = ProgressService.history(sessions, calendar: calendar)
        XCTAssertEqual(groups.map(\.weekStart), [
            date(2026, 12, 21, hour: 0), date(2026, 12, 14, hour: 0), date(2026, 12, 7, hour: 0),
            date(2026, 11, 2, hour: 0), date(2026, 10, 26, hour: 0), date(2026, 6, 1, hour: 0),
        ])
        XCTAssertEqual(groups.first?.sessions.map(\.id), ["s1"])
    }

    func testWeeklyVolumeBucketsOnMondayWeeks() {
        let filtered = ProgressService.apply(
            ProgressFilter(range: .eightWeeks), to: sessions,
            knownGymIds: Set(gymNames.keys), now: now, calendar: calendar
        )
        let weeks = ProgressService.weeklyVolume(
            filtered, start: ProgressRange.eightWeeks.start(now: now, calendar: calendar), now: now, calendar: calendar
        )
        XCTAssertEqual(weeks.count, 8)
        XCTAssertEqual(weeks.first?.weekStart, date(2026, 11, 2, hour: 0))
        XCTAssertEqual(weeks.last?.weekStart, date(2026, 12, 21, hour: 0))
        XCTAssertEqual(weeks[7].setsByPattern, ["squat": 3, "monostructural": 1])
        XCTAssertEqual(weeks[6].setsByPattern, ["squat": 3, "monostructural": 1])
        XCTAssertEqual(weeks[5].setsByPattern, ["squat": 3, "pull": 3])
        XCTAssertEqual(weeks[0].setsByPattern, ["squat": 3, "monostructural": 1])
        XCTAssertEqual(weeks[1].total, 0)
    }

    func testWeeklyRPEAveragesLoggedEffortByMondayWeek() {
        let filtered = ProgressService.apply(
            ProgressFilter(range: .eightWeeks), to: sessions,
            knownGymIds: Set(gymNames.keys), now: now, calendar: calendar
        )
        let weeks = ProgressService.weeklyRPE(
            filtered, start: ProgressRange.eightWeeks.start(now: now, calendar: calendar), now: now, calendar: calendar
        )
        XCTAssertEqual(weeks.count, 8)
        XCTAssertEqual(weeks.last?.weekStart, date(2026, 12, 21, hour: 0))
        XCTAssertEqual(weeks.last?.average ?? 0, 8, accuracy: 0.001)
        XCTAssertEqual(weeks.last?.setCount, 1)
        XCTAssertNil(weeks[6].average)
        XCTAssertEqual(weeks[6].setCount, 0)
    }

    func testRPEByMovementIgnoresSetsWithoutEffort() {
        let rows = ProgressService.rpeByMovement(sessions)
        XCTAssertEqual(rows.map(\.movementKey), ["back_squat"])
        XCTAssertEqual(rows.first?.average ?? 0, 8, accuracy: 0.001)
        XCTAssertEqual(rows.first?.setCount, 1)
        XCTAssertTrue(ProgressService.rpeByMovement([]).isEmpty)
    }

    func testWeeklyVolumeIsCappedForAllTime() {
        let weeks = ProgressService.weeklyVolume(sessions, start: nil, now: now, calendar: calendar)
        XCTAssertEqual(weeks.count, ProgressService.maxVolumeWeeks)
        XCTAssertEqual(weeks.last?.weekStart, date(2026, 12, 21, hour: 0))
    }

    func testWeekSummaryUsesThisWeekAndMeasuredTimeOnly() {
        let planned = [
            ProgressPlannedDay(scheduledDate: date(2026, 12, 21, hour: 0), isRestDay: false, isCompleted: true),
            ProgressPlannedDay(scheduledDate: date(2026, 12, 22, hour: 0), isRestDay: true, isCompleted: false),
            ProgressPlannedDay(scheduledDate: date(2026, 12, 23, hour: 0), isRestDay: false, isCompleted: false),
            ProgressPlannedDay(scheduledDate: date(2026, 12, 24, hour: 0), isRestDay: false, isCompleted: false),
            ProgressPlannedDay(scheduledDate: date(2026, 12, 14, hour: 0), isRestDay: false, isCompleted: true),
        ]
        let summary = ProgressService.weekSummary(sessions: sessions, planned: planned, now: now, calendar: calendar)
        XCTAssertEqual(summary, ProgressWeekSummary(sessionsDone: 1, sessionsPlanned: 3, completedSets: 4, conditioningMinutes: 4))
    }

    func testMovementDetailPicksAMetricPerMovement() {
        let squat = ProgressService.detail(movementKey: "back_squat", sessions: sessions, barbellKeys: barbellKeys)
        XCTAssertEqual(squat?.metric, .estimatedOneRepMax)
        XCTAssertEqual(squat?.points.map(\.id), ["s4a", "s3a", "s1a"])
        XCTAssertEqual(squat?.points.map(\.isEstimated), [true, false, false])
        XCTAssertEqual(squat?.points.last?.value ?? 0, 252.8333, accuracy: 0.001)
        XCTAssertEqual(squat?.recent.map(\.sessionId), ["s1", "s3", "s4"])
        XCTAssertEqual(squat?.unit, .lb)

        XCTAssertEqual(ProgressService.detail(movementKey: "goblet_squat", sessions: sessions, barbellKeys: barbellKeys)?.metric, .topSetLoad)
        let pullUp = ProgressService.detail(movementKey: "pull_up", sessions: sessions, barbellKeys: barbellKeys)
        XCTAssertEqual(pullUp?.metric, .bestReps)
        XCTAssertEqual(pullUp?.points.map(\.value), [8])
        let row = ProgressService.detail(movementKey: "row", sessions: sessions, barbellKeys: barbellKeys)
        XCTAssertEqual(row?.metric, .time)
        XCTAssertEqual(row?.points.map(\.value), [238, 230])
        XCTAssertEqual(row?.valueText(230), "3:50")
        XCTAssertNil(ProgressService.detail(movementKey: "missing", sessions: sessions, barbellKeys: barbellKeys))
    }

    func testRecentListIsLimitedToTen() {
        let many = (0..<12).map { index in
            ProgressSession(
                id: "m\(index)", workoutId: "w", title: "Squat", loggedAt: date(2026, 12, 1 + index), gymId: "home",
                slots: [slot("m\(index)a", "back_squat", "Back squat", .squat, sets: reps(1, 5, load: 100 + Double(index)))]
            )
        }
        let detail = ProgressService.detail(movementKey: "back_squat", sessions: many, barbellKeys: barbellKeys)
        XCTAssertEqual(detail?.recent.count, 10)
        XCTAssertEqual(detail?.recent.first?.sessionId, "m11")
        XCTAssertEqual(detail?.points.count, 12)
    }
}
