import Foundation
import SwiftData

/// Singleton-style settings row. Methodology is Settings/More-only; active gym drives adaptation.
@Model
final class UserSettings {
    /// Singleton row id (`default`) — uniqueness via seed fetch, not CloudKit unique attr.
    var id: String
    /// Persisted methodology key — see `TrainingMethodology`.
    var methodologyKey: String
    /// User-set fitness level. Default `training` so existing plans stay the same.
    var fitnessLevelKey: String = FitnessLevel.default.rawValue
    /// Active gym for Today adaptation + result stamping (`Gym.id`).
    var activeGymId: String?
    /// When true and HealthKit write access is granted, completed sessions are saved to Apple Health.
    var appleHealthSyncEnabled: Bool = false
    /// Set when first-run setup finishes or is skipped. Nil means onboarding still shows.
    var onboardingCompletedAt: Date? = nil
    /// Training days per week chosen in setup (2–6). 0 keeps the methodology's built-in week.
    var trainingDaysPerWeek: Int = 0
    /// Time bias applied to newly generated days — see `TimeBias.rawValue`.
    var defaultTimeBiasKey: String = TimeBias.planned.rawValue
    /// `rir` / `rpe` / `off` — how Log shows effort. Stored effort is always RPE.
    var effortScaleKey: String = EffortScale.default.rawValue
    /// Comma-separated `LimitationFlag` keys. Empty means none. CloudKit-safe default.
    var limitationFlagKeys: String = ""
    /// Last-used Today scaling preset per gym (`gymId=preset` pairs). Empty means Rx. CloudKit-safe default.
    var scalingPresetByGym: String = ""
    /// Start countdown before conditioning timers and timed sets. Default on.
    var timerCountdownEnabled: Bool = true
    /// Countdown length in seconds. 5 or 10. Default 10.
    var timerCountdownSeconds: Int = 10
    /// Interval and countdown beeps. Default on.
    var timerBeepsEnabled: Bool = true
    /// Spoken cues for intervals and station rotation. Default on.
    var timerVoiceEnabled: Bool = true
    /// Speech rate. 0.5 matches the system default.
    var timerVoiceRate: Double = 0.5
    /// When true, cues stay quiet while the silent switch is on.
    var timerRespectSilentSwitch: Bool = false
    var updatedAt: Date

    init(
        id: String = "default",
        methodologyKey: String = TrainingMethodology.default.rawValue,
        fitnessLevelKey: String = FitnessLevel.default.rawValue,
        activeGymId: String? = nil,
        appleHealthSyncEnabled: Bool = false,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.methodologyKey = methodologyKey
        self.fitnessLevelKey = fitnessLevelKey
        self.activeGymId = activeGymId
        self.appleHealthSyncEnabled = appleHealthSyncEnabled
        self.updatedAt = updatedAt
    }

    var methodology: TrainingMethodology {
        get { TrainingMethodology(rawValue: methodologyKey) ?? .default }
        set {
            methodologyKey = newValue.rawValue
            updatedAt = .now
        }
    }

    var fitnessLevel: FitnessLevel {
        get { FitnessLevel(rawValue: fitnessLevelKey) ?? .default }
        set {
            fitnessLevelKey = newValue.rawValue
            updatedAt = .now
        }
    }

    var defaultTimeBias: TimeBias {
        get { TimeBias(rawValue: defaultTimeBiasKey) ?? .planned }
        set {
            defaultTimeBiasKey = newValue.rawValue
            updatedAt = .now
        }
    }

    var hasCompletedOnboarding: Bool { onboardingCompletedAt != nil }

    var effortScale: EffortScale {
        get { EffortScale(rawValue: effortScaleKey) ?? .default }
        set {
            effortScaleKey = newValue.rawValue
            updatedAt = .now
        }
    }

    var limitationFlags: Set<LimitationFlag> {
        get { LimitationFlag.parse(limitationFlagKeys) }
        set {
            limitationFlagKeys = LimitationFlag.store(newValue)
            updatedAt = .now
        }
    }
}
