import Foundation

/// Reads comparable numbers from `SlotResult.loadText` without inventing a new metric.
enum SlotValueParser {
    struct ParsedLoad: Equatable {
        /// Canonical pounds so `30 kg` and `66 lb` can be compared.
        var pounds: Double
        var display: String
    }

    struct ParsedTime: Equatable {
        var seconds: Int
        var display: String
    }

    struct ParsedReps: Equatable {
        var count: Int
        var display: String
    }

    static func parseLoad(_ text: String) -> ParsedLoad? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let pattern = #"(\d+(?:\.\d+)?)\s*(lb|lbs|kg|kgs|#)\b"#
        guard let match = firstMatch(pattern, in: trimmed) else { return nil }
        guard let value = Double(match[1]) else { return nil }
        let unit = match[2].lowercased()
        let pounds: Double
        switch unit {
        case "kg", "kgs":
            pounds = value * 2.2046226218
        default:
            pounds = value
        }
        return ParsedLoad(pounds: pounds, display: match[0].trimmingCharacters(in: .whitespaces))
    }

    static func parseTime(_ text: String) -> ParsedTime? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let match = firstMatch(#"\b(\d+):(\d{2})(?::(\d{2}))?\b"#, in: trimmed) {
            let first = Int(match[1]) ?? 0
            let second = Int(match[2]) ?? 0
            let third = match[3].isEmpty ? nil : Int(match[3])
            let seconds: Int
            if let third {
                seconds = first * 3600 + second * 60 + third
            } else {
                seconds = first * 60 + second
            }
            return ParsedTime(seconds: seconds, display: match[0])
        }

        if let match = firstMatch(#"\b(\d+(?:\.\d+)?)\s*(s|sec|secs|seconds)\b"#, in: trimmed) {
            guard let value = Double(match[1]) else { return nil }
            let seconds = Int(value.rounded())
            return ParsedTime(seconds: seconds, display: match[0].trimmingCharacters(in: .whitespaces))
        }

        if let match = firstMatch(#"\b(\d+(?:\.\d+)?)\s*(min|mins|minutes)\b"#, in: trimmed) {
            guard let value = Double(match[1]) else { return nil }
            let seconds = Int((value * 60).rounded())
            return ParsedTime(seconds: seconds, display: match[0].trimmingCharacters(in: .whitespaces))
        }

        return nil
    }

    /// Reps from `3×12`, `3x12`, or a bare integer with no weight, clock, or distance unit.
    static func parseReps(_ text: String) -> ParsedReps? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if parseLoad(trimmed) != nil { return nil }
        if parseTime(trimmed) != nil { return nil }
        if parseDistance(trimmed) != nil { return nil }

        if let match = firstMatch(#"(\d+)\s*[x×]\s*(\d+)"#, in: trimmed) {
            guard let reps = Int(match[2]) else { return nil }
            return ParsedReps(count: reps, display: "\(reps)")
        }

        if let match = firstMatch(#"^(\d+)$"#, in: trimmed) {
            guard let reps = Int(match[1]) else { return nil }
            return ParsedReps(count: reps, display: "\(reps)")
        }

        return nil
    }

    /// Distance is parsed only so it is not mistaken for reps. Records skip distance this cut.
    static func parseDistance(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return firstMatch(#"\b\d+(?:\.\d+)?\s*(m|km|mi|meters|metres)\b"#, in: trimmed) != nil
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

enum SessionTimeDomain {
    /// `short` under 10 minutes, `medium` 10 to 20 inclusive, `long` over 20.
    static func label(forDurationSeconds seconds: Int) -> String {
        if seconds < 10 * 60 { return "short" }
        if seconds <= 20 * 60 { return "medium" }
        return "long"
    }
}
