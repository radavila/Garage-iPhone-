import Foundation
import SwiftData

/// Singleton-style settings row. Methodology is Settings/More-only; active gym drives adaptation.
@Model
final class UserSettings {
    @Attribute(.unique) var id: String
    /// Persisted methodology key — see `TrainingMethodology`.
    var methodologyKey: String
    /// Active gym for Today adaptation + result stamping (`Gym.id`).
    var activeGymId: String?
    var updatedAt: Date

    init(
        id: String = "default",
        methodologyKey: String = TrainingMethodology.default.rawValue,
        activeGymId: String? = nil,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.methodologyKey = methodologyKey
        self.activeGymId = activeGymId
        self.updatedAt = updatedAt
    }

    var methodology: TrainingMethodology {
        get { TrainingMethodology(rawValue: methodologyKey) ?? .default }
        set {
            methodologyKey = newValue.rawValue
            updatedAt = .now
        }
    }
}
