import XCTest
@testable import Garage

/// Cue scheduling with an injected clock. Same table as Android `TimerCueParityTest`.
final class TimerCueSchedulerTests: XCTestCase {
    func testDefaultsMatchTheApprovedIssue() {
        let settings = TimerCueSettings.default
        XCTAssertTrue(settings.countdownEnabled)
        XCTAssertEqual(settings.countdownSeconds, 10)
        XCTAssertTrue(settings.beepsEnabled)
        XCTAssertTrue(settings.voiceEnabled)
        XCTAssertEqual(settings.resolvedCountdownSeconds, 10)
        var five = settings
        five.countdownSeconds = 5
        XCTAssertEqual(five.resolvedCountdownSeconds, 5)
        var off = settings
        off.countdownEnabled = false
        XCTAssertEqual(off.resolvedCountdownSeconds, 0)
    }

    func testIntervalCountdownSchedulesThreeTwoOneAndGo() {
        let run = ConditioningRun(mode: .intervals, workSeconds: 40, restSeconds: 20, rounds: 2)
        let cues = TimerCueScheduler.conditioningSchedule(run: run, settings: .default, countdownSeconds: 10)
        XCTAssertEqual(cues.filter { $0.tone == .countdownBeep }.map(\.offset), [7, 8, 9])
        XCTAssertEqual(cues.first { $0.tone == .go }?.offset, 10)
        XCTAssertEqual(cues.first { $0.speech == "Go" }?.speech, "Go")
        XCTAssertTrue(cues.contains { $0.speech == "Work" && $0.offset == 10 })
        XCTAssertTrue(cues.contains { $0.tone == .rest && $0.offset == 50 })
        XCTAssertTrue(cues.contains { $0.speech == "Rest" && $0.offset == 50 })
        XCTAssertTrue(cues.contains { $0.speech == "Last round" })
        XCTAssertEqual(cues.last?.tone, .buzzer)
        XCTAssertEqual(cues.last?.speech, "Time")
    }

    func testStationRotationSpeaksSessionMovementNames() {
        var run = ConditioningRun(mode: .stationRotation, rounds: 2)
        run.stationNames = ["Wall ball", "Box jump"]
        run = ConditioningTimer.setup(run)
        let cues = TimerCueScheduler.conditioningSchedule(run: run, settings: .default, countdownSeconds: 10)
        XCTAssertTrue(cues.contains { $0.speech == "Wall ball" && $0.offset == 10 })
        XCTAssertTrue(cues.contains { $0.speech == "10 seconds. Next: Box jump" && $0.offset == 60 })
        XCTAssertTrue(cues.contains { $0.speech == "Box jump" && $0.offset == 70 })
        XCTAssertTrue(cues.contains { $0.speech == "10 seconds. Next: Rest" && $0.offset == 120 })
        XCTAssertTrue(cues.contains { $0.speech == "Rest" && $0.offset == 130 })
        XCTAssertTrue(cues.contains { $0.speech == "Round 2" || $0.speech == "Last round" })
        XCTAssertFalse(cues.contains { ($0.speech ?? "").localizedCaseInsensitiveContains("Fight") })
    }

    func testInjectedClockFiresOnlyDueCues() {
        let clock = FakeCueClock(monotonicNow: 100)
        let run = ConditioningRun(mode: .intervals, workSeconds: 20, restSeconds: 10, rounds: 1)
        let schedule = TimerCueScheduler.conditioningSchedule(run: run, settings: .default, countdownSeconds: 5)
        var fired: Set<String> = []
        clock.monotonicNow = 105
        let first = TimerCueScheduler.due(schedule: schedule, elapsed: clock.monotonicNow - 100, fired: fired)
        XCTAssertTrue(first.contains { $0.tone == .go })
        first.forEach { fired.insert($0.id) }
        clock.monotonicNow = 122
        let later = TimerCueScheduler.due(schedule: schedule, elapsed: clock.monotonicNow - 100, fired: fired)
        XCTAssertTrue(later.contains { $0.tone == .warning })
        XCTAssertFalse(later.contains { fired.contains($0.id) })
        clock.monotonicNow = 130
        let stale = TimerCueScheduler.playable(later, elapsed: clock.monotonicNow - 100)
        XCTAssertTrue(stale.isEmpty, "A resume must not replay cues that are already late")
    }

    func testStoppingDuringForTimeCountdownDoesNotCountTheCountdown() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let run = ConditioningTimer.begin(ConditioningRun(mode: .forTime), now: start, countdownSeconds: 10)
        let stopped = ConditioningTimer.stop(run, now: start.addingTimeInterval(4))
        XCTAssertEqual(stopped.phase, .finished)
        XCTAssertEqual(stopped.scoreLine, "0:00")
    }

    func testStationCatchUpAdvancesPastSixtyFourSteps() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var run = ConditioningRun(mode: .stationRotation, rounds: 10)
        run.stationNames = (1...8).map { "Station \($0)" }
        run = ConditioningTimer.start(run, now: start)
        let (next, event) = ConditioningTimer.tick(run, now: start.addingTimeInterval(10_000))
        XCTAssertEqual(event, .finished)
        XCTAssertEqual(next.phase, .finished)
        XCTAssertEqual(next.completedRounds, 10)
    }

    func testBeepsOffLeavesSpeechAndAnnouncements() {
        var settings = TimerCueSettings.default
        settings.beepsEnabled = false
        let cues = TimerCueScheduler.conditioningSchedule(
            run: ConditioningRun(mode: .intervals, workSeconds: 20, restSeconds: 10, rounds: 1),
            settings: settings,
            countdownSeconds: 10
        )
        XCTAssertTrue(cues.allSatisfy { $0.tone == nil })
        XCTAssertTrue(cues.contains { $0.speech == "3" })
        XCTAssertTrue(cues.contains { $0.announce == "Go" })
    }

    func testStationRotationAdvancesStationsThenRestsBetweenRounds() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var run = ConditioningRun(mode: .stationRotation, rounds: 2)
        run.stationNames = ["Wall ball", "Box jump"]
        run = ConditioningTimer.start(run, now: start)
        XCTAssertEqual(run.phase, .work)
        XCTAssertEqual(run.currentStationName, "Wall ball")
        XCTAssertEqual(ConditioningTimer.displaySeconds(run, now: start), 60)

        var event: ConditioningEvent
        (run, event) = ConditioningTimer.tick(run, now: start.addingTimeInterval(60))
        XCTAssertEqual(event, .phaseChanged)
        XCTAssertEqual(run.currentStationName, "Box jump")
        XCTAssertEqual(run.phase, .work)

        (run, event) = ConditioningTimer.tick(run, now: start.addingTimeInterval(120))
        XCTAssertEqual(run.phase, .rest)
        XCTAssertEqual(run.completedRounds, 1)

        (run, event) = ConditioningTimer.tick(run, now: start.addingTimeInterval(180))
        XCTAssertEqual(run.phase, .work)
        XCTAssertEqual(run.currentRound, 2)
        XCTAssertEqual(run.currentStationName, "Wall ball")

        (run, event) = ConditioningTimer.tick(run, now: start.addingTimeInterval(300))
        XCTAssertEqual(event, .finished)
        XCTAssertEqual(run.scoreLine, "2/2 rounds")
        XCTAssertEqual(run.historyLine, "Station rotation · 2/2 rounds")
    }

    func testBeginCountdownThenSkipStartsWork() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var run = ConditioningTimer.begin(ConditioningRun(), now: start, countdownSeconds: 10)
        XCTAssertEqual(run.phase, .countdown)
        XCTAssertEqual(ConditioningTimer.displaySeconds(run, now: start), 10)
        let (ticked, event) = ConditioningTimer.tick(run, now: start.addingTimeInterval(10))
        XCTAssertEqual(event, .phaseChanged)
        XCTAssertEqual(ticked.phase, .work)
        run = ConditioningTimer.skipCountdown(run, now: start.addingTimeInterval(2))
        XCTAssertEqual(run.phase, .work)
    }

    func testTimedSetCountdownHoldsWorkUntilItEnds() {
        var draft = GuidedSessionState.goTo(GuidedSessionState.start(timedDraft), slotIndex: 0)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        draft = GuidedSessionState.startWork(draft, now: start, countdownSeconds: 10)
        XCTAssertEqual(draft.guided?.workCountdownEndsAt, start.addingTimeInterval(10).timeIntervalSince1970)
        XCTAssertNil(draft.guided?.workEndsAt)
        let (ready, event) = GuidedSessionState.tick(draft, methodology: .generalConditioning, now: start.addingTimeInterval(10))
        XCTAssertEqual(event, .countdownEnded)
        XCTAssertEqual(ready.guided?.workEndsAt, start.addingTimeInterval(55).timeIntervalSince1970)
    }

    func testModeLabelsStayDescriptive() {
        XCTAssertEqual(ConditioningMode.stationRotation.label, "Station rotation")
        for mode in ConditioningMode.allCases {
            XCTAssertFalse(mode.label.localizedCaseInsensitiveContains("Fight"))
            XCTAssertEqual(mode.label.contains("rotation") || mode != .stationRotation, true)
        }
    }

    private var timedDraft: LogDraft {
        LogDraft(slots: [
            SlotLogDraft(
                id: "slot-1",
                position: 1,
                movementKey: "plank",
                movementName: "Plank",
                pattern: "core",
                plannedMovementKey: "plank",
                plannedPrescription: "3×45 s",
                adaptedLabel: nil,
                loadUnit: "lb",
                sets: PrescriptionParser.plannedSets(from: "3×45 s")
            )
        ])
    }
}

private final class FakeCueClock: TimerCueClock, @unchecked Sendable {
    var monotonicNow: TimeInterval
    init(monotonicNow: TimeInterval) { self.monotonicNow = monotonicNow }
}
