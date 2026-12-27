import SwiftData
import XCTest
@testable import Garage

@MainActor
final class SetLoggingCompletionTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUpWithError() throws {
        container = try GarageModelContainer.make(inMemory: true)
    }

    override func tearDown() {
        container = nil
    }

    private func activate(_ gymName: String) throws {
        let gym = try XCTUnwrap(try context.fetch(FetchDescriptor<Gym>()).first { $0.name == gymName })
        try GymFactory.setActiveGym(gym, context: context)
    }

    private func makeWorkout(_ slots: [(String, String, MovementPattern, String)], daysAgo: Int = 30) -> Workout {
        let workout = Workout(
            title: "Test session",
            scheduledDate: Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now)!,
            estimatedMinutes: 30,
            methodologyKey: TrainingMethodology.strength.rawValue,
            slots: slots.enumerated().map { index, slot in
                WorkoutSlot(
                    position: index + 1,
                    movementKey: slot.0,
                    movementName: slot.1,
                    pattern: slot.2,
                    prescription: slot.3
                )
            }
        )
        context.insert(workout)
        try? context.save()
        return workout
    }

    private func markAllDone(_ draft: inout LogDraft) {
        for slotIndex in draft.slots.indices {
            for setIndex in draft.slots[slotIndex].sets.indices {
                draft.slots[slotIndex].sets[setIndex].isCompleted = true
            }
        }
    }

    func testAdaptedMovementIsRecordedAsPerformedWithThePlanKept() throws {
        try activate("Hotel Downtown")
        let workout = makeWorkout([("row", "Row", .monostructural, "1000 m")])

        var draft = LogDraftBuilder.load(workout: workout, context: context)
        let card = try XCTUnwrap(draft.slots.first)
        XCTAssertEqual(card.movementKey, "run")
        XCTAssertEqual(card.plannedMovementKey, "row")
        XCTAssertEqual(card.adaptedLabel, "Adapted · was Row")
        XCTAssertEqual(card.sets.first?.kind, .distance)

        draft.slots[0].sets[0].durationSeconds = 255
        markAllDone(&draft)
        let result = SessionCompletionService.complete(
            workout: workout,
            score: 0,
            skipDetails: false,
            slotDrafts: LogDraftBuilder.completionDrafts(draft),
            context: context
        )

        let slot = try XCTUnwrap(result.orderedSlotResults.first)
        XCTAssertEqual(slot.movementKey, "run")
        XCTAssertEqual(slot.plannedMovementKey, "row")
        XCTAssertEqual(slot.plannedPrescription, "1000 m")
        XCTAssertEqual(slot.loadText, "1000 m in 4:15")
        XCTAssertEqual(slot.orderedSets.count, 1)
        XCTAssertEqual(slot.orderedSets.first?.durationSeconds, 255)
        XCTAssertNil(workout.logDraftJSON)
    }

    func testSetRowsAndSummaryAreSavedTogether() throws {
        try activate("Home Garage")
        let workout = makeWorkout([("back_squat", "Back squat", .squat, "3×5")])
        var draft = LogDraftBuilder.load(workout: workout, context: context)
        for index in draft.slots[0].sets.indices {
            draft.slots[0].sets[index].loadValue = 185
        }
        draft.slots[0].sets[2].reps = 4
        draft.slots[0].sets[2].rpe = 9.5
        markAllDone(&draft)

        let result = SessionCompletionService.complete(
            workout: workout, score: 82, skipDetails: false,
            slotDrafts: LogDraftBuilder.completionDrafts(draft), context: context
        )
        let slot = try XCTUnwrap(result.orderedSlotResults.first)
        XCTAssertEqual(slot.loadText, "185 lb × 5/5/4")
        XCTAssertEqual(slot.orderedSets.map(\.reps), [5, 5, 4])
        XCTAssertEqual(slot.orderedSets.last?.rpe, 9.5)
        XCTAssertEqual(ScalingEvaluator.loggedLoadPounds(slot), 185)
    }

    func testDraftAutosavesAndReloads() throws {
        let workout = makeWorkout([("back_squat", "Back squat", .squat, "5×5 @ RPE 7")])
        var draft = LogDraftBuilder.load(workout: workout, context: context)
        XCTAssertEqual(draft.slots.first?.sets.count, 5)

        draft.scoreText = "77"
        draft.slots[0].sets[0].loadValue = 205
        draft.slots[0].sets[0].isCompleted = true
        LogDraftBuilder.autosave(draft, workout: workout, context: context)
        XCTAssertNotNil(workout.logDraftJSON)

        let reloaded = LogDraftBuilder.load(workout: workout, context: context)
        XCTAssertEqual(reloaded, draft)
    }

    func testSkipSavesNoSlotsAndClearsTheDraft() throws {
        let workout = makeWorkout([("back_squat", "Back squat", .squat, "3×5")])
        LogDraftBuilder.autosave(LogDraftBuilder.load(workout: workout, context: context), workout: workout, context: context)

        let result = SessionCompletionService.complete(workout: workout, score: 0, skipDetails: true, context: context)
        XCTAssertTrue(result.slotResults.isEmpty)
        XCTAssertNil(workout.logDraftJSON)
        XCTAssertEqual(result.score, 0)
    }

    func testLastTimeReadsSavedSetsAndUnscoredSessionsSetNoScoreRecord() throws {
        try activate("Home Garage")
        let first = makeWorkout([("back_squat", "Back squat", .squat, "3×5")], daysAgo: 10)
        var draft = LogDraftBuilder.load(workout: first, context: context)
        for index in draft.slots[0].sets.indices {
            draft.slots[0].sets[index].loadValue = 185
        }
        markAllDone(&draft)
        _ = SessionCompletionService.complete(
            workout: first, score: 0, skipDetails: false,
            slotDrafts: LogDraftBuilder.completionDrafts(draft), context: context
        )

        let second = makeWorkout([("back_squat", "Back squat", .squat, "3×5")], daysAgo: 3)
        let hints = LastTimeService.hints(for: [(position: 1, movementKey: "back_squat")], workoutId: second.id, context: context)
        XCTAssertEqual(hints[1]?.summary, "3×5 @ 185 lb")
        XCTAssertNil(hints[1]?.gymName)

        let scored = SessionCompletionService.complete(workout: second, score: 60, skipDetails: true, context: context)
        let records = PersonalRecordService.records(for: scored, context: context)
        XCTAssertFalse(records.contains { $0.kind == .score }, "A blank score is not a best to beat")
    }

    func testEquipmentTakenSwapClearsOnlyThatSlotsDraftSets() throws {
        try activate("Home Garage")
        let gym = try XCTUnwrap(try GymFactory.activeGym(context: context))
        let workout = makeWorkout([
            ("bench_press", "Bench press", .press, "5×5"),
            ("back_squat", "Back squat", .squat, "5×5"),
        ], daysAgo: 0)
        var draft = LogDraftBuilder.load(workout: workout, context: context)
        XCTAssertEqual(draft.slots.map(\.movementKey), ["bench_press", "back_squat"])
        for slot in draft.slots.indices {
            for set in draft.slots[slot].sets.indices {
                draft.slots[slot].sets[set].loadValue = 185
                draft.slots[slot].sets[set].isCompleted = true
            }
        }
        draft.slots[0].notes = "bench felt good"
        draft.scoreText = "70"
        LogDraftBuilder.autosave(draft, workout: workout, context: context)

        try BusyGymService.setUnavailable(["bench"], on: workout, gym: gym, context: context)

        let saved = try XCTUnwrap(LogDraft.decode(workout.logDraftJSON))
        XCTAssertNotEqual(saved.slots[0].movementKey, "bench_press")
        XCTAssertEqual(saved.slots[0].plannedMovementKey, "bench_press")
        XCTAssertTrue(saved.slots[0].sets.allSatisfy { !$0.isCompleted && $0.loadValue != 185 })
        XCTAssertEqual(saved.slots[0].notes, "")
        XCTAssertEqual(saved.slots[1], draft.slots[1], "Slots that were not swapped keep their sets")
        XCTAssertEqual(saved.scoreText, "70")
    }

    func testReconcileKeepsMatchingCardsAndResetsChangedOnes() {
        let kept = SlotLogDraft(
            id: "a", position: 1, movementKey: "back_squat", movementName: "Back squat", pattern: "squat",
            plannedMovementKey: "back_squat", plannedPrescription: "5×5", adaptedLabel: nil, loadUnit: "lb",
            notes: "x", sets: [SetEntry(reps: 5, loadValue: 185, isCompleted: true)]
        )
        var swapped = kept
        swapped.id = "b"
        swapped.position = 2
        let freshA = SlotLogDraft(
            id: "a", position: 1, movementKey: "back_squat", movementName: "Back squat", pattern: "squat",
            plannedMovementKey: "back_squat", plannedPrescription: "5×5", adaptedLabel: nil, loadUnit: "lb",
            sets: PrescriptionParser.plannedSets(from: "5×5")
        )
        var freshB = freshA
        freshB.id = "b"
        freshB.position = 2
        freshB.movementKey = "goblet_squat"

        let result = LogDraftBuilder.reconcile(saved: LogDraft(scoreText: "60", slots: [kept, swapped]), fresh: [freshA, freshB])
        XCTAssertEqual(result.slots, [kept, freshB])
        XCTAssertEqual(result.scoreText, "60")
        XCTAssertEqual(LogDraftBuilder.reconcile(saved: nil, fresh: [freshA]).slots, [freshA])
    }

    func testWatchPayloadDecodesWithAndWithoutLastTime() throws {
        let older = #"{"id":"1-row-run","position":1,"movementName":"Run","prescription":"1000 m","pattern":"monostructural"}"#
        let decoded = try JSONDecoder.watch.decode(WatchSlotPayload.self, from: Data(older.utf8))
        XCTAssertNil(decoded.lastTime)

        var slot = decoded
        slot.lastTime = "Last: 1000 m in 4:15"
        let roundTrip = try JSONDecoder.watch.decode(WatchSlotPayload.self, from: JSONEncoder.watch.encode(slot))
        XCTAssertEqual(roundTrip.lastTime, "Last: 1000 m in 4:15")
    }
}
