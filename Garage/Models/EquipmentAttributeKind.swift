import Foundation

/// How a catalog equipment key is detailed in a gym inventory.
enum EquipmentAttributeKind: String, Codable, CaseIterable, Sendable {
    case none
    case weightSet
    case heightSet

    var editorTitle: String {
        switch self {
        case .none: return "Details"
        case .weightSet: return "Weights"
        case .heightSet: return "Heights"
        }
    }

    var emptyHint: String {
        switch self {
        case .none: return ""
        case .weightSet: return "Add the dumbbell / kettlebell / ball weights this gym has."
        case .heightSet: return "Add the plyo box heights available here."
        }
    }
}

enum EquipmentAttributeUnit: String, Codable, CaseIterable, Sendable {
    case lb
    case kg
    case inch
    case cm

    var shortLabel: String {
        switch self {
        case .lb: return "lb"
        case .kg: return "kg"
        case .inch: return "in"
        case .cm: return "cm"
        }
    }

    static func units(for kind: EquipmentAttributeKind) -> [EquipmentAttributeUnit] {
        switch kind {
        case .none: return []
        case .weightSet: return [.lb, .kg]
        case .heightSet: return [.inch, .cm]
        }
    }
}

/// Static catalog defaults for attribute kinds and starter inventories.
enum EquipmentAttributeDefaults {
    static func kind(for equipmentKey: String) -> EquipmentAttributeKind {
        switch equipmentKey {
        case "dumbbells", "kettlebells", "medicine_ball", "wall_ball", "plates", "bumper_plates":
            return .weightSet
        case "box":
            return .heightSet
        default:
            return .none
        }
    }

    static func unit(for equipmentKey: String) -> EquipmentAttributeUnit {
        switch kind(for: equipmentKey) {
        case .heightSet: return .inch
        case .weightSet, .none: return .lb
        }
    }

    /// Suggested discrete values when enabling a row or applying a template.
    static func suggestedValues(for equipmentKey: String) -> [Double] {
        switch equipmentKey {
        case "dumbbells":
            return [10, 15, 20, 25, 30, 35, 40, 45, 50]
        case "kettlebells":
            return [18, 26, 35, 44, 53]
        case "medicine_ball", "wall_ball":
            return [10, 14, 20]
        case "plates", "bumper_plates":
            return [2.5, 5, 10, 25, 35, 45]
        case "box":
            return [20, 24, 30]
        default:
            return []
        }
    }

    static func formatValue(_ value: Double) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }
        return String(format: "%g", value)
    }

    static func formatSummary(values: [Double], unit: EquipmentAttributeUnit) -> String? {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return nil }
        if sorted.count == 1 {
            return "\(formatValue(sorted[0])) \(unit.shortLabel)"
        }
        if kindImpliesRange(sorted) {
            return "\(formatValue(sorted.first!))–\(formatValue(sorted.last!)) \(unit.shortLabel)"
        }
        let joined = sorted.prefix(6).map(formatValue).joined(separator: " / ")
        let suffix = sorted.count > 6 ? "…" : ""
        return "\(joined)\(suffix) \(unit.shortLabel)"
    }

    private static func kindImpliesRange(_ sorted: [Double]) -> Bool {
        guard sorted.count >= 4 else { return false }
        // Treat evenly stepped sets (dumbbell racks) as a range in the summary.
        let steps = zip(sorted, sorted.dropFirst()).map { $1 - $0 }
        guard let first = steps.first else { return false }
        return steps.allSatisfy { abs($0 - first) < 0.01 }
    }
}
