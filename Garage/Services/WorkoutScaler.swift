import Foundation

/// Bounded fitness, time, and load scaling. Gym inventory remains a hard constraint.
enum WorkoutScaler {
    static func scaleMinutes(_ minutes: Int, fitness: FitnessLevel) -> Int {
        guard minutes > 0 else { return 0 }
        switch fitness {
        case .starting:
            return max(15, Int((Double(minutes) * 0.8).rounded()))
        case .building:
            return max(20, Int((Double(minutes) * 0.9).rounded()))
        case .training:
            return minutes
        case .advanced:
            return Int((Double(minutes) * 1.1).rounded())
        }
    }

    static func applyTimeBias(minutes: Int, bias: TimeBias) -> Int {
        guard minutes > 0 else { return 0 }
        switch bias {
        case .shorter:
            return max(12, Int((Double(minutes) * 0.8).rounded()))
        case .planned:
            return minutes
        case .longer:
            return Int((Double(minutes) * 1.2).rounded())
        }
    }

    /// Scale blueprint prescription for fitness. Does not stamp gym loads.
    static func applyFitness(_ prescription: String, fitness: FitnessLevel) -> String {
        var text = prescription
        text = scaleSets(in: text, fitness: fitness)
        text = scaleRPE(in: text, delta: fitnessRPEDelta(fitness))
        text = scaleTimedWork(in: text, factor: fitnessTimeFactor(fitness))
        return text
    }

    /// One bounded time step on timed and interval prescriptions.
    static func applyTimeBias(_ prescription: String, bias: TimeBias) -> String {
        switch bias {
        case .planned:
            return prescription
        case .shorter:
            return scaleTimedWork(in: prescription, factor: 0.8)
        case .longer:
            return scaleTimedWork(in: prescription, factor: 1.2)
        }
    }

    /// Apply load bias after gym retune. Steps inventory values; never invents a missing weight.
    static func applyLoadBias(
        _ prescription: String,
        bias: LoadBias,
        profile: GymInventoryProfile,
        requiredEquipmentKeys: [String]
    ) -> String {
        guard bias != .prescribed else { return prescription }
        let delta = bias == .lighter ? -1 : 1
        var text = scaleRPE(in: prescription, delta: delta)
        text = stepInventoryLoad(
            in: text,
            direction: delta,
            profile: profile,
            requiredEquipmentKeys: requiredEquipmentKeys
        )
        return text
    }

    static func applyRenderScale(
        slots: [AdaptedSlot],
        workout: Workout,
        profile: GymInventoryProfile,
        movements: [Movement]
    ) -> [AdaptedSlot] {
        let bias = workout.loadBiasValue
        guard bias != .prescribed else { return slots }
        let byKey = Dictionary(uniqueKeysWithValues: movements.map { ($0.key, $0) })
        return slots.map { slot in
            let keys = byKey[slot.renderedMovementKey]?.requiredEquipmentKeys ?? []
            return AdaptedSlot(
                position: slot.position,
                prescription: applyLoadBias(
                    slot.prescription,
                    bias: bias,
                    profile: profile,
                    requiredEquipmentKeys: keys
                ),
                originalMovementKey: slot.originalMovementKey,
                originalMovementName: slot.originalMovementName,
                renderedMovementKey: slot.renderedMovementKey,
                renderedMovementName: slot.renderedMovementName,
                pattern: slot.pattern
            )
        }
    }

    // MARK: - Private helpers

    private static func fitnessRPEDelta(_ fitness: FitnessLevel) -> Int {
        switch fitness {
        case .starting: return -1
        case .building, .training: return 0
        case .advanced: return 1
        }
    }

    private static func fitnessTimeFactor(_ fitness: FitnessLevel) -> Double {
        switch fitness {
        case .starting: return 0.8
        case .building: return 0.9
        case .training: return 1.0
        case .advanced: return 1.1
        }
    }

    private static func scaleSets(in text: String, fitness: FitnessLevel) -> String {
        guard let match = firstMatch(#"^(\d+)\s*[x×]\s*(\d+)"#, in: text) else { return text }
        guard var sets = Int(match[1]), let reps = Int(match[2]) else { return text }
        switch fitness {
        case .starting:
            if sets >= 3 { sets -= 1 }
        case .building:
            if sets >= 5 { sets -= 1 }
        case .training:
            break
        case .advanced:
            sets = min(sets + 1, 10)
        }
        let remainder = String(text[text.index(text.startIndex, offsetBy: match[0].count)...])
        return "\(sets)×\(reps)\(remainder)"
    }

    private static func scaleRPE(in text: String, delta: Int) -> String {
        guard delta != 0 else { return text }
        guard let regex = try? NSRegularExpression(pattern: #"RPE\s*(\d+)"#, options: [.caseInsensitive]) else {
            return text
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              let valueRange = Range(match.range(at: 1), in: text),
              let fullRange = Range(match.range, in: text),
              let value = Int(text[valueRange]) else {
            return text
        }
        let next = min(9, max(5, value + delta))
        return text.replacingCharacters(in: fullRange, with: "RPE \(next)")
    }

    /// Scale `N min` clocks and interval `N s` work. Distance stays unchanged.
    private static func scaleTimedWork(in text: String, factor: Double) -> String {
        guard abs(factor - 1) > 0.001 else { return text }
        var result = replaceMatches(
            in: text,
            pattern: #"(\d+(?:\.\d+)?)\s*min\b"#,
            transform: { value in
                let scaled = max(1, Int((value * factor).rounded()))
                return "\(scaled) min"
            }
        )
        result = replaceMatches(
            in: result,
            pattern: #"(\d+(?:\.\d+)?)\s*s\b"#,
            transform: { value in
                let scaled = max(5, Int((value * factor).rounded()))
                return "\(scaled) s"
            }
        )
        return result
    }

    private static func stepInventoryLoad(
        in text: String,
        direction: Int,
        profile: GymInventoryProfile,
        requiredEquipmentKeys: [String]
    ) -> String {
        let preference = ["dumbbells", "kettlebells", "medicine_ball", "wall_ball", "box", "plates", "bumper_plates"]
        guard let key = preference.first(where: {
            requiredEquipmentKeys.contains($0) && profile.hasDetailedAttributes(for: $0)
        }) else {
            return text
        }
        let available = profile.values(for: key)
        let unit = profile.unit(for: key)
        guard let parsed = parseMeasure(in: text, unitLabel: unit.shortLabel),
              let current = PrescriptionTuning.nearest(to: parsed, in: available),
              let index = available.firstIndex(of: current) else {
            return text
        }
        let nextIndex = min(available.count - 1, max(0, index + direction))
        let next = available[nextIndex]
        if abs(next - current) < 0.01 { return text }
        let stamp = "\(EquipmentAttributeDefaults.formatValue(next)) \(unit.shortLabel)"
        let unitNeedle = " \(unit.shortLabel)"
        if let range = text.range(of: "\(EquipmentAttributeDefaults.formatValue(parsed))\(unitNeedle)", options: .caseInsensitive)
            ?? text.range(of: "\(Int(parsed))\(unitNeedle)", options: .caseInsensitive) {
            return text.replacingCharacters(in: range, with: stamp)
        }
        return text
    }

    private static func parseMeasure(in text: String, unitLabel: String) -> Double? {
        let pattern = #"(\d+(?:\.\d+)?)\s*"# + NSRegularExpression.escapedPattern(for: unitLabel) + #"(?!\w)"#
        guard let match = firstMatch(pattern, in: text) else { return nil }
        return Double(match[1])
    }

    private static func replaceMatches(
        in text: String,
        pattern: String,
        transform: (Double) -> String
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return text
        }
        var result = text
        let ns = result as NSString
        let matches = regex.matches(in: result, options: [], range: NSRange(location: 0, length: ns.length))
        for match in matches.reversed() {
            guard match.numberOfRanges > 1,
                  let valueRange = Range(match.range(at: 1), in: result),
                  let fullRange = Range(match.range, in: result),
                  let value = Double(result[valueRange]) else { continue }
            result.replaceSubrange(fullRange, with: transform(value))
        }
        return result
    }

    private static func firstMatch(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range) else { return nil }
        return (0..<match.numberOfRanges).map { index in
            let nsRange = match.range(at: index)
            guard nsRange.location != NSNotFound, let swiftRange = Range(nsRange, in: text) else {
                return ""
            }
            return String(text[swiftRange])
        }
    }
}
