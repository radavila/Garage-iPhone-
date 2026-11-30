import Foundation

/// Stimulus language — movement patterns only.
enum MovementPattern: String, CaseIterable, Identifiable, Codable {
    case squat
    case hinge
    case press
    case pull
    case monostructural
    case core

    var id: String { rawValue }

    var label: String { rawValue }
}
