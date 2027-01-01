import Foundation

/// Snapshot of a gym’s enabled gear **and** attribute detail for programming.
struct GymInventoryProfile: Equatable, Sendable {
    var enabledKeys: Set<String>
    /// equipmentKey → sorted unique values
    var valuesByKey: [String: [Double]]
    var unitByKey: [String: EquipmentAttributeUnit]

    static let empty = GymInventoryProfile(enabledKeys: [], valuesByKey: [:], unitByKey: [:])

    static func from(gym: Gym) -> GymInventoryProfile {
        var values: [String: [Double]] = [:]
        var units: [String: EquipmentAttributeUnit] = [:]
        var keys = Set<String>()
        for row in gym.equipment where row.enabled {
            keys.insert(row.equipmentKey)
            let parsed = row.attributeValues
            if !parsed.isEmpty {
                values[row.equipmentKey] = parsed
            }
            units[row.equipmentKey] = row.attributeUnit
        }
        return GymInventoryProfile(enabledKeys: keys, valuesByKey: values, unitByKey: units)
    }

    /// Same gym limited to these keys. Never adds gear the gym lacks.
    func keeping(_ keys: Set<String>) -> GymInventoryProfile {
        excluding(enabledKeys.subtracting(keys))
    }

    /// Same gym with some equipment unavailable. Only removes keys; never adds gear the gym lacks.
    func excluding(_ keys: some Sequence<String>) -> GymInventoryProfile {
        let removed = Set(keys)
        guard !removed.isEmpty else { return self }
        return GymInventoryProfile(
            enabledKeys: enabledKeys.subtracting(removed),
            valuesByKey: valuesByKey.filter { !removed.contains($0.key) },
            unitByKey: unitByKey.filter { !removed.contains($0.key) }
        )
    }

    func values(for equipmentKey: String) -> [Double] {
        valuesByKey[equipmentKey] ?? []
    }

    func unit(for equipmentKey: String) -> EquipmentAttributeUnit {
        unitByKey[equipmentKey] ?? EquipmentAttributeDefaults.unit(for: equipmentKey)
    }

    func hasDetailedAttributes(for equipmentKey: String) -> Bool {
        !(valuesByKey[equipmentKey] ?? []).isEmpty
    }

    /// Preferred load/height for prescriptions: median of available values.
    func preferredValue(for equipmentKey: String) -> Double? {
        preferredValue(for: equipmentKey, fitness: .training)
    }

    /// Fitness-aware stamp target. Training stays the median. Other levels stay inside stored values.
    func preferredValue(for equipmentKey: String, fitness: FitnessLevel) -> Double? {
        let vals = values(for: equipmentKey)
        guard !vals.isEmpty else { return nil }
        switch fitness {
        case .starting:
            return vals[max(0, vals.count / 4)]
        case .building:
            return vals[max(0, vals.count / 3)]
        case .training:
            return vals[vals.count / 2]
        case .advanced:
            return vals[min(vals.count - 1, (vals.count * 3) / 4)]
        }
    }

    func summary(for equipmentKey: String) -> String? {
        EquipmentAttributeDefaults.formatSummary(
            values: values(for: equipmentKey),
            unit: unit(for: equipmentKey)
        )
    }
}

/// Appends gym-aware load/height detail onto free-text prescriptions.
enum PrescriptionTuning {
    /// Equipment keys we may stamp onto a prescription, in preference order. Plates are not here: a plate
    /// size is not a barbell working load, and the gym stores no working loads to stamp instead.
    static let attributePreference = [
        "dumbbells", "kettlebells", "medicine_ball", "wall_ball", "box",
    ]

    static func apply(
        base: String,
        requiredEquipmentKeys: [String],
        profile: GymInventoryProfile,
        fitness: FitnessLevel = .training
    ) -> String {
        var trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return base }

        if requiredEquipmentKeys.contains(EquipmentAttributeDefaults.barbellKey) {
            trimmed = removingPlateSizeStamp(trimmed, profile: profile)
        }

        guard let key = attributePreference.first(where: {
            requiredEquipmentKeys.contains($0) && profile.hasDetailedAttributes(for: $0)
        }) else {
            return trimmed
        }

        let available = profile.values(for: key)
        let unit = profile.unit(for: key)
        let unitNeedle = " \(unit.shortLabel)"

        // If the copy already names a load/height in this unit, snap to nearest inventory value.
        if let parsed = parseTrailingMeasure(in: trimmed, unitLabel: unit.shortLabel),
           let nearest = nearest(to: parsed, in: available) {
            let stamp = "\(EquipmentAttributeDefaults.formatValue(nearest)) \(unit.shortLabel)"
            if abs(nearest - parsed) < 0.01 {
                return trimmed
            }
            if let range = trimmed.range(of: "\(EquipmentAttributeDefaults.formatValue(parsed))\(unitNeedle)", options: .caseInsensitive)
                ?? trimmed.range(of: "\(Int(parsed))\(unitNeedle)", options: .caseInsensitive) {
                return trimmed.replacingCharacters(in: range, with: stamp)
            }
            return "\(trimmed) · \(stamp)"
        }

        // Already mentions some other unit — leave coach/user copy alone.
        let lower = trimmed.lowercased()
        if lower.contains(" lb") || lower.contains(" kg") || lower.contains(" in") || lower.contains(" cm") {
            return trimmed
        }

        guard let value = profile.preferredValue(for: key, fitness: fitness) else { return trimmed }
        let stamp = "\(EquipmentAttributeDefaults.formatValue(value)) \(unit.shortLabel)"
        return "\(trimmed) · \(stamp)"
    }

    static func apply(
        base: String,
        movement: Movement?,
        profile: GymInventoryProfile,
        fitness: FitnessLevel = .training
    ) -> String {
        apply(
            base: base,
            requiredEquipmentKeys: movement?.requiredEquipmentKeys ?? [],
            profile: profile,
            fitness: fitness
        )
    }

    /// True when the movement uses gear whose weight or height can be stamped onto a prescription.
    static func canCarryStamp(requiredEquipmentKeys: [String]) -> Bool {
        requiredEquipmentKeys.contains(where: attributePreference.contains)
    }

    /// Barbell plans written before plate stamps were dropped can end in a plate size (`5×5 @ RPE 7 · 25 lb`).
    /// A trailing load lighter than the gym's lightest bar cannot be a barbell total, so it is removed.
    /// Coach loads at or above the bar (`5×5 · 135 lb`) stay.
    static func removingPlateSizeStamp(_ text: String, profile: GymInventoryProfile) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"\s·\s(\d+(?:\.\d+)?)\s(lb|kg)$"#, options: [.caseInsensitive]) else {
            return text
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              let valueRange = Range(match.range(at: 1), in: text),
              let unitRange = Range(match.range(at: 2), in: text),
              let value = Double(text[valueRange]) else { return text }
        let unit = WeightUnit.from(String(text[unitRange]))
        let bars = PlateInventory.from(profile: profile, unit: unit)?.bars
            ?? [EquipmentAttributeDefaults.defaultBarWeight(unit: unit == .kg ? .kg : .lb)]
        guard let lightest = bars.min(), value < lightest else { return text }
        return removingStamp(text)
    }

    /// Drops a trailing ` · 30 lb` stamp, the form `apply` appends from gym gear.
    static func removingStamp(_ text: String) -> String {
        text.replacingOccurrences(
            of: #"\s·\s\d+(?:\.\d+)?\s(?:lb|kg|in|cm)$"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
    }

    static func nearest(to target: Double, in values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.min(by: { abs($0 - target) < abs($1 - target) })
    }

    private static func parseTrailingMeasure(in text: String, unitLabel: String) -> Double? {
        let pattern = #"(\d+(?:\.\d+)?)\s*"# + NSRegularExpression.escapedPattern(for: unitLabel) + #"(?!\w)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              let numRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return Double(text[numRange])
    }
}
