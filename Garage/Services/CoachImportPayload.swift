import Foundation

/// Portable coach import document (`format: garage.coach.import`, version 1).
/// Planned workouts/sessions + optional gym profiles. Never includes HealthKit data.
struct CoachImportDocument: Codable, Equatable {
    static let expectedFormat = "garage.coach.import"
    static let supportedVersion = 1

    var format: String
    var version: Int
    var exportedAt: Date?
    var sourceLabel: String?
    var workouts: [CoachImportWorkout]
    var gyms: [CoachImportGym]

    enum CodingKeys: String, CodingKey {
        case format, version, exportedAt, sourceLabel, workouts, gyms
    }

    init(
        format: String = expectedFormat,
        version: Int = supportedVersion,
        exportedAt: Date? = nil,
        sourceLabel: String? = nil,
        workouts: [CoachImportWorkout] = [],
        gyms: [CoachImportGym] = []
    ) {
        self.format = format
        self.version = version
        self.exportedAt = exportedAt
        self.sourceLabel = sourceLabel
        self.workouts = workouts
        self.gyms = gyms
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        format = try container.decode(String.self, forKey: .format)
        version = try container.decode(Int.self, forKey: .version)
        exportedAt = try container.decodeIfPresent(Date.self, forKey: .exportedAt)
        sourceLabel = try container.decodeIfPresent(String.self, forKey: .sourceLabel)
        workouts = try container.decodeIfPresent([CoachImportWorkout].self, forKey: .workouts) ?? []
        gyms = try container.decodeIfPresent([CoachImportGym].self, forKey: .gyms) ?? []
    }
}

struct CoachImportWorkout: Codable, Equatable, Identifiable {
    var id: String?
    var title: String
    /// Calendar day — prefer `yyyy-MM-dd`; full ISO-8601 also accepted.
    var scheduledDate: String
    var estimatedMinutes: Int
    var methodologyKey: String?
    var slots: [CoachImportSlot]

    var stableId: String { id ?? "\(scheduledDate)|\(title)" }
}

struct CoachImportSlot: Codable, Equatable {
    var id: String?
    var position: Int?
    var movementKey: String
    var movementName: String?
    var pattern: String?
    var prescription: String
    var notes: String?
}

struct CoachImportGym: Codable, Equatable, Identifiable {
    var id: String?
    var name: String
    var templateKey: String?
    var isDefault: Bool?
    var equipment: [CoachImportEquipment]?

    var stableId: String { id ?? name.lowercased() }
}

struct CoachImportEquipment: Codable, Equatable {
    var equipmentKey: String
    var quantity: Int?
    var enabled: Bool?
    /// `lb` | `kg` | `inch` | `cm` — optional attribute unit for weight/height sets.
    var attributeUnit: String?
    /// Discrete available weights or heights for this piece (e.g. `[10,15,20]`).
    var attributeValues: [Double]?
}
