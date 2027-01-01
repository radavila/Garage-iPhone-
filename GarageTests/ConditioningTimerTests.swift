import XCTest
@testable import Garage

/// Conditioning timer state machine. Same table as Android `ConditioningTimerParityTest`.
final class ConditioningTimerTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

    func testModeLabelsStayDescriptive() {
        XCTAssertEqual(ConditioningMode.intervals.label, "Intervals")
        XCTAssertEqual(ConditioningMode.asManyRounds.label, "As many rounds as possible")
        XCTAssertEqual(ConditioningMode.forTime.label, "For time")
        for mode in ConditioningMode.allCases {
            XCTAssertFalse(mode.label.localizedCaseInsensitiveContains("AMRAP"))
            XCTAssertFalse(mode.label.localizedCaseInsensitiveContains("CrossFit"))
        }
    }

    func testIntervalsAdvanceWorkThenRestThenFinish() {
        var run = ConditioningTimer.start(ConditioningRun(workSeconds: 40, restSeconds: 20, rounds: 2), now: start)
        XCTAssertEqual(run.phase, .work)
        XCTAssertEqual(run.currentRound, 1)
        XCTAssertEqual(ConditioningTimer.displaySeconds(run, now: start), 40)

        var event: ConditioningEvent
        (run, event) = ConditioningTimer.tick(run, now: at(37))
        XCTAssertEqual(event, .cue(3))
        (run, event) = ConditioningTimer.tick(run, now: at(40))
        XCTAssertEqual(event, .phaseChanged)
        XCTAssertEqual(run.phase, .rest)
        XCTAssertEqual(run.completedRounds, 1)

        (run, event) = ConditioningTimer.tick(run, now: at(60))
        XCTAssertEqual(run.phase, .work)
        XCTAssertEqual(run.currentRound, 2)

        (run, event) = ConditioningTimer.tick(run, now: at(100))
        XCTAssertEqual(event, .finished)
        XCTAssertEqual(run.phase, .finished)
        XCTAssertEqual(run.completedRounds, 2)
        XCTAssertEqual(run.scoreLine, "2/2 rounds")
        XCTAssertEqual(run.historyLine, "Intervals · 2/2 rounds")
    }

    func testIntervalsCatchUpAfterALongGap() {
        var run = ConditioningTimer.start(ConditioningRun(workSeconds: 10, restSeconds: 5, rounds: 3), now: start)
        let (next, event) = ConditioningTimer.tick(run, now: at(40))
        run = next
        XCTAssertEqual(event, .finished)
        XCTAssertEqual(run.completedRounds, 3)
    }

    func testAsManyRoundsCountsAndSavesPartialReps() {
        var run = ConditioningRun(mode: .asManyRounds, capSeconds: 60)
        run = ConditioningTimer.start(run, now: start)
        XCTAssertEqual(run.phase, .running)
        XCTAssertEqual(ConditioningTimer.displaySeconds(run, now: start), 60)

        var applied: Bool
        (run, applied) = ConditioningTimer.roundDone(run, expectedRound: 0, now: at(10))
        XCTAssertTrue(applied)
        XCTAssertEqual(run.completedRounds, 1)
        (run, applied) = ConditioningTimer.roundDone(run, expectedRound: 0, now: at(11))
        XCTAssertFalse(applied, "A stale Round done tap is ignored")
        (run, applied) = ConditioningTimer.roundDone(run, expectedRound: 1, now: at(20))
        XCTAssertTrue(applied)
        XCTAssertEqual(run.completedRounds, 2)

        let (scored, event) = ConditioningTimer.tick(run, now: at(60))
        XCTAssertEqual(event, .scoring)
        XCTAssertEqual(scored.phase, .scoring)
        run = ConditioningTimer.savePartialReps(scored, reps: 7, now: at(62))
        XCTAssertEqual(run.phase, .finished)
        XCTAssertEqual(run.scoreLine, "2 + 7")
        XCTAssertEqual(run.historyLine, "As many rounds as possible · 2 + 7")
    }

    func testForTimeCountsUpAndFinishCapturesTheClock() {
        var run = ConditioningTimer.start(ConditioningRun(mode: .forTime), now: start)
        XCTAssertEqual(ConditioningTimer.displaySeconds(run, now: at(75)), 75)
        (run, _) = ConditioningTimer.roundDone(run, expectedRound: 0, now: at(30))
        (run, _) = ConditioningTimer.roundDone(run, expectedRound: 1, now: at(70))
        run = ConditioningTimer.finishForTime(run, now: at(125))
        XCTAssertEqual(run.phase, .finished)
        XCTAssertEqual(run.scoreLine, "2:05 · 2 rounds")
        XCTAssertEqual(run.historyLine, "For time · 2:05 · 2 rounds")
    }

    func testRoundDoneIgnoredOutsideRoundModes() {
        let run = ConditioningTimer.start(ConditioningRun(), now: start)
        let (next, applied) = ConditioningTimer.roundDone(run, expectedRound: 0, now: at(1))
        XCTAssertFalse(applied)
        XCTAssertEqual(next.completedRounds, 0)
    }

    func testDraftKeepsTheTimerAcrossEncode() throws {
        var draft = LogDraft(slots: [])
        draft.conditioning = ConditioningTimer.start(ConditioningRun(), now: start)
        let decoded = try XCTUnwrap(LogDraft.decode(draft.encoded()))
        XCTAssertEqual(decoded.conditioning?.phase, .work)
        XCTAssertEqual(decoded.conditioning?.workSeconds, 40)
        let older = #"{"version":1,"scoreText":"","slots":[]}"#
        XCTAssertNil(LogDraft.decode(older)?.conditioning)
    }
}
