import Foundation

/// Estimated one-rep max (Epley). Android mirrors this in `OneRepMax.kt` with the same test table.
/// - Only completed barbell sets of 1–10 logged reps with a load count.
/// - Logged effort adds reps in reserve (`10 - RPE`, capped at 4) before the formula.
/// - A true single (one rep, nothing in reserve) is its own load.
enum OneRepMaxEstimator {
    static let maxReps = 10
    static let maxReserve = 4.0

    struct Estimate: Equatable {
        /// In the set's own unit.
        var value: Double
        var unit: WeightUnit

        var pounds: Double { unit.pounds(value) }

        /// `216 lb`, rounded to a whole number because it is an estimate.
        var text: String { "\(SetNumberFormat.number(value.rounded())) \(unit.rawValue)" }
    }

    static func effectiveReps(reps: Int, rpe: Double?) -> Double {
        guard let rpe else { return Double(reps) }
        return Double(reps) + min(maxReserve, max(0, 10 - rpe))
    }

    static func estimate(_ set: SetEntry, isBarbell: Bool) -> Estimate? {
        guard isBarbell, set.isCompleted, set.kind == .reps,
              let reps = set.reps, (1...maxReps).contains(reps),
              let load = set.loadValue, load > 0 else { return nil }
        let effective = effectiveReps(reps: reps, rpe: set.rpe)
        let value = effective <= 1 ? load : load * (1 + effective / 30)
        return Estimate(value: value, unit: set.weightUnit)
    }

    /// Highest estimate across sets, compared in pounds.
    static func best(_ sets: [SetEntry], isBarbell: Bool) -> Estimate? {
        sets.compactMap { estimate($0, isBarbell: isBarbell) }.max { $0.pounds < $1.pounds }
    }
}
