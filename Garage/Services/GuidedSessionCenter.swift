import Foundation
import SwiftData

/// One path for guided session changes made outside the guided view (Live Activity and Watch **Set done**), and
/// the side effects of every guided change: Live Activity, rest notification, and the Watch mirror.
@MainActor
final class GuidedSessionCenter: ObservableObject {
    static let shared = GuidedSessionCenter()

    /// Bumped after an outside change, so an open guided view reloads its draft.
    @Published private(set) var externalRevision = 0

    private var modelContext: ModelContext?

    private init() {}

    func activate(modelContext: ModelContext) {
        self.modelContext = modelContext
        GuidedIntentHandler.onCompleteSet = { [weak self] workoutId, setId in
            self?.completeSetExternally(workoutId: workoutId, setId: setId)
        }
        GuidedIntentHandler.onRoundDone = { [weak self] workoutId, completedRounds in
            self?.roundDoneExternally(workoutId: workoutId, expectedCompleted: completedRounds)
        }
        endStaleActivities()
    }

    /// **Set done** from the Live Activity or the Watch. Ignored when `setId` is no longer the next open set,
    /// so a repeated tap never marks two sets.
    @discardableResult
    func completeSetExternally(workoutId: String, setId: String, now: Date = .now) -> Bool {
        guard let context = modelContext,
              let workout = Self.workout(id: workoutId, context: context),
              !workout.isCompleted,
              let draft = LogDraft.decode(workout.logDraftJSON),
              draft.guided != nil else { return false }
        let (next, applied) = GuidedSessionState.completeSetExternally(
            draft,
            expectedSetId: setId,
            methodology: workout.methodology,
            now: now
        )
        guard applied else { return false }
        LogDraftBuilder.autosave(next, workout: workout, context: context)
        didChange(workout: workout, draft: next)
        externalRevision += 1
        return true
    }

    /// **Round done** from the Live Activity or the Watch. Ignored when the completed-round count no longer matches.
    @discardableResult
    func roundDoneExternally(workoutId: String, expectedCompleted: Int, now: Date = .now) -> Bool {
        guard let context = modelContext,
              let workout = Self.workout(id: workoutId, context: context),
              !workout.isCompleted,
              var draft = LogDraft.decode(workout.logDraftJSON),
              let run = draft.conditioning else { return false }
        let (next, applied) = ConditioningTimer.roundDone(run, expectedRound: expectedCompleted, now: now)
        guard applied else { return false }
        draft.conditioning = next
        LogDraftBuilder.autosave(draft, workout: workout, context: context)
        didChange(workout: workout, draft: draft)
        externalRevision += 1
        return true
    }

    /// Call after any guided draft change.
    func didChange(workout: Workout, draft: LogDraft) {
        GuidedLiveActivityController.shared.update(
            workoutId: workout.id,
            title: workout.title,
            isCompleted: workout.isCompleted,
            draft: draft
        )
        if let endsAt = draft.guided?.restEndsAt, draft.guided?.phase == .rest {
            RestAlertScheduler.schedule(
                endsAt: Date(timeIntervalSince1970: endsAt),
                nextMovementName: GuidedSessionState.currentSlot(draft)?.movementName
            )
        } else {
            RestAlertScheduler.cancel()
        }
        ConditioningAlertScheduler.schedule(run: draft.conditioning)
        PhoneWatchBridge.shared.publishTodayIfPossible()
    }

    /// The session was saved or skipped: end the Live Activity and the pending rest alert.
    func end(workoutId: String) {
        GuidedLiveActivityController.shared.end(workoutId: workoutId)
        RestAlertScheduler.cancel()
        ConditioningAlertScheduler.cancel()
    }

    /// Live Activities left from a session that was completed or whose draft was cleared.
    func endStaleActivities() {
        guard let context = modelContext else { return }
        for workoutId in GuidedLiveActivityController.shared.activeWorkoutIds {
            let workout = Self.workout(id: workoutId, context: context)
            if workout == nil || workout?.isCompleted == true || LogDraft.decode(workout?.logDraftJSON)?.guided == nil {
                GuidedLiveActivityController.shared.end(workoutId: workoutId)
            }
        }
    }

    static func workout(id: String, context: ModelContext) -> Workout? {
        var descriptor = FetchDescriptor<Workout>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }
}
