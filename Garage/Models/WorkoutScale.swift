import Foundation

/// User-chosen training preference. Not a medical assessment.
enum FitnessLevel: String, CaseIterable, Identifiable, Codable {
    case starting
    case building
    case training
    case advanced

    var id: String { rawValue }

    var label: String {
        switch self {
        case .starting: return "Starting"
        case .building: return "Building"
        case .training: return "Training"
        case .advanced: return "Advanced"
        }
    }

    var detail: String {
        switch self {
        case .starting:
            return "Lower volume and effort, shorter planned time, and lighter gym loads."
        case .building:
            return "A modest step up from Starting."
        case .training:
            return "Current planned volume, minutes, and effort."
        case .advanced:
            return "Higher volume or effort, and heavier loads this gym actually has."
        }
    }

    static let `default`: FitnessLevel = .training
}

enum MethodologySource: String, Codable {
    case settings
    case override
}

enum TimeBias: String, CaseIterable, Identifiable, Codable {
    case shorter
    case planned
    case longer

    var id: String { rawValue }

    var label: String {
        switch self {
        case .shorter: return "Shorter"
        case .planned: return "Planned"
        case .longer: return "Longer"
        }
    }
}

enum LoadBias: String, CaseIterable, Identifiable, Codable {
    case lighter
    case prescribed
    case heavier

    var id: String { rawValue }

    var label: String {
        switch self {
        case .lighter: return "Lighter"
        case .prescribed: return "As prescribed"
        case .heavier: return "Heavier"
        }
    }
}

enum TimeFit: String, Codable {
    case shorter
    case matched
    case longer
    case unknown

    var label: String {
        switch self {
        case .shorter: return "Shorter than planned"
        case .matched: return "Matched planned time"
        case .longer: return "Longer than planned"
        case .unknown: return "Not enough time data"
        }
    }
}

enum LoadFit: String, Codable {
    case lighter
    case matched
    case heavier
    case unknown

    var label: String {
        switch self {
        case .lighter: return "Lighter than scaled plan"
        case .matched: return "Matched scaled loads"
        case .heavier: return "Heavier than scaled plan"
        case .unknown: return "Not enough load data"
        }
    }
}
