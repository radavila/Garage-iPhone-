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

/// App-side hook for Live Activity taps. Nil in the widget extension, which never runs `perform`.
enum GuidedIntentHandler {
    @MainActor static var onCompleteSet: ((_ workoutId: String, _ setId: String) -> Void)?

    @MainActor
    static func completeSet(workoutId: String, setId: String) {
        onCompleteSet?(workoutId, setId)
    }
}
