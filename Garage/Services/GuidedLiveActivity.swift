import ActivityKit
import Foundation

/// Live Activity content from the guided draft. Pure, so the Lock Screen state is testable.
enum GuidedActivityContent {
    static func state(for draft: LogDraft) -> SessionActivityAttributes.ContentState? {
        guard draft.guided != nil, let slotIndex = GuidedSessionState.currentSlotIndex(draft) else { return nil }
        let slot = draft.slots[slotIndex]
        let progress = GuidedSessionState.progress(draft)
        let finished = GuidedSessionState.isFinished(draft)
        let setIndex = GuidedSessionState.currentSetIndex(draft)
        let set = setIndex.map { slot.sets[$0] }
        let restEndsAt = progress.phase == .rest ? progress.restEndsAt.map(Date.init(timeIntervalSince1970:)) : nil
        let restStartedAt = restEndsAt.map { $0.addingTimeInterval(-Double(progress.restTotalSeconds ?? 0)) }
        let next = GuidedSessionState.nextSlot(draft)

        var state = SessionActivityAttributes.ContentState(
            movementName: slot.movementName,
            slotPosition: slot.position,
            slotCount: draft.slots.count,
            setNumber: setIndex.map { $0 + 1 } ?? slot.sets.count,
            setCount: slot.sets.count,
            setId: finished ? nil : set?.id,
            phase: finished ? GuidedPhase.finished.rawValue : progress.phase.rawValue,
            restStartedAt: restStartedAt,
            restEndsAt: restEndsAt,
            setDetail: set.flatMap(detail),
            nextLine: next.map { "Up next: \($0.position). \($0.movementName)" }
        )
        if let run = draft.conditioning, run.isActive || run.phase == .scoring {
            state.conditioningLabel = run.mode.label
            state.conditioningClockStartedAt = (run.phaseStartedAt ?? run.startedAt).map(Date.init(timeIntervalSince1970:))
            state.conditioningClockEndsAt = run.phaseEndsAt.map(Date.init(timeIntervalSince1970:))
            state.conditioningCountsDown = run.mode != .forTime || run.phase == .countdown
            state.conditioningCompletedRounds = run.completedRounds
            state.conditioningCanRoundDone = run.showsRoundDone
            if run.showsRoundDone {
                state.setId = nil
            }
        }
        return state
    }

    /// `185 lb × 5`, `0:45`, `500 m`.
    static func detail(_ set: SetEntry) -> String? {
        switch set.kind {
        case .reps:
            let load = set.loadValue.map { "\(SetNumberFormat.number($0)) \(set.weightUnit.rawValue)" }
            switch (load, set.reps) {
            case let (load?, reps?): return "\(load) × \(reps)"
            case let (load?, nil): return load
            case let (nil, reps?): return "\(reps) reps"
            case (nil, nil): return nil
            }
        case .time:
            return set.durationSeconds.map(SetNumberFormat.clock)
        case .distance:
            return set.distanceMeters.map(SetNumberFormat.distance)
        }
    }
}

/// Starts, updates, and ends the guided Live Activity with local `Activity` calls (no push server).
@MainActor
final class GuidedLiveActivityController {
    static let shared = GuidedLiveActivityController()

    /// Off while hosting XCTest so unit tests never start a real Live Activity.
    private let isEnabled: Bool = {
        let env = ProcessInfo.processInfo.environment
        return env["XCTestConfigurationFilePath"] == nil && env["XCTestBundlePath"] == nil
    }()

    private init() {}

    func update(workoutId: String, title: String, isCompleted: Bool, draft: LogDraft?) {
        guard isEnabled else { return }
        guard !isCompleted, let draft, let state = GuidedActivityContent.state(for: draft) else {
            end(workoutId: workoutId)
            return
        }
        // Stale at rest or conditioning phase end, so the Lock Screen updates even if the app is not running.
        let stale = state.conditioningClockEndsAt ?? state.restEndsAt
        let content = ActivityContent(state: state, staleDate: stale)
        if let activity = activity(for: workoutId) {
            Task { await activity.update(content) }
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        _ = try? Activity.request(
            attributes: SessionActivityAttributes(workoutId: workoutId, workoutTitle: title),
            content: content,
            pushType: nil
        )
    }

    /// Ends the activity for one workout, or every guided activity when `workoutId` is nil.
    func end(workoutId: String?) {
        guard isEnabled else { return }
        for activity in Activity<SessionActivityAttributes>.activities
        where workoutId == nil || activity.attributes.workoutId == workoutId {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    var activeWorkoutIds: [String] {
        guard isEnabled else { return [] }
        return Activity<SessionActivityAttributes>.activities.map(\.attributes.workoutId)
    }

    private func activity(for workoutId: String) -> Activity<SessionActivityAttributes>? {
        Activity<SessionActivityAttributes>.activities.first { $0.attributes.workoutId == workoutId }
    }
}
