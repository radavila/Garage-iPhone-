import Foundation

/// One-tap Today scaling. Render-time only — never rewrites the stored week.
enum ScalingPreset: String, CaseIterable, Identifiable, Codable {
    case rx
    case scaled
    case dumbbellOnly = "dumbbell_only"
    case bodyweight

    var id: String { rawValue }

    var label: String {
        switch self {
        case .rx: return "Rx"
        case .scaled: return "Scaled"
        case .dumbbellOnly: return "DB-only"
        case .bodyweight: return "Bodyweight"
        }
    }

    /// Gear a dumbbell-only session may use. Floor space is the standing surface, not a load.
    static let dumbbellOnlyKeys: Set<String> = ["dumbbells", "floor_space"]
    /// Bodyweight keeps only the standing surface this gym already has.
    static let bodyweightKeys: Set<String> = ["floor_space"]

    /// Inventory the adaptation engine sees for this preset. Never adds gear the gym lacks.
    func constrained(_ profile: GymInventoryProfile) -> GymInventoryProfile {
        switch self {
        case .rx, .scaled:
            return profile
        case .dumbbellOnly:
            return profile.keeping(Self.dumbbellOnlyKeys)
        case .bodyweight:
            return profile.keeping(Self.bodyweightKeys)
        }
    }
}

/// Last-used preset per gym. Stored as `gymId=preset` pairs so CloudKit stays a single string.
enum ScalingPresetMemory {
    static func parse(_ stored: String) -> [String: ScalingPreset] {
        var result: [String: ScalingPreset] = [:]
        for pair in stored.split(separator: ",") {
            let parts = pair.split(separator: "=", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard parts.count == 2, !parts[0].isEmpty,
                  let preset = ScalingPreset(rawValue: parts[1]) else { continue }
            result[parts[0]] = preset
        }
        return result
    }

    static func store(_ map: [String: ScalingPreset]) -> String {
        map.keys.sorted().compactMap { key in
            guard let preset = map[key] else { return nil }
            return "\(key)=\(preset.rawValue)"
        }.joined(separator: ",")
    }

    static func preset(for gymId: String?, in stored: String) -> ScalingPreset {
        guard let gymId, !gymId.isEmpty else { return .rx }
        return parse(stored)[gymId] ?? .rx
    }

    static func remembering(_ preset: ScalingPreset, gymId: String, in stored: String) -> String {
        var map = parse(stored)
        if preset == .rx {
            map.removeValue(forKey: gymId)
        } else {
            map[gymId] = preset
        }
        return store(map)
    }
}
