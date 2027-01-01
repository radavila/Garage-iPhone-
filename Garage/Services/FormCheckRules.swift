import Foundation

/// Cue cycling for Form Check. Android mirrors this in `FormCheck.kt`.
enum FormCheckRules {
    /// Next cue index, wrapping after the last cue. Empty guides stay at 0.
    static func nextCueIndex(_ index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let wrapped = ((index % count) + count) % count
        return (wrapped + 1) % count
    }

    /// The cue at `index`, wrapping, or nil when there are no cues.
    static func cue(at index: Int, cues: [String]) -> String? {
        guard !cues.isEmpty else { return nil }
        let wrapped = ((index % cues.count) + cues.count) % cues.count
        return cues[wrapped]
    }

    /// 1-based label such as `1 of 3`.
    static func cueLabel(index: Int, count: Int) -> String {
        guard count > 0 else { return "No cue" }
        let wrapped = ((index % count) + count) % count
        return "\(wrapped + 1) of \(count)"
    }

    /// Prefer the requested movement, then the first of today's session keys that has a guide, then the first catalog key.
    static func initialMovementKey(
        preferred: String?,
        sessionKeys: [String],
        catalogKeys: [String]
    ) -> String? {
        if let preferred, catalogKeys.contains(preferred) { return preferred }
        if let session = sessionKeys.first(where: { catalogKeys.contains($0) }) { return session }
        return catalogKeys.first
    }
}
