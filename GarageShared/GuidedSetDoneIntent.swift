import AppIntents
import Foundation

/// **Set done** on the Live Activity. A `LiveActivityIntent` runs in the app's process, where
/// `GuidedIntentHandler` is set at launch, so the tap goes through the same state machine as the guided view.
struct GuidedSetDoneIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Set done"
    static var description = IntentDescription("Marks the current set done and starts rest.")
    static var openAppWhenRun = false

    @Parameter(title: "Workout")
    var workoutId: String

    @Parameter(title: "Set")
    var setId: String

    init() {}

    init(workoutId: String, setId: String) {
        self.workoutId = workoutId
        self.setId = setId
    }

    func perform() async throws -> some IntentResult {
        await GuidedIntentHandler.completeSet(workoutId: workoutId, setId: setId)
        return .result()
    }
}

/// **Round done** on the Live Activity while a conditioning timer is running.
struct ConditioningRoundDoneIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Round done"
    static var description = IntentDescription("Counts one finished round on the conditioning timer.")
    static var openAppWhenRun = false

    @Parameter(title: "Workout")
    var workoutId: String

    @Parameter(title: "Completed rounds")
    var completedRounds: Int

    init() {}

    init(workoutId: String, completedRounds: Int) {
        self.workoutId = workoutId
        self.completedRounds = completedRounds
    }

    func perform() async throws -> some IntentResult {
        await GuidedIntentHandler.roundDone(workoutId: workoutId, completedRounds: completedRounds)
        return .result()
    }
}

/// App-side hook for Live Activity taps. Nil in the widget extension, which never runs `perform`.
enum GuidedIntentHandler {
    @MainActor static var onCompleteSet: ((_ workoutId: String, _ setId: String) -> Void)?
    @MainActor static var onRoundDone: ((_ workoutId: String, _ completedRounds: Int) -> Void)?

    @MainActor
    static func completeSet(workoutId: String, setId: String) {
        onCompleteSet?(workoutId, setId)
    }

    @MainActor
    static func roundDone(workoutId: String, completedRounds: Int) {
        onRoundDone?(workoutId, completedRounds)
    }
}
