import Foundation

enum SetKind: String, Codable, CaseIterable, Sendable {
    case reps
    case time
    case distance
}

enum WeightUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case lb
    case kg

    var id: String { rawValue }

    static let poundsPerKilogram = 2.2046226218

    /// Stepper increment on Log set rows.
    var step: Double {
        switch self {
        case .lb: return 5
        case .kg: return 2.5
        }
    }

    func pounds(_ value: Double) -> Double {
        self == .kg ? value * Self.poundsPerKilogram : value
    }

    static func from(_ raw: String?) -> WeightUnit {
        switch raw?.lowercased() {
        case "kg", "kgs": return .kg
        default: return .lb
        }
    }
}

/// Value form of a set, used by Log drafts and the shared logging rules. `SetResult` stores the same fields.
struct SetEntry: Codable, Equatable, Identifiable, Sendable {
    var id: String = UUID().uuidString
    var kind: SetKind = .reps
    var reps: Int? = nil
    var loadValue: Double? = nil
    var loadUnit: String = WeightUnit.lb.rawValue
    var durationSeconds: Int? = nil
    var distanceMeters: Double? = nil
    var rpe: Double? = nil
    var isCompleted: Bool = false

    var hasValue: Bool {
        reps != nil || loadValue != nil || durationSeconds != nil || distanceMeters != nil
    }

    var weightUnit: WeightUnit { WeightUnit.from(loadUnit) }

    var loadPounds: Double? {
        loadValue.map { weightUnit.pounds($0) }
    }

    /// Copy with a fresh id, for Copy last set and Fill from last time.
    func duplicated(completed: Bool = false) -> SetEntry {
        var copy = self
        copy.id = UUID().uuidString
        copy.isCompleted = completed
        return copy
    }
}

/// How Log shows effort. Effort is stored as RPE either way; reps in reserve is `10 - RPE`.
enum EffortScale: String, CaseIterable, Identifiable, Sendable {
    case rir
    case rpe
    case off

    static let `default`: EffortScale = .rir

    var id: String { rawValue }

    var label: String {
        switch self {
        case .rir: return "Reps in reserve"
        case .rpe: return "RPE"
        case .off: return "Off"
        }
    }

    var detail: String {
        switch self {
        case .rir: return "How many more good reps you had left. 0 means none."
        case .rpe: return "Rate of perceived exertion from 6 to 10. 10 is a maximal effort."
        case .off: return "Hide effort on set rows."
        }
    }

    struct Option: Identifiable, Equatable {
        var label: String
        var rpe: Double
        var id: Double { rpe }
    }

    var options: [Option] {
        switch self {
        case .rir:
            return [
                Option(label: "RIR 0", rpe: 10),
                Option(label: "RIR 1", rpe: 9),
                Option(label: "RIR 2", rpe: 8),
                Option(label: "RIR 3", rpe: 7),
                Option(label: "RIR 4+", rpe: 6),
            ]
        case .rpe:
            return stride(from: 6.0, through: 10.0, by: 0.5).map {
                Option(label: "RPE \(SetNumberFormat.number($0))", rpe: $0)
            }
        case .off:
            return []
        }
    }

    func label(forRPE rpe: Double) -> String {
        switch self {
        case .rir:
            let reserve = 10 - rpe
            if reserve >= 4 { return "RIR 4+" }
            return "RIR \(SetNumberFormat.number(max(0, reserve)))"
        case .rpe, .off:
            return "RPE \(SetNumberFormat.number(rpe))"
        }
    }
}

enum SetNumberFormat {
    /// `185` for whole numbers, `182.5` otherwise.
    static func number(_ value: Double) -> String {
        if value.rounded() == value, abs(value) < 1_000_000 {
            return String(Int(value))
        }
        var text = String(format: "%.2f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    /// `m:ss`, or `h:mm:ss` at an hour or more.
    static func clock(_ seconds: Int) -> String {
        let total = max(0, seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    static let metersPerMile = 1609.344

    /// `1000 m`, or `1 mile` / `2 miles` for whole miles.
    static func distance(_ meters: Double) -> String {
        let miles = meters / metersPerMile
        let wholeMiles = miles.rounded()
        if wholeMiles >= 1, abs(miles - wholeMiles) < 0.001 {
            return wholeMiles == 1 ? "1 mile" : "\(Int(wholeMiles)) miles"
        }
        return "\(number(meters)) m"
    }
}
