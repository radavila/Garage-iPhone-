import Foundation

/// Body areas the user asks Sweat Buddy to train around. Non-medical: no diagnosis.
enum LimitationFlag: String, CaseIterable, Identifiable, Codable, Sendable {
    case knees
    case shoulders
    case lowerBack = "lower_back"
    case hips
    case wristsElbows = "wrists_elbows"
    case ankles
    case neck
    case none

    var id: String { rawValue }

    var label: String {
        switch self {
        case .knees: return "Knees"
        case .shoulders: return "Shoulders"
        case .lowerBack: return "Lower back"
        case .hips: return "Hips"
        case .wristsElbows: return "Wrists/elbows"
        case .ankles: return "Ankles"
        case .neck: return "Neck"
        case .none: return "None"
        }
    }

    /// Body-area flags only. `none` is exclusive UI, not a stored constraint.
    static var bodyAreas: [LimitationFlag] {
        allCases.filter { $0 != .none }
    }

    static let prompt = "Anything we should train around?"
    static let promptDetail = "Pick any that apply. This is your choice, not a diagnosis. Sweat Buddy only swaps movements and never drops a slot."

    static func parse(_ stored: String) -> Set<LimitationFlag> {
        let keys = stored
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var flags = Set(keys.compactMap(LimitationFlag.init(rawValue:)))
        flags.remove(.none)
        return flags
    }

    static func store(_ flags: Set<LimitationFlag>) -> String {
        bodyAreas.filter { flags.contains($0) }.map(\.rawValue).joined(separator: ",")
    }

    /// Toggle a chip. `none` clears every body-area flag. A body-area flag clears `none`.
    static func toggling(_ flag: LimitationFlag, in current: Set<LimitationFlag>) -> Set<LimitationFlag> {
        if flag == .none { return [] }
        var next = current
        next.remove(.none)
        if next.contains(flag) {
            next.remove(flag)
        } else {
            next.insert(flag)
        }
        return next
    }

    static func isSelected(_ flag: LimitationFlag, in current: Set<LimitationFlag>) -> Bool {
        flag == .none ? current.isEmpty : current.contains(flag)
    }
}
