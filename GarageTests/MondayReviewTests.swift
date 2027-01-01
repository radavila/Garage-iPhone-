import XCTest
@testable import Garage

final class MondayReviewTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 8) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    /// Monday 28 Dec 2026. Last week starts 21 Dec.
    private var monday: Date { date(2026, 12, 28) }

    private func reps(_ count: Int, _ reps: Int, load: Double, rpe: Double? = nil) -> [SetEntry] {
        (0..<count).map { index in
            SetEntry(kind: .reps, reps: reps, loadValue: load, rpe: index == count - 1 ? rpe : nil, isCompleted: true)
        }
    }

    private func slot(_ id: String, _ key: String, _ name: String, _ pattern: MovementPattern, load: Double, rpe: Double? = 7) -> ProgressSlot {
        ProgressSlot(
            id: id, position: 1, movementKey: key, movementName: name, pattern: pattern.rawValue,
            loadText: "3×5 @ \(Int(load)) lb", sets: reps(3, 5, load: load, rpe: rpe)
        )
    }

    func testReviewWeekIsLastMondayWeekAndReusesWeekSummary() {
        XCTAssertTrue(MondayReviewService.isMonday(monday, calendar: calendar))
        let start = MondayReviewService.reviewWeekStart(now: monday, calendar: calendar)
        XCTAssertEqual(start, date(2026, 12, 21, hour: 0))

        let sessions = [
            ProgressSession(id: "s1", workoutId: "w1", title: "Squat", loggedAt: date(2026, 12, 21, hour: 18), slots: [
                slot("a", "back_squat", "Back squat", .squat, load: 205, rpe: 7),
            ]),
        ]
        let planned = [
            ProgressPlannedDay(scheduledDate: date(2026, 12, 21, hour: 0), isRestDay: false, isCompleted: true),
            ProgressPlannedDay(scheduledDate: date(2026, 12, 23, hour: 0), isRestDay: false, isCompleted: false),
            ProgressPlannedDay(scheduledDate: date(2026, 12, 28, hour: 0), isRestDay: false, isCompleted: false),
        ]
        let reviewNow = date(2026, 12, 24, hour: 12)
        let expected = ProgressService.weekSummary(sessions: sessions, planned: planned, now: reviewNow, calendar: calendar)
        let review = MondayReviewService.build(
            sessions: sessions, planned: planned, trainingDaysPerWeek: 4, now: monday, calendar: calendar
        )
        XCTAssertEqual(review.summary, expected)
        XCTAssertEqual(review.summary.sessionsDone, 1)
        XCTAssertEqual(review.summary.sessionsPlanned, 2)
        XCTAssertEqual(review.patterns.first?.sets, 3)
    }

    func testTwoMissedSessionsProposeDroppingDays() {
        let summary = ProgressWeekSummary(sessionsDone: 3, sessionsPlanned: 5, completedSets: 12, conditioningMinutes: 0)
        let adjustment = MondayReviewService.propose(
            summary: summary, currentDays: 5, rpe: 7, newBests: [], sessions: []
        )
        XCTAssertEqual(adjustment.kind, .dropDays(from: 5, to: 3, missed: 2))
        XCTAssertEqual(adjustment.title, "Two missed sessions — dropping to 3 days this week?")
    }

    func testCompletedEasyWeekProposesAddFivePoundsToSquat() {
        let sessions = [
            ProgressSession(id: "s1", workoutId: "w1", title: "Squat", loggedAt: date(2026, 12, 21, hour: 18), slots: [
                slot("a", "back_squat", "Back squat", .squat, load: 205, rpe: 7),
            ]),
        ]
        let summary = ProgressWeekSummary(sessionsDone: 4, sessionsPlanned: 4, completedSets: 3, conditioningMinutes: 0)
        let adjustment = MondayReviewService.propose(
            summary: summary, currentDays: 4, rpe: 7, newBests: [], sessions: sessions
        )
        XCTAssertEqual(adjustment.kind, .addLoad(movementKey: "back_squat", movementName: "Back squat", deltaPounds: 5))
        XCTAssertEqual(adjustment.title, "Add 5 lb to back squat top set")
    }

    func testHighEffortHoldsLoads() {
        let summary = ProgressWeekSummary(sessionsDone: 4, sessionsPlanned: 4, completedSets: 8, conditioningMinutes: 0)
        let sessions = [
            ProgressSession(id: "s1", workoutId: "w1", title: "Squat", loggedAt: date(2026, 12, 21, hour: 18), slots: [
                slot("a", "back_squat", "Back squat", .squat, load: 205, rpe: 9),
            ]),
        ]
        let adjustment = MondayReviewService.propose(
            summary: summary, currentDays: 4, rpe: 9, newBests: [], sessions: sessions
        )
        XCTAssertEqual(adjustment.kind, .holdLoad(movementName: "Back squat"))
    }

    func testWarmUpAppearsOnlyWhenPresent() {
        let withWarmUp = [
            ProgressSession(
                id: "s1", workoutId: "w1", title: "Squat", loggedAt: date(2026, 12, 21, hour: 18),
                slots: [slot("a", "back_squat", "Back squat", .squat, load: 185)],
                warmUpStatus: WarmUpStatus.completed.rawValue
            ),
        ]
        XCTAssertEqual(MondayReviewService.warmUpSummary(withWarmUp)?.completed, 1)
        let without = [
            ProgressSession(id: "s2", workoutId: "w2", title: "Squat", loggedAt: date(2026, 12, 21, hour: 18), slots: []),
        ]
        XCTAssertNil(MondayReviewService.warmUpSummary(without))
    }

    func testNotificationPermissionIsNeverAskedOnFirstLaunch() {
        XCTAssertFalse(MondayReviewService.shouldAskNotificationPermission(hasCompletedOnboarding: false, hasOpenedReview: false))
        XCTAssertFalse(MondayReviewService.shouldAskNotificationPermission(hasCompletedOnboarding: true, hasOpenedReview: false))
        XCTAssertFalse(MondayReviewService.shouldAskNotificationPermission(hasCompletedOnboarding: false, hasOpenedReview: true))
        XCTAssertTrue(MondayReviewService.shouldAskNotificationPermission(hasCompletedOnboarding: true, hasOpenedReview: true))
    }

    func testBumpLoadWritesTheNewTopSet() {
        XCTAssertEqual(
            MondayReviewService.bumpLoad(in: "5×5 @ RPE 7", targetPounds: 210),
            "5×5 @ RPE 7 · 210 lb"
        )
        XCTAssertEqual(
            MondayReviewService.bumpLoad(in: "5×5 · 205 lb", targetPounds: 210),
            "5×5 · 210 lb"
        )
    }

    func testNewBestsCompareAgainstEarlierLogs() {
        let earlier = ProgressSession(id: "old", workoutId: "w0", title: "Squat", loggedAt: date(2026, 12, 14, hour: 18), slots: [
            slot("o", "back_squat", "Back squat", .squat, load: 195),
        ])
        let week = ProgressSession(id: "new", workoutId: "w1", title: "Squat", loggedAt: date(2026, 12, 21, hour: 18), slots: [
            slot("n", "back_squat", "Back squat", .squat, load: 205),
        ])
        let bests = MondayReviewService.newBests(
            reviewSessions: [week],
            allSessions: [earlier, week],
            reviewStart: date(2026, 12, 21, hour: 0)
        )
        XCTAssertEqual(bests.map(\.movementKey), ["back_squat"])
        XCTAssertEqual(bests.first?.text, "205 lb")
    }
}
