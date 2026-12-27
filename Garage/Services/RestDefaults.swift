import Foundation

/// Rest between sets by methodology. Conditioning (monostructural) slots inside heavier days use the
/// General conditioning value. Android mirrors this table in `GuidedSession.kt`.
enum RestDefaults {
    static let conditioningSeconds = 60
    static let step = 15
    static let maxSeconds = 600

    static func seconds(for methodology: TrainingMethodology) -> Int {
        switch methodology {
        case .strength: return 180
        case .power: return 180
        case .hypertrophy: return 90
        case .generalConditioning: return conditioningSeconds
        case .endurance: return 45
        case .hiitFatLoss: return 30
        }
    }

    static func seconds(for methodology: TrainingMethodology, pattern: String) -> Int {
        let base = seconds(for: methodology)
        guard pattern == MovementPattern.monostructural.rawValue else { return base }
        return min(base, conditioningSeconds)
    }

    static func clamped(_ seconds: Int) -> Int {
        min(max(seconds, 0), maxSeconds)
    }
}
