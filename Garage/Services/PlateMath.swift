import Foundation

/// The active gym's bars and plate sizes in one weight unit. Plate math only ever uses these values.
struct PlateInventory: Equatable, Sendable {
    var unit: WeightUnit
    /// Bar weights, heaviest first. Never empty: an empty Bar weights list reads as one default bar.
    var bars: [Double]
    /// Plate sizes from `plates` and `bumper_plates`, heaviest first. Pairs of every size are assumed.
    var plates: [Double]

    static let plateKeys = ["plates", "bumper_plates"]

    /// Nil when the gym has no barbell (or it is taken this session). Pass a profile that already
    /// excludes taken equipment so taken plates are not offered.
    static func from(profile: GymInventoryProfile, unit: WeightUnit) -> PlateInventory? {
        let barKey = EquipmentAttributeDefaults.barbellKey
        guard profile.enabledKeys.contains(barKey) else { return nil }

        var plates: [Double] = []
        for key in plateKeys where profile.enabledKeys.contains(key) {
            let from = profile.unit(for: key)
            plates += profile.values(for: key).map { convert($0, from: from, to: unit) }
        }

        var bars = profile.values(for: barKey).map { convert($0, from: profile.unit(for: barKey), to: unit) }
        if bars.isEmpty {
            let defaultUnit = plateUnit(profile: profile)
            bars = [convert(EquipmentAttributeDefaults.defaultBarWeight(unit: defaultUnit), from: defaultUnit, to: unit)]
        }
        return PlateInventory(unit: unit, bars: uniqueDescending(bars), plates: uniqueDescending(plates))
    }

    /// The profile to run plate math with for a slot, or nil when its movement does not use a barbell.
    static func slotProfile(requiredEquipmentKeys: [String], profile: GymInventoryProfile?) -> GymInventoryProfile? {
        guard let profile,
              requiredEquipmentKeys.contains(EquipmentAttributeDefaults.barbellKey),
              profile.enabledKeys.contains(EquipmentAttributeDefaults.barbellKey) else { return nil }
        return profile
    }

    /// Unit of the gym's first listed plates, which decides the default bar (45 lb or 20 kg).
    static func plateUnit(profile: GymInventoryProfile) -> EquipmentAttributeUnit {
        for key in plateKeys where profile.enabledKeys.contains(key) && profile.hasDetailedAttributes(for: key) {
            let unit = profile.unit(for: key)
            if unit == .kg || unit == .lb { return unit }
        }
        return .lb
    }

    static func convert(_ value: Double, from: EquipmentAttributeUnit, to unit: WeightUnit) -> Double {
        let pounds = from == .kg ? value * WeightUnit.poundsPerKilogram : value
        let converted = unit == .kg ? pounds / WeightUnit.poundsPerKilogram : pounds
        return (converted * 100).rounded() / 100
    }

    private static func uniqueDescending(_ values: [Double]) -> [Double] {
        var seen = Set<Int>()
        return values
            .filter { $0 > 0 }
            .sorted(by: >)
            .filter { seen.insert(Int(($0 * 100).rounded())).inserted }
    }
}

/// One way to load the bar: the bar plus the same plates on each side, heaviest plate first.
struct PlateLoad: Equatable, Sendable {
    var bar: Double
    var perSide: [Double]
    var total: Double
}

struct PlateMathResult: Equatable, Sendable {
    var target: Double
    var unit: WeightUnit
    /// The target built from this gym's bar and plates, when possible.
    var exact: PlateLoad?
    /// Nearest buildable totals below and above the target.
    var below: PlateLoad?
    var above: PlateLoad?

    /// The exact load, else the nearer of below and above (below on a tie).
    var closest: PlateLoad? {
        if let exact { return exact }
        switch (below, above) {
        case let (below?, above?):
            return (target - below.total) <= (above.total - target) ? below : above
        case let (below?, nil): return below
        case let (nil, above?): return above
        case (nil, nil): return nil
        }
    }

    /// `Per side: 45 + 25 + 5 · bar 45 lb`, `Just the bar · 45 lb`, or `Closest here: 180 lb or 185 lb`.
    var hint: String {
        if let exact { return PlateMath.text(exact, unit: unit) }
        let options = [below, above].compactMap { $0 }.map { "\(SetNumberFormat.number($0.total)) \(unit.rawValue)" }
        guard !options.isEmpty else { return "No bar here" }
        return "Closest here: " + options.joined(separator: " or ")
    }
}

/// Plates per side from the gym's own plate sizes. Assumes pairs of every listed size and never uses
/// a size the gym does not list. Android mirrors these rules in `GuidedSession.kt`.
enum PlateMath {
    /// Totals within this many units of the target count as exact, so lb/kg conversion rounding does not
    /// hide a real match.
    static let tolerance = 0.05
    /// Highest total searched, in the inventory's unit.
    static let maxTotal = 2_000.0

    static func solve(target: Double, inventory: PlateInventory) -> PlateMathResult {
        var result = PlateMathResult(target: target, unit: inventory.unit)
        guard target > 0, !inventory.bars.isEmpty else { return result }

        let plateCents = inventory.plates.map(cents).filter { $0 > 0 }
        let step = plateCents.reduce(0, gcd)
        let targetCents = cents(min(target, maxTotal))
        let toleranceCents = cents(tolerance)
        let maxPlate = plateCents.max() ?? 0

        for bar in inventory.bars {
            let barCents = cents(bar)
            let table = PerSideTable(
                plateCents: plateCents,
                step: step,
                maxPerSide: max(0, (targetCents - barCents) / 2 + maxPlate)
            )
            var exact: Int?
            var below: Int?
            var above: Int?
            for perSide in table.reachable {
                let total = barCents + 2 * perSide
                if abs(total - targetCents) <= toleranceCents {
                    if exact == nil { exact = perSide }
                } else if total < targetCents {
                    below = perSide
                } else if above == nil {
                    above = perSide
                }
            }
            let load = { (perSide: Int) in
                PlateLoad(bar: bar, perSide: table.plates(for: perSide).map(value), total: value(barCents + 2 * perSide))
            }
            if result.exact == nil, let exact { result.exact = load(exact) }
            if let below, result.below.map({ cents($0.total) < barCents + 2 * below }) ?? true {
                result.below = load(below)
            }
            if let above, result.above.map({ cents($0.total) > barCents + 2 * above }) ?? true {
                result.above = load(above)
            }
        }
        return result
    }

    /// `Per side: 45 + 25 + 5 · bar 45 lb` or `Just the bar · 45 lb`.
    static func text(_ load: PlateLoad, unit: WeightUnit) -> String {
        let bar = "\(SetNumberFormat.number(load.bar)) \(unit.rawValue)"
        guard !load.perSide.isEmpty else { return "Just the bar · \(bar)" }
        return "Per side: \(load.perSide.map(SetNumberFormat.number).joined(separator: " + ")) · bar \(bar)"
    }

    private static func cents(_ value: Double) -> Int { Int((value * 100).rounded()) }
    private static func value(_ cents: Int) -> Double { Double(cents) / 100 }

    private static func gcd(_ a: Int, _ b: Int) -> Int {
        b == 0 ? a : gcd(b, a % b)
    }

    /// Fewest plates for every reachable per-side weight, heaviest plates preferred on ties.
    private struct PerSideTable {
        let plateCents: [Int]
        let step: Int
        private var counts: [Int] = []

        init(plateCents: [Int], step: Int, maxPerSide: Int) {
            self.plateCents = plateCents.sorted(by: >)
            self.step = step
            guard step > 0 else {
                counts = [0]
                return
            }
            let slots = maxPerSide / step
            counts = Array(repeating: Int.max, count: slots + 1)
            counts[0] = 0
            if slots > 0 {
                for index in 1...slots {
                    for plate in self.plateCents {
                        let previous = index - plate / step
                        if previous >= 0, counts[previous] != Int.max, counts[previous] + 1 < counts[index] {
                            counts[index] = counts[previous] + 1
                        }
                    }
                }
            }
        }

        /// Reachable per-side weights in cents, lightest first.
        var reachable: [Int] {
            counts.indices.filter { counts[$0] != Int.max }.map { $0 * max(step, 1) }
        }

        func plates(for perSide: Int) -> [Int] {
            guard step > 0 else { return [] }
            var index = perSide / step
            var chosen: [Int] = []
            while index > 0 {
                guard let plate = plateCents.first(where: { plate in
                    let previous = index - plate / step
                    return previous >= 0 && counts[previous] != Int.max && counts[previous] == counts[index] - 1
                }) else { break }
                chosen.append(plate)
                index -= plate / step
            }
            return chosen.sorted(by: >)
        }
    }
}
