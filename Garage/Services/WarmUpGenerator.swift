import Foundation

/// One checked-off row in today's warm-up.
struct WarmUpItem: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var key: String
    var name: String
    var prescription: String
    var durationSeconds: Int
    var done: Bool
}

enum WarmUpStatus: String, Codable, Sendable {
    /// Generated, not started.
    case none
    /// Some items checked, warm-up still open.
    case partial
    /// Every item checked.
    case completed
    /// User tapped Skip. Never a missed workout.
    case skipped

    var historyLine: String {
        switch self {
        case .none: return "Warm-up not started"
        case .partial: return "Warm-up partly done"
        case .completed: return "Warm-up completed"
        case .skipped: return "Warm-up skipped"
        }
    }
}

/// Saved on the workout while the day is open, then copied onto the session result.
struct WarmUpLog: Codable, Equatable, Sendable {
    var version: Int = 1
    var status: WarmUpStatus
    var items: [WarmUpItem]
    var estimatedSeconds: Int
    var fingerprint: String

    var estimatedMinutes: Int {
        max(5, min(8, Int((Double(estimatedSeconds) / 60.0).rounded())))
    }

    var doneCount: Int { items.filter(\.done).count }

    var isOpen: Bool { status == .none || status == .partial }

    static func decode(_ json: String?) -> WarmUpLog? {
        guard let json, let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(WarmUpLog.self, from: data)
    }

    func encoded() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

/// Pattern-based 5–8 minute warm-up. Rules, not a fixed list.
enum WarmUpGenerator {
    static let minSeconds = 300
    static let maxSeconds = 480

    struct Input: Equatable {
        var patterns: [String]
        var equipment: Set<String>
        /// Applied limitation flags. Empty when the user is free or has set none.
        var limitations: Set<LimitationFlag>
    }

    static func fingerprint(_ input: Input) -> String {
        let patterns = uniquePatterns(input.patterns).joined(separator: ",")
        let gear = input.equipment.sorted().joined(separator: ",")
        let flags = LimitationFlag.bodyAreas.filter { input.limitations.contains($0) }.map(\.rawValue).joined(separator: ",")
        return "\(patterns)|\(gear)|\(flags)"
    }

    static func generate(_ input: Input) -> WarmUpLog {
        var items: [WarmUpItem] = [item(raise(input))]
        let patterns = uniquePatterns(input.patterns)
        for pattern in patterns.prefix(4) {
            items.append(contentsOf: block(for: pattern, input: input).map(item))
        }
        items = dedupe(items)
        items = fitDuration(items, input: input)
        let seconds = items.reduce(0) { $0 + $1.durationSeconds }
        return WarmUpLog(
            status: .none,
            items: items,
            estimatedSeconds: seconds,
            fingerprint: fingerprint(input)
        )
    }

    /// Rebuilds the plan when the day's patterns, gym, or flags change, and keeps checks for matching keys.
    static func reconcile(saved: WarmUpLog?, input: Input) -> WarmUpLog {
        let fresh = generate(input)
        guard let saved, saved.fingerprint == fresh.fingerprint else { return fresh }
        if saved.status == .skipped { return saved }
        var next = fresh
        let doneKeys = Set(saved.items.filter(\.done).map(\.key))
        next.items = fresh.items.map { row in
            var copy = row
            copy.done = doneKeys.contains(row.key)
            return copy
        }
        next.status = derivedStatus(next)
        return next
    }

    static func toggling(_ log: WarmUpLog, itemId: String) -> WarmUpLog {
        guard log.status != .skipped else { return log }
        var next = log
        next.items = log.items.map { row in
            var copy = row
            if copy.id == itemId { copy.done.toggle() }
            return copy
        }
        next.status = derivedStatus(next)
        return next
    }

    static func skipping(_ log: WarmUpLog) -> WarmUpLog {
        var next = log
        next.status = .skipped
        return next
    }

    static func derivedStatus(_ log: WarmUpLog) -> WarmUpStatus {
        if log.status == .skipped { return .skipped }
        if log.items.isEmpty { return .none }
        if log.items.allSatisfy(\.done) { return .completed }
        if log.items.contains(where: \.done) { return .partial }
        return .none
    }

    /// Skip, miss, or partial warm-up never marks the workout missed.
    static func countsAsMissedWorkout(_ status: WarmUpStatus) -> Bool { false }

    // MARK: - Catalog

    private struct Spec {
        var key: String
        var name: String
        var prescription: String
        var seconds: Int
        var equipment: [String]
        var blockedBy: Set<LimitationFlag>
    }

    private static func raise(_ input: Input) -> Spec {
        if input.limitations.contains(.ankles) || input.limitations.contains(.knees) {
            return Spec(key: "easy_march", name: "Easy march in place", prescription: "60 s", seconds: 60, equipment: [], blockedBy: [])
        }
        return Spec(key: "easy_march", name: "Easy march in place", prescription: "60 s", seconds: 60, equipment: [], blockedBy: [])
    }

    private static func block(for pattern: String, input: Input) -> [Spec] {
        switch pattern {
        case "squat": return squatBlock(input)
        case "hinge": return hingeBlock(input)
        case "press": return pressBlock(input)
        case "pull": return pullBlock(input)
        case "monostructural": return cardioBlock(input)
        case "core": return coreBlock(input)
        default: return []
        }
    }

    private static func squatBlock(_ input: Input) -> [Spec] {
        [
            Spec(key: "hip_openers", name: "Hip openers", prescription: "60 s", seconds: 75, equipment: [], blockedBy: []),
            squatToTarget(input),
            Spec(key: "glute_bridge", name: "Glute bridge", prescription: "10 reps", seconds: 50, equipment: [], blockedBy: []),
        ]
    }

    private static func squatToTarget(_ input: Input) -> Spec {
        let trainAround = input.limitations.contains(.knees)
            || input.limitations.contains(.hips)
            || input.limitations.contains(.ankles)
        if trainAround {
            if input.equipment.contains("box") {
                return Spec(key: "box_squat_target", name: "Box squat", prescription: "8 reps · to a box", seconds: 50, equipment: ["box"], blockedBy: [])
            }
            if input.equipment.contains("bench") {
                return Spec(key: "sit_to_stand", name: "Sit-to-stand", prescription: "8 reps · to a bench", seconds: 50, equipment: ["bench"], blockedBy: [])
            }
            return Spec(key: "glute_bridge_hold", name: "Glute bridge hold", prescription: "20 s", seconds: 40, equipment: [], blockedBy: [])
        }
        if input.equipment.contains("box") {
            return Spec(key: "air_squat", name: "Bodyweight squat", prescription: "8 reps · to a box", seconds: 50, equipment: [], blockedBy: [])
        }
        return Spec(key: "air_squat", name: "Bodyweight squat", prescription: "8 reps · to a target", seconds: 50, equipment: [], blockedBy: [.knees, .hips, .ankles])
    }

    private static func hingeBlock(_ input: Input) -> [Spec] {
        [
            Spec(key: "hip_hinge", name: "Bodyweight hip hinge", prescription: "10 reps", seconds: 50, equipment: [], blockedBy: []),
            Spec(key: "hamstring_sweep", name: "Hamstring sweep", prescription: "8 each side", seconds: 45, equipment: [], blockedBy: [.lowerBack]),
            Spec(key: "glute_bridge", name: "Glute bridge", prescription: "10 reps", seconds: 50, equipment: [], blockedBy: []),
        ].map { spec in
            if spec.key == "hamstring_sweep", input.limitations.contains(.lowerBack) {
                return Spec(key: "hip_hinge_slow", name: "Slow hip hinge", prescription: "8 reps", seconds: 45, equipment: [], blockedBy: [])
            }
            return spec
        }
    }

    private static func pressBlock(_ input: Input) -> [Spec] {
        let pullApart: Spec
        if input.equipment.contains("bands"), !input.limitations.contains(.wristsElbows) {
            pullApart = Spec(key: "band_pull_apart", name: "Band pull-apart", prescription: "12 reps", seconds: 45, equipment: ["bands"], blockedBy: [.wristsElbows])
        } else {
            pullApart = Spec(key: "arm_circles", name: "Arm circles", prescription: "10 each way", seconds: 45, equipment: [], blockedBy: [])
        }
        let scap: Spec
        if input.limitations.contains(.wristsElbows) || input.limitations.contains(.shoulders) {
            scap = Spec(key: "shoulder_blade_squeeze", name: "Shoulder blade squeeze", prescription: "8 reps", seconds: 40, equipment: [], blockedBy: [])
        } else {
            scap = Spec(key: "scap_push_up", name: "Scapular push-up", prescription: "8 reps", seconds: 45, equipment: [], blockedBy: [.wristsElbows, .shoulders])
        }
        return [pullApart, scap]
    }

    private static func pullBlock(_ input: Input) -> [Spec] {
        var rows: [Spec] = []
        if input.equipment.contains("bands"), !input.limitations.contains(.wristsElbows) {
            rows.append(Spec(key: "band_pull_apart", name: "Band pull-apart", prescription: "12 reps", seconds: 45, equipment: ["bands"], blockedBy: [.wristsElbows]))
            rows.append(Spec(key: "band_row", name: "Band row", prescription: "10 reps", seconds: 45, equipment: ["bands"], blockedBy: []))
        } else {
            rows.append(Spec(key: "arm_circles", name: "Arm circles", prescription: "10 each way", seconds: 45, equipment: [], blockedBy: []))
            rows.append(Spec(key: "shoulder_blade_squeeze", name: "Shoulder blade squeeze", prescription: "8 reps", seconds: 40, equipment: [], blockedBy: []))
        }
        if input.equipment.contains("pull_up_bar"),
           !input.limitations.contains(.shoulders),
           !input.limitations.contains(.wristsElbows),
           !input.limitations.contains(.neck) {
            rows.append(Spec(key: "scap_hang", name: "Scapular hang", prescription: "20 s", seconds: 40, equipment: ["pull_up_bar"], blockedBy: [.shoulders, .wristsElbows, .neck]))
        }
        return rows
    }

    private static func cardioBlock(_ input: Input) -> [Spec] {
        let easy: Spec
        if input.equipment.contains("bike") {
            easy = Spec(key: "easy_bike", name: "Easy bike", prescription: "60 s", seconds: 60, equipment: ["bike"], blockedBy: [])
        } else if input.equipment.contains("rower") {
            easy = Spec(key: "easy_row", name: "Easy row", prescription: "60 s", seconds: 60, equipment: ["rower"], blockedBy: [])
        } else if !input.limitations.contains(.ankles) {
            easy = Spec(key: "easy_jog", name: "Easy jog in place", prescription: "45 s", seconds: 45, equipment: [], blockedBy: [.ankles])
        } else {
            easy = Spec(key: "easy_march", name: "Easy march in place", prescription: "45 s", seconds: 45, equipment: [], blockedBy: [])
        }
        let ankles: Spec
        if input.limitations.contains(.ankles) {
            ankles = Spec(key: "hip_circles", name: "Hip circles", prescription: "8 each way", seconds: 45, equipment: [], blockedBy: [])
        } else {
            ankles = Spec(key: "ankle_circles", name: "Ankle circles", prescription: "8 each way", seconds: 45, equipment: [], blockedBy: [.ankles])
        }
        return [easy, ankles]
    }

    private static func coreBlock(_ input: Input) -> [Spec] {
        [
            Spec(key: "dead_bug", name: "Dead bug", prescription: "6 each side", seconds: 50, equipment: [], blockedBy: []),
            input.limitations.contains(.wristsElbows)
                ? Spec(key: "glute_bridge", name: "Glute bridge", prescription: "10 reps", seconds: 50, equipment: [], blockedBy: [])
                : Spec(key: "hollow_hold", name: "Hollow hold", prescription: "20 s", seconds: 40, equipment: [], blockedBy: [.wristsElbows, .lowerBack]),
        ]
    }

    private static func filler(_ input: Input) -> [Spec] {
        [
            Spec(key: "joint_circles", name: "Joint circles", prescription: "60 s", seconds: 60, equipment: [], blockedBy: []),
            Spec(key: "easy_breathing", name: "Easy breathing", prescription: "45 s", seconds: 45, equipment: [], blockedBy: []),
            Spec(key: "cat_cow", name: "Cat-cow", prescription: "8 reps", seconds: 45, equipment: [], blockedBy: [.neck]),
        ]
    }

    // MARK: - Assembly

    private static func uniquePatterns(_ patterns: [String]) -> [String] {
        var seen = Set<String>()
        var ordered: [String] = []
        for pattern in patterns where seen.insert(pattern).inserted {
            ordered.append(pattern)
        }
        return ordered
    }

    private static func item(_ spec: Spec) -> WarmUpItem {
        WarmUpItem(
            id: spec.key,
            key: spec.key,
            name: spec.name,
            prescription: spec.prescription,
            durationSeconds: spec.seconds,
            done: false
        )
    }

    private static func dedupe(_ items: [WarmUpItem]) -> [WarmUpItem] {
        var seen = Set<String>()
        return items.filter { seen.insert($0.key).inserted }
    }

    private static func seconds(_ items: [WarmUpItem]) -> Int {
        items.reduce(0) { $0 + $1.durationSeconds }
    }

    private static func fitDuration(_ items: [WarmUpItem], input: Input) -> [WarmUpItem] {
        var next = items
        for spec in filler(input) where seconds(next) < minSeconds {
            if next.contains(where: { $0.key == spec.key }) { continue }
            if spec.blockedBy.contains(where: { input.limitations.contains($0) }) { continue }
            next.append(item(spec))
        }
        while seconds(next) > maxSeconds, next.count > 4 {
            next.removeLast()
        }
        if seconds(next) < minSeconds, var last = next.last {
            last.durationSeconds += minSeconds - seconds(next)
            next[next.count - 1] = last
        }
        if seconds(next) > maxSeconds, var last = next.last {
            last.durationSeconds = max(20, last.durationSeconds - (seconds(next) - maxSeconds))
            next[next.count - 1] = last
        }
        return next
    }
}
