import Foundation
import SwiftData

/// Logged outcome for a completed workout.
@Model
final class SessionResult {
    /// Stable id — app-level uniqueness; CloudKit sync forbids @Attribute(.unique).
    var id: String
    var workoutId: String
    var score: Int
    var loggedAt: Date
    var notes: String
    /// Gym profile active when this result was logged (`Gym.id`).
    var gymId: String?
    /// UUID string of the `HKWorkout` saved to Apple Health (nil if not synced).
    var healthKitWorkoutUUID: String?
    /// Copied from `Workout.startedAt` when Completed is tapped.
    var startedAt: Date? = nil
    /// `Workout.completedAt` at save. Written when Completed is tapped, not when the button is pressed.
    var endedAt: Date? = nil
    /// `endedAt - startedAt` in seconds. Empty when start was never stored.
    var durationSeconds: Int? = nil
    /// `short` / `medium` / `long` from `durationSeconds`. Never copied from `estimatedMinutes`.
    var timeDomain: String? = nil
    /// Scaled planned minutes at completion. Not used as logged duration.
    var plannedMinutes: Int? = nil
    var timeBias: String? = nil
    var loadBias: String? = nil
    var fitnessLevelKey: String? = nil
    var methodologyKey: String? = nil
    /// `shorter` / `matched` / `longer` / `unknown`
    var timeFit: String? = nil
    /// `lighter` / `matched` / `heavier` / `unknown`
    var loadFit: String? = nil
    /// `none` / `partial` / `completed` / `skipped`. Missing warm-up is never a missed workout.
    var warmUpStatus: String? = nil
    /// Copy of the day's `WarmUpLog` JSON at save.
    var warmUpJSON: String? = nil
    /// `intervals` / `asManyRounds` / `forTime` when a conditioning timer finished this session.
    var conditioningMode: String? = nil
    /// Timer score such as `8/8 rounds`, `7 + 12`, or `12:34 · 5 rounds`.
    var conditioningScore: String? = nil
    /// Copy of the finished `ConditioningRun` JSON at save.
    var conditioningJSON: String? = nil

    @Relationship(deleteRule: .cascade, inverse: \SlotResult.sessionResult)
    var slotResults: [SlotResult]

    init(
        id: String = UUID().uuidString,
        workoutId: String,
        score: Int,
        loggedAt: Date = .now,
        notes: String = "",
        gymId: String? = nil,
        healthKitWorkoutUUID: String? = nil,
        startedAt: Date? = nil,
        endedAt: Date? = nil,
        durationSeconds: Int? = nil,
        timeDomain: String? = nil,
        plannedMinutes: Int? = nil,
        timeBias: String? = nil,
        loadBias: String? = nil,
        fitnessLevelKey: String? = nil,
        methodologyKey: String? = nil,
        timeFit: String? = nil,
        loadFit: String? = nil,
        warmUpStatus: String? = nil,
        warmUpJSON: String? = nil,
        conditioningMode: String? = nil,
        conditioningScore: String? = nil,
        conditioningJSON: String? = nil,
        slotResults: [SlotResult] = []
    ) {
        self.id = id
        self.workoutId = workoutId
        self.score = score
        self.loggedAt = loggedAt
        self.notes = notes
        self.gymId = gymId
        self.healthKitWorkoutUUID = healthKitWorkoutUUID
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.durationSeconds = durationSeconds
        self.timeDomain = timeDomain
        self.plannedMinutes = plannedMinutes
        self.timeBias = timeBias
        self.loadBias = loadBias
        self.fitnessLevelKey = fitnessLevelKey
        self.methodologyKey = methodologyKey
        self.timeFit = timeFit
        self.loadFit = loadFit
        self.warmUpStatus = warmUpStatus
        self.warmUpJSON = warmUpJSON
        self.conditioningMode = conditioningMode
        self.conditioningScore = conditioningScore
        self.conditioningJSON = conditioningJSON
        self.slotResults = slotResults
    }

    var timeFitValue: TimeFit {
        TimeFit(rawValue: timeFit ?? "") ?? .unknown
    }

    var loadFitValue: LoadFit {
        LoadFit(rawValue: loadFit ?? "") ?? .unknown
    }

    var scalingLine: String {
        "Time: \(timeFitValue.label) · Load: \(loadFitValue.label)"
    }

    /// `Intervals · 8/8 rounds` when a timer score was saved.
    var conditioningLine: String? {
        guard let mode = conditioningMode.flatMap(ConditioningMode.init(rawValue:)),
              let score = conditioningScore, !score.isEmpty else { return nil }
        return "\(mode.label) · \(score)"
    }

    var orderedSlotResults: [SlotResult] {
        slotResults.sorted { $0.position < $1.position }
    }
}
