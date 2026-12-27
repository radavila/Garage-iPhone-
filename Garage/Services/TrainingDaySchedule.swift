import Foundation

/// Maps weekdays to methodology blueprint days when the user trains fewer days than the
/// built-in seven-day week. Shared rule: Android `TrainingDaySchedule` uses the same tables.
enum TrainingDaySchedule {
    static let allowedDays = 2...6

    /// Weekday offsets (Mon = 0) that carry a session for each days-per-week choice.
    static func trainingOffsets(daysPerWeek: Int) -> [Int] {
        switch clamp(daysPerWeek) {
        case 2: return [0, 3]
        case 3: return [0, 2, 4]
        case 4: return [0, 1, 3, 4]
        case 5: return [0, 1, 3, 4, 6]
        default: return [0, 1, 2, 3, 4, 6]
        }
    }

    /// Blueprint day indices, most important first. Index 5 is each blueprint's Rest day.
    static func priority(for methodology: TrainingMethodology) -> [Int] {
        switch methodology {
        case .strength: return [0, 1, 3, 4, 2, 6]
        case .hypertrophy: return [0, 1, 4, 2, 3, 6]
        case .power: return [0, 1, 2, 3, 4, 6]
        case .generalConditioning: return [0, 2, 3, 1, 4, 6]
        case .endurance: return [0, 1, 2, 3, 6, 4]
        case .hiitFatLoss: return [0, 1, 2, 3, 4, 6]
        }
    }

    /// Blueprint index to run on `offset`, or nil for a Rest day.
    /// `daysPerWeek == 0` keeps the built-in week, so the offset maps to itself.
    static func blueprintIndex(
        offset: Int,
        daysPerWeek: Int,
        methodology: TrainingMethodology
    ) -> Int? {
        guard daysPerWeek > 0 else { return offset }
        let offsets = trainingOffsets(daysPerWeek: daysPerWeek)
        guard let slot = offsets.firstIndex(of: offset) else { return nil }
        let chosen = priority(for: methodology).prefix(offsets.count).sorted()
        return chosen[slot]
    }

    static func clamp(_ daysPerWeek: Int) -> Int {
        min(max(daysPerWeek, allowedDays.lowerBound), allowedDays.upperBound)
    }
}
