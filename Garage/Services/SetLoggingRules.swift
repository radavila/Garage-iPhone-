import Foundation

/// Prescription text → planned set rows for Log. Android mirrors these rules in `SetLogging.kt`.
enum PrescriptionParser {
    static let maxSets = 20

    static func plannedSets(from prescription: String, defaultUnit: WeightUnit = .lb) -> [SetEntry] {
        let text = prescription.trimmingCharacters(in: .whitespacesAndNewlines)

        if let match = SetRegex.first(#"^(\d+)\s*[x×]\s*(\d+(?:\.\d+)?)\s*(s|sec|secs|seconds|min|mins|minutes)\b"#, in: text),
           let count = setCount(match[1]),
           let seconds = SetRegex.seconds(value: match[2], unit: match[3]) {
            return (0..<count).map { _ in SetEntry(kind: .time, loadUnit: defaultUnit.rawValue, durationSeconds: seconds) }
        }

        if let match = SetRegex.first(#"^(\d+)\s*[x×]\s*(\d+(?:\.\d+)?)\s*(m|km|mi|mile|miles|meters|metres)\b"#, in: text),
           let count = setCount(match[1]),
           let meters = SetRegex.meters(value: match[2], unit: match[3]) {
            return (0..<count).map { _ in SetEntry(kind: .distance, loadUnit: defaultUnit.rawValue, distanceMeters: meters) }
        }

        if let match = SetRegex.first(#"^(\d+)\s*[x×]\s*(\d+)\b"#, in: text),
           let count = setCount(match[1]),
           let reps = Int(match[2]) {
            let load = SetRegex.load(in: text)
            let rpe = SetRegex.rpe(in: text)
            return (0..<count).map { _ in
                SetEntry(
                    kind: .reps,
                    reps: reps,
                    loadValue: load?.value,
                    loadUnit: (load?.unit ?? defaultUnit).rawValue,
                    rpe: rpe
                )
            }
        }

        if let match = SetRegex.first(#"^(\d+(?:\.\d+)?)\s*(m|km|mi|mile|miles|meters|metres)\b"#, in: text),
           let meters = SetRegex.meters(value: match[1], unit: match[2]) {
            return [SetEntry(kind: .distance, loadUnit: defaultUnit.rawValue, distanceMeters: meters)]
        }

        if let match = SetRegex.first(#"^(\d+(?:\.\d+)?)\s*(s|sec|secs|seconds|min|mins|minutes)\b"#, in: text),
           let seconds = SetRegex.seconds(value: match[1], unit: match[2]) {
            return [SetEntry(kind: .time, loadUnit: defaultUnit.rawValue, durationSeconds: seconds)]
        }

        if let match = SetRegex.first(#"^(\d+):(\d{2})$"#, in: text),
           let minutes = Int(match[1]), let seconds = Int(match[2]) {
            return [SetEntry(kind: .time, loadUnit: defaultUnit.rawValue, durationSeconds: minutes * 60 + seconds)]
        }

        // Unparseable (often coach-imported) text: one free entry row.
        return [SetEntry(kind: .reps, loadUnit: defaultUnit.rawValue)]
    }

    private static func setCount(_ raw: String) -> Int? {
        guard let count = Int(raw), (1...maxSets).contains(count) else { return nil }
        return count
    }
}

/// Completed sets → the `SlotResult.loadText` summary that older builds, Watch, and text parsers read.
enum SetSummaryFormatter {
    static func summary(_ sets: [SetEntry]) -> String {
        let done = sets.filter { $0.isCompleted && $0.hasValue }
        guard !done.isEmpty else { return "" }
        let parts = [
            repsSummary(done.filter { $0.kind == .reps }),
            timeSummary(done.filter { $0.kind == .time }),
            distanceSummary(done.filter { $0.kind == .distance }),
        ]
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private static func repsSummary(_ sets: [SetEntry]) -> String {
        guard !sets.isEmpty else { return "" }
        let count = sets.count
        let reps = sets.map(\.reps)
        let loads = sets.map(\.loadValue)
        let hasLoad = loads.contains { $0 != nil }
        let sameReps = Set(reps).count == 1
        let sameLoad = Set(loads).count == 1

        if !hasLoad {
            if sameReps, let first = reps[0] { return "\(count)×\(first)" }
            return reps.map { $0.map(String.init) ?? "–" }.joined(separator: "/")
        }

        let units = Set(sets.compactMap { $0.loadValue == nil ? nil : $0.weightUnit })
        guard units.count == 1, let unit = units.first, !loads.contains(where: { $0 == nil }) else {
            return sets.map(setText).joined(separator: ", ")
        }
        let loadValues = loads.compactMap { $0 }

        if sameLoad && sameReps {
            let load = "\(SetNumberFormat.number(loadValues[0])) \(unit.rawValue)"
            if let first = reps[0] { return "\(count)×\(first) @ \(load)" }
            return count == 1 ? load : "\(count) × \(load)"
        }
        if sameReps, let first = reps[0] {
            return "\(loadValues.map(SetNumberFormat.number).joined(separator: "/")) \(unit.rawValue) × \(first)"
        }
        if sameLoad {
            let repsText = reps.map { $0.map(String.init) ?? "–" }.joined(separator: "/")
            return "\(SetNumberFormat.number(loadValues[0])) \(unit.rawValue) × \(repsText)"
        }
        return sets.map(setText).joined(separator: ", ")
    }

    private static func setText(_ set: SetEntry) -> String {
        switch (set.loadValue, set.reps) {
        case let (load?, reps?): return "\(SetNumberFormat.number(load)) \(set.weightUnit.rawValue) × \(reps)"
        case let (load?, nil): return "\(SetNumberFormat.number(load)) \(set.weightUnit.rawValue)"
        case let (nil, reps?): return "\(reps)"
        case (nil, nil): return "–"
        }
    }

    private static func timeSummary(_ sets: [SetEntry]) -> String {
        let durations = sets.compactMap(\.durationSeconds)
        guard !durations.isEmpty else { return "" }
        if durations.count == 1 {
            return durations[0] < 60 ? "\(durations[0]) s" : SetNumberFormat.clock(durations[0])
        }
        if Set(durations).count == 1 {
            let each = durations[0]
            if each < 60 || each % 60 != 0 { return "\(durations.count)×\(each) s" }
            return "\(durations.count)×\(each / 60) min"
        }
        if durations.allSatisfy({ $0 < 60 }) {
            return durations.map(String.init).joined(separator: "/") + " s"
        }
        return durations.map(SetNumberFormat.clock).joined(separator: "/")
    }

    private static func distanceSummary(_ sets: [SetEntry]) -> String {
        guard !sets.isEmpty else { return "" }
        let distances = sets.map(\.distanceMeters)
        if sets.count > 1, Set(distances).count == 1, let meters = distances[0],
           sets.allSatisfy({ $0.durationSeconds == nil }) {
            return "\(sets.count)×\(SetNumberFormat.distance(meters))"
        }
        return sets.map { set in
            var text = set.distanceMeters.map(SetNumberFormat.distance) ?? ""
            if let seconds = set.durationSeconds {
                text = text.isEmpty ? SetNumberFormat.clock(seconds) : "\(text) in \(SetNumberFormat.clock(seconds))"
            }
            return text
        }
        .filter { !$0.isEmpty }
        .joined(separator: ", ")
    }
}

/// Read-time estimate of sets from old free-text `loadText`. Never written back to storage.
/// Results are shown as **from notes**; ambiguous text such as `225 lb` gets a load with no reps.
enum LegacyLoadInterpreter {
    static func interpret(_ text: String) -> [SetEntry] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        if let match = SetRegex.first(#"(\d+)\s*[x×]\s*(\d+(?:\.\d+)?)\s*(s|sec|secs|seconds|min|mins|minutes)\b"#, in: trimmed),
           let count = setCount(match[1]),
           let seconds = SetRegex.seconds(value: match[2], unit: match[3]) {
            return (0..<count).map { _ in done(SetEntry(kind: .time, durationSeconds: seconds)) }
        }

        if let match = SetRegex.first(#"(\d+)\s*[x×]\s*(\d+(?:\.\d+)?)\s*(m|km|mi|mile|miles|meters|metres)\b"#, in: trimmed),
           let count = setCount(match[1]),
           let meters = SetRegex.meters(value: match[2], unit: match[3]) {
            return (0..<count).map { _ in done(SetEntry(kind: .distance, distanceMeters: meters)) }
        }

        if let match = SetRegex.first(#"(?<![\d.])(\d+)\s*[x×]\s*(\d+)(?![\d.])"#, in: trimmed),
           let count = setCount(match[1]),
           let reps = Int(match[2]) {
            let load = SetRegex.load(in: trimmed)
            let rpe = SetRegex.rpe(in: trimmed)
            return (0..<count).map { _ in
                done(SetEntry(
                    kind: .reps,
                    reps: reps,
                    loadValue: load?.value,
                    loadUnit: (load?.unit ?? .lb).rawValue,
                    rpe: rpe
                ))
            }
        }

        if let match = SetRegex.first(#"((?:\d+(?:\.\d+)?/)*\d+(?:\.\d+)?)\s*(lb|lbs|kg|kgs|#)\s*[x×]\s*((?:\d+/)*\d+)"#, in: trimmed) {
            let loads = match[1].split(separator: "/").compactMap { Double($0) }
            let reps = match[3].split(separator: "/").compactMap { Int($0) }
            let unit = WeightUnit.from(match[2])
            let pairs: [(Double, Int)]
            if loads.count == reps.count {
                pairs = Array(zip(loads, reps))
            } else if loads.count == 1 {
                pairs = reps.map { (loads[0], $0) }
            } else if reps.count == 1 {
                pairs = loads.map { ($0, reps[0]) }
            } else {
                pairs = []
            }
            if !pairs.isEmpty, pairs.count <= PrescriptionParser.maxSets {
                return pairs.map { load, rep in
                    done(SetEntry(kind: .reps, reps: rep, loadValue: load, loadUnit: unit.rawValue))
                }
            }
        }

        if let load = SetRegex.load(in: trimmed) {
            return [done(SetEntry(kind: .reps, loadValue: load.value, loadUnit: load.unit.rawValue))]
        }

        if let match = SetRegex.first(#"\b(\d+(?:\.\d+)?)\s*(m|km|mi|mile|miles|meters|metres)\b"#, in: trimmed),
           let meters = SetRegex.meters(value: match[1], unit: match[2]) {
            let seconds = SlotValueParser.parseTime(trimmed)?.seconds
            return [done(SetEntry(kind: .distance, durationSeconds: seconds, distanceMeters: meters))]
        }

        if let time = SlotValueParser.parseTime(trimmed) {
            return [done(SetEntry(kind: .time, durationSeconds: time.seconds))]
        }

        if let match = SetRegex.first(#"^(\d+)$"#, in: trimmed), let reps = Int(match[1]) {
            return [done(SetEntry(kind: .reps, reps: reps))]
        }

        return []
    }

    private static func done(_ entry: SetEntry) -> SetEntry {
        var copy = entry
        copy.isCompleted = true
        return copy
    }

    private static func setCount(_ raw: String) -> Int? {
        guard let count = Int(raw), (1...PrescriptionParser.maxSets).contains(count) else { return nil }
        return count
    }
}

/// Sets a slot result counts for history, records, and last time: completed set rows, else the old text.
enum EffectiveSets {
    struct Result: Equatable {
        var sets: [SetEntry]
        /// True when the sets were estimated from free text (shown as **from notes**).
        var isEstimated: Bool
    }

    static func resolve(sets: [SetEntry], loadText: String) -> Result {
        let done = sets.filter { $0.isCompleted && $0.hasValue }
        if !done.isEmpty { return Result(sets: done, isEstimated: false) }
        return Result(sets: LegacyLoadInterpreter.interpret(loadText), isEstimated: true)
    }
}

enum SetRegex {
    static func first(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range) else { return nil }
        return (0..<match.numberOfRanges).map { index in
            let nsRange = match.range(at: index)
            guard nsRange.location != NSNotFound, let swiftRange = Range(nsRange, in: text) else { return "" }
            return String(text[swiftRange])
        }
    }

    static func load(in text: String) -> (value: Double, unit: WeightUnit)? {
        guard let match = first(#"(\d+(?:\.\d+)?)\s*(lb|lbs|kg|kgs|#)(?![a-z])"#, in: text),
              let value = Double(match[1]) else { return nil }
        return (value, WeightUnit.from(match[2]))
    }

    static func rpe(in text: String) -> Double? {
        guard let match = first(#"RPE\s*(\d+(?:\.\d+)?)"#, in: text) else { return nil }
        return Double(match[1])
    }

    static func seconds(value: String, unit: String) -> Int? {
        guard let number = Double(value), number > 0 else { return nil }
        return unit.lowercased().hasPrefix("m") ? Int((number * 60).rounded()) : Int(number.rounded())
    }

    static func meters(value: String, unit: String) -> Double? {
        guard let number = Double(value), number > 0 else { return nil }
        switch unit.lowercased() {
        case "km": return number * 1000
        case "mi", "mile", "miles": return number * SetNumberFormat.metersPerMile
        default: return number
        }
    }
}
