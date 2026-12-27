import XCTest
@testable import Garage

/// Same input table as Android `GuidedSessionParityTest`.
final class GuidedSessionStateTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func slot(_ position: Int, _ key: String, _ pattern: String, _ prescription: String) -> SlotLogDraft {
        SlotLogDraft(
            id: "slot-\(position)",
            position: position,
            movementKey: key,
            movementName: key,
            pattern: pattern,
            plannedMovementKey: key,
            plannedPrescription: prescription,
            adaptedLabel: nil,
            loadUnit: "lb",
            sets: PrescriptionParser.plannedSets(from: prescription)
        )
    }

    private var strengthDraft: LogDraft {
        LogDraft(slots: [
            slot(1, "back_squat", "squat", "2×5 @ 185 lb"),
            slot(2, "row", "monostructural", "2×45 s"),
            slot(3, "v_up", "core", "1×12"),
        ])
    }

    private func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

    func testStartBeginsAtTheFirstOpenSlot() {
        var draft = strengthDraft
        draft.slots[0].sets = draft.slots[0].sets.map { var set = $0; set.isCompleted = true; return set }
        let started = GuidedSessionState.start(draft)
        XCTAssertEqual(started.guided?.slotIndex, 1)
        XCTAssertEqual(started.guided?.phase, .work)
        XCTAssertEqual(GuidedSessionState.start(started), started)
    }

    func testSetDoneStartsMethodologyRest() {
        let draft = GuidedSessionState.completeSet(GuidedSessionState.start(strengthDraft), methodology: .strength, now: start)
        XCTAssertEqual(draft.slots[0].sets.map(\.isCompleted), [true, false])
        XCTAssertEqual(draft.guided?.phase, .rest)
        XCTAssertEqual(draft.guided?.restEndsAt, at(180).timeIntervalSince1970)
        XCTAssertEqual(draft.guided?.restTotalSeconds, 180)
        XCTAssertEqual(draft.guided?.slotIndex, 0)
        XCTAssertEqual(GuidedSessionState.currentSetIndex(draft), 1)
    }

    func testLastSetOfASlotMovesToTheNextOpenSlot() {
        var draft = GuidedSessionState.start(strengthDraft)
        draft = GuidedSessionState.completeSet(draft, methodology: .strength, now: start)
        draft = GuidedSessionState.completeSet(draft, methodology: .strength, now: at(200))
        XCTAssertEqual(draft.guided?.slotIndex, 1)
        XCTAssertEqual(draft.guided?.phase, .rest)
        XCTAssertEqual(draft.guided?.restEndsAt, at(380).timeIntervalSince1970)
    }

    func testConditioningSlotInAStrengthDayRestsSixtySeconds() {
        var draft = GuidedSessionState.goTo(GuidedSessionState.start(strengthDraft), slotIndex: 1)
        draft = GuidedSessionState.completeSet(draft, methodology: .strength, now: start)
        XCTAssertEqual(draft.guided?.restTotalSeconds, 60)
    }

    func testFinishingTheLastSetEndsTheSessionWithoutRest() {
        var draft = GuidedSessionState.start(strengthDraft)
        for step in 0..<5 {
            draft = GuidedSessionState.completeSet(draft, methodology: .hypertrophy, now: at(Double(step) * 100))
        }
        XCTAssertTrue(GuidedSessionState.isFinished(draft))
        XCTAssertEqual(draft.guided?.phase, .finished)
        XCTAssertNil(draft.guided?.restEndsAt)
    }

    func testTickEndsRestOnlyWhenTimeIsUp() {
        let resting = GuidedSessionState.completeSet(GuidedSessionState.start(strengthDraft), methodology: .hypertrophy, now: start)
        let (early, earlyEvent) = GuidedSessionState.tick(resting, methodology: .hypertrophy, now: at(89))
        XCTAssertEqual(earlyEvent, .none)
        XCTAssertEqual(early, resting)
        XCTAssertEqual(GuidedSessionState.remainingSeconds(until: resting.guided?.restEndsAt, now: at(89.5)), 1)

        let (done, event) = GuidedSessionState.tick(resting, methodology: .hypertrophy, now: at(90))
        XCTAssertEqual(event, .restEnded)
        XCTAssertEqual(done.guided?.phase, .work)
        XCTAssertNil(done.guided?.restEndsAt)
    }

    func testAdjustRestMovesTheCountdownAndKeepsTheSlotValue() {
        let resting = GuidedSessionState.completeSet(GuidedSessionState.start(strengthDraft), methodology: .strength, now: start)
        let longer = GuidedSessionState.adjustRest(resting, by: 15, methodology: .strength, now: at(10))
        XCTAssertEqual(longer.guided?.restEndsAt, at(195).timeIntervalSince1970)
        XCTAssertEqual(longer.guided?.restTotalSeconds, 195)
        XCTAssertEqual(longer.guided?.restSecondsBySlot["slot-1"], 195)

        let next = GuidedSessionState.completeSet(
            GuidedSessionState.skipRest(longer),
            methodology: .strength,
            now: at(300)
        )
        XCTAssertEqual(next.guided?.restTotalSeconds, 195, "Slot 1 rest stays at the adjusted value")

        let ended = GuidedSessionState.adjustRest(resting, by: -15, methodology: .strength, now: at(170))
        XCTAssertEqual(ended.guided?.phase, .work)
        XCTAssertNil(ended.guided?.restEndsAt)
    }

    func testAdjustRestWhileWorkingOnlyChangesTheSlotValue() {
        let draft = GuidedSessionState.adjustRest(GuidedSessionState.start(strengthDraft), by: -15, methodology: .hypertrophy, now: start)
        XCTAssertEqual(draft.guided?.phase, .work)
        XCTAssertEqual(draft.guided?.restSecondsBySlot["slot-1"], 75)
        XCTAssertEqual(
            GuidedSessionState.restSeconds(for: draft.slots[0], methodology: .hypertrophy, progress: draft.guided!),
            75
        )
    }

    func testTimedSetRunsAWorkTimerThenRests() {
        var draft = GuidedSessionState.goTo(GuidedSessionState.start(strengthDraft), slotIndex: 1)
        draft = GuidedSessionState.startWork(draft, now: start)
        XCTAssertEqual(draft.guided?.workEndsAt, at(45).timeIntervalSince1970)

        let (running, none) = GuidedSessionState.tick(draft, methodology: .generalConditioning, now: at(44))
        XCTAssertEqual(none, .none)
        XCTAssertEqual(running, draft)

        let (rested, event) = GuidedSessionState.tick(draft, methodology: .generalConditioning, now: at(45))
        XCTAssertEqual(event, .workEnded)
        XCTAssertEqual(rested.slots[1].sets.map(\.isCompleted), [true, false])
        XCTAssertNil(rested.guided?.workEndsAt)
        XCTAssertEqual(rested.guided?.phase, .rest)
        XCTAssertEqual(rested.guided?.restEndsAt, at(105).timeIntervalSince1970)
    }

    func testStartWorkIgnoresRepSets() {
        let draft = GuidedSessionState.start(strengthDraft)
        XCTAssertNil(GuidedSessionState.startWork(draft, now: start).guided?.workEndsAt)
    }

    func testChecklistToggleStartsRestOrReopensASet() {
        let draft = GuidedSessionState.start(strengthDraft)
        let setId = draft.slots[2].sets[0].id
        let toggled = GuidedSessionState.toggleSet(draft, slotId: "slot-3", setId: setId, methodology: .strength, now: start)
        XCTAssertTrue(toggled.slots[2].sets[0].isCompleted)
        XCTAssertEqual(toggled.guided?.slotIndex, 0, "Slot 3 is done, so focus returns to the first open slot")
        XCTAssertEqual(toggled.guided?.phase, .rest)

        let reopened = GuidedSessionState.toggleSet(toggled, slotId: "slot-3", setId: setId, methodology: .strength, now: at(5))
        XCTAssertFalse(reopened.slots[2].sets[0].isCompleted)
    }

    func testGoToClampsAndKeepsRestRunning() {
        let resting = GuidedSessionState.completeSet(GuidedSessionState.start(strengthDraft), methodology: .strength, now: start)
        let moved = GuidedSessionState.goTo(resting, slotIndex: 9)
        XCTAssertEqual(moved.guided?.slotIndex, 2)
        XCTAssertEqual(moved.guided?.restEndsAt, resting.guided?.restEndsAt)
        XCTAssertEqual(GuidedSessionState.goTo(resting, slotIndex: -3).guided?.slotIndex, 0)
    }

    func testDraftRoundTripSurvivesRelaunch() throws {
        var draft = GuidedSessionState.completeSet(GuidedSessionState.start(strengthDraft), methodology: .strength, now: start)
        draft = GuidedSessionState.adjustRest(draft, by: 15, methodology: .strength, now: at(1))
        let decoded = try XCTUnwrap(LogDraft.decode(draft.encoded()))
        XCTAssertEqual(decoded, draft)
        XCTAssertEqual(decoded.guided?.phase, .rest)
    }

    func testOlderDraftWithoutGuidedStillDecodes() throws {
        let json = #"{"version":1,"scoreText":"","slots":[]}"#
        let decoded = try XCTUnwrap(LogDraft.decode(json))
        XCTAssertNil(decoded.guided)
    }

    func testReconcileKeepsGuidedProgress() {
        let saved = GuidedSessionState.completeSet(GuidedSessionState.start(strengthDraft), methodology: .strength, now: start)
        var fresh = strengthDraft.slots
        fresh[1] = slot(2, "run", "monostructural", "400 m")
        let reconciled = LogDraftBuilder.reconcile(saved: saved, fresh: fresh)
        XCTAssertEqual(reconciled.guided, saved.guided)
        XCTAssertEqual(reconciled.slots[0].sets.map(\.isCompleted), [true, false])
        XCTAssertEqual(reconciled.slots[1].movementKey, "run")
    }
}
