import SwiftData
import XCTest
@testable import Garage

/// Live Activity and Watch **Set done**, plus the Live Activity and Watch payloads. External `completeSet` uses
/// the same table as Android `GuidedSessionParityTest`.
@MainActor
final class GuidedExternalActionTests: XCTestCase {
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

    /// Built once per test: set ids are random, and taps name a set id.
    private lazy var draft = GuidedSessionState.start(LogDraft(slots: [
        slot(1, "back_squat", "squat", "2×5 @ 185 lb"),
        slot(2, "row", "monostructural", "1×45 s"),
    ]))

    func testExternalSetDoneAppliesOnceAndIgnoresARepeatedTap() {
        let firstSet = draft.slots[0].sets[0].id
        let (once, applied) = GuidedSessionState.completeSetExternally(draft, expectedSetId: firstSet, methodology: .strength, now: start)
        XCTAssertTrue(applied)
        XCTAssertEqual(once.slots[0].sets.map(\.isCompleted), [true, false])
        XCTAssertEqual(once.guided?.phase, .rest)

        let (twice, repeated) = GuidedSessionState.completeSetExternally(once, expectedSetId: firstSet, methodology: .strength, now: start.addingTimeInterval(1))
        XCTAssertFalse(repeated)
        XCTAssertEqual(twice, once)
    }

    func testExternalSetDoneOnTheLastSetEndsRest() {
        var current = draft
        for _ in 0..<2 {
            current = GuidedSessionState.completeSet(current, methodology: .strength, now: start)
        }
        let lastSet = current.slots[1].sets[0].id
        let (done, applied) = GuidedSessionState.completeSetExternally(current, expectedSetId: lastSet, methodology: .strength, now: start)
        XCTAssertTrue(applied)
        XCTAssertEqual(done.guided?.phase, .finished)
        XCTAssertNil(done.guided?.restEndsAt)
        XCTAssertFalse(GuidedSessionState.completeSetExternally(done, expectedSetId: lastSet, methodology: .strength, now: start).applied)
    }

    func testLiveActivityContentFollowsTheDraft() throws {
        let working = try XCTUnwrap(GuidedActivityContent.state(for: draft))
        XCTAssertEqual(working.movementName, "back_squat")
        XCTAssertEqual(working.setNumber, 1)
        XCTAssertEqual(working.setCount, 2)
        XCTAssertEqual(working.slotCount, 2)
        XCTAssertEqual(working.setId, draft.slots[0].sets[0].id)
        XCTAssertEqual(working.phase, "work")
        XCTAssertEqual(working.setDetail, "185 lb × 5")
        XCTAssertEqual(working.nextLine, "Up next: 2. row")
        XCTAssertNil(working.restEndsAt)

        let resting = try XCTUnwrap(GuidedActivityContent.state(
            for: GuidedSessionState.completeSet(draft, methodology: .strength, now: start)
        ))
        XCTAssertEqual(resting.phase, "rest")
        XCTAssertEqual(resting.setNumber, 2)
        XCTAssertEqual(resting.restEndsAt, start.addingTimeInterval(180))
        XCTAssertEqual(resting.restStartedAt, start)
        XCTAssertTrue(resting.isResting)

        XCTAssertNil(GuidedActivityContent.state(for: LogDraft(slots: draft.slots)), "No guided progress, no activity")
        XCTAssertEqual(GuidedActivityContent.detail(SetEntry(kind: .time, durationSeconds: 45)), "0:45")
    }

    func testWatchGuidedPayloadRoundTripsAndOlderPayloadsDecode() throws {
        let guided = try XCTUnwrap(WatchSessionBuilder.guidedPayload(
            draft: GuidedSessionState.completeSet(draft, methodology: .strength, now: start)
        ))
        XCTAssertEqual(guided.currentSlotPosition, 1)
        XCTAssertEqual(guided.setIndex, 1)
        XCTAssertEqual(guided.setCount, 2)
        XCTAssertEqual(guided.phase, "rest")

        var payload = WatchTodayPayload.empty
        payload.workout = WatchWorkoutPayload(
            id: "w", title: "Lower Strength", estimatedMinutes: 55, isCompleted: false, isRestDay: false,
            loggedScore: nil, slots: [], guided: guided
        )
        let decoded = try WatchTodayPayload.decode(fromApplicationContext: payload.asApplicationContext())
        XCTAssertEqual(decoded.workout?.guided, guided)

        let older = #"{"id":"w","title":"T","estimatedMinutes":10,"isCompleted":false,"isRestDay":false,"slots":[]}"#
        let workout = try JSONDecoder.watch.decode(WatchWorkoutPayload.self, from: Data(older.utf8))
        XCTAssertNil(workout.guided)

        let message = try WatchPhoneMessage.decode(from: WatchPhoneMessage.completeSet(workoutId: "w", setId: "s").asDictionary())
        XCTAssertEqual(message.command, .completeSet)
        XCTAssertEqual(message.setId, "s")
    }

    func testCenterAppliesSetDoneToTheStoredDraftOnce() throws {
        let container = try GarageModelContainer.make(inMemory: true)
        let context = container.mainContext
        let workout = Workout(title: "Lower Strength", scheduledDate: .now, estimatedMinutes: 55, methodologyKey: "strength")
        context.insert(workout)
        workout.logDraftJSON = draft.encoded()
        try context.save()
        GuidedSessionCenter.shared.activate(modelContext: context)

        let firstSet = draft.slots[0].sets[0].id
        XCTAssertTrue(GuidedSessionCenter.shared.completeSetExternally(workoutId: workout.id, setId: firstSet, now: start))
        XCTAssertFalse(GuidedSessionCenter.shared.completeSetExternally(workoutId: workout.id, setId: firstSet, now: start))

        let stored = try XCTUnwrap(LogDraft.decode(workout.logDraftJSON))
        XCTAssertEqual(stored.slots[0].sets.map(\.isCompleted), [true, false])
        XCTAssertEqual(stored.guided?.restEndsAt, start.addingTimeInterval(180).timeIntervalSince1970)

        workout.isCompleted = true
        XCTAssertFalse(GuidedSessionCenter.shared.completeSetExternally(workoutId: workout.id, setId: stored.slots[0].sets[1].id))
    }
}
