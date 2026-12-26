import Foundation

/// Active training methodology keys. Settings is the default; Today and Week may override one workout.
/// Descriptive labels — no branded company or sport-trademark names.
enum TrainingMethodology: String, CaseIterable, Identifiable, Codable {
    case strength
    case hypertrophy
    case power
    case generalConditioning = "general_conditioning"
    case endurance
    case hiitFatLoss = "hiit_fat_loss"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .strength: return "Strength"
        case .hypertrophy: return "Hypertrophy"
        case .power: return "Power"
        case .generalConditioning: return "General conditioning"
        case .endurance: return "Endurance"
        case .hiitFatLoss: return "HIIT · fat loss"
        }
    }

    var designIntent: String {
        switch self {
        case .strength:
            return "Heavy compound emphasis, lower reps, longer rest; squat/hinge/press/pull priority."
        case .hypertrophy:
            return "Moderate loads, higher volume, controlled tempo; accessory density."
        case .power:
            return "Explosive intent, olympic-style lift patterns and jumps where equipment allows; quality over fatigue."
        case .generalConditioning:
            return "Balanced strength + monostructural + mixed sessions across the week."
        case .endurance:
            return "Monostructural-forward (run/row/bike/swim-equivalent), aerobic sessions, lighter strength support."
        case .hiitFatLoss:
            return "Short intervals, higher density, calorie-biased conditioning; strength kept simple and sustainable."
        }
    }

    static let `default`: TrainingMethodology = .generalConditioning
}
