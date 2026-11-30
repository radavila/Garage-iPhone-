import Foundation
import SwiftData

/// Singleton-style settings row. Active methodology lives here only (Settings / More).
@Model
final class UserSettings {
    @Attribute(.unique) var id: String
    /// Persisted methodology key — see `TrainingMethodology`.
    var methodologyKey: String
    var updatedAt: Date

    init(
        id: String = "default",
        methodologyKey: String = TrainingMethodology.default.rawValue,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.methodologyKey = methodologyKey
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
