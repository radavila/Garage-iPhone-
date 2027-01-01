import Foundation
import SwiftData

@Model
final class Workout {
    /// Stable id — app-level uniqueness; CloudKit sync forbids @Attribute(.unique).
    var id: String
    var title: String
    /// Calendar day this session belongs to (start-of-day).
    var scheduledDate: Date
    var estimatedMinutes: Int
    var methodologyKey: String
    /// `settings` or `override`. Existing rows read as settings.
    var methodologySource: String = MethodologySource.settings.rawValue
    /// `shorter` / `planned` / `longer`. Separate from logged time domain.
    var timeBias: String = TimeBias.planned.rawValue
    /// `lighter` / `prescribed` / `heavier`.
    var loadBias: String = LoadBias.prescribed.rawValue
    /// Minutes after methodology and fitness, before the time adjustment.
    var baseEstimatedMinutes: Int = 0
    /// Fitness level used when this session was generated.
    var fitnessLevelKey: String = FitnessLevel.default.rawValue
    var isCompleted: Bool
    var completedAt: Date?
    /// When the session began. Set by phone Complete or Watch Start. Not a time domain.
    var startedAt: Date? = nil
    /// Gym equipment taken for this session only (Equipment taken / Busy gym). Never written to the gym.
    var unavailableEquipmentKeys: [String] = []
    var createdAt: Date
    /// Autosaved Log draft (`LogDraft` JSON). Cleared on Save or Skip.
    var logDraftJSON: String? = nil
    /// Warm-up check-off (`WarmUpLog` JSON). Independent of workout completion.
    var warmUpJSON: String? = nil

    @Relationship(deleteRule: .cascade, inverse: \WorkoutSlot.workout)
    var slots: [WorkoutSlot]

    init(
        id: String = UUID().uuidString,
        title: String,
        scheduledDate: Date,
        estimatedMinutes: Int,
        methodologyKey: String,
        methodologySource: String = MethodologySource.settings.rawValue,
        timeBias: String = TimeBias.planned.rawValue,
        loadBias: String = LoadBias.prescribed.rawValue,
        baseEstimatedMinutes: Int = 0,
        fitnessLevelKey: String = FitnessLevel.default.rawValue,
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        startedAt: Date? = nil,
        createdAt: Date = .now,
        slots: [WorkoutSlot] = []
    ) {
        self.id = id
        self.title = title
        self.scheduledDate = Calendar.current.startOfDay(for: scheduledDate)
        self.estimatedMinutes = estimatedMinutes
        self.methodologyKey = methodologyKey
        self.methodologySource = methodologySource
        self.timeBias = timeBias
        self.loadBias = loadBias
        self.baseEstimatedMinutes = baseEstimatedMinutes == 0 ? estimatedMinutes : baseEstimatedMinutes
        self.fitnessLevelKey = fitnessLevelKey
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.startedAt = startedAt
        self.createdAt = createdAt
        self.slots = slots
    }

    var orderedSlots: [WorkoutSlot] {
        slots.sorted { $0.position < $1.position }
    }

    var summaryLine: String {
        "\(orderedSlots.count) slots · ~\(estimatedMinutes) min"
    }

    /// Unique patterns in slot order — used by the Week list (`squat hinge`).
    var patternSummary: String {
        var seen = Set<String>()
        var ordered: [String] = []
        for slot in orderedSlots {
            if seen.insert(slot.pattern).inserted {
                ordered.append(slot.pattern)
            }
        }
        return ordered.joined(separator: " ")
    }

    var isRestDay: Bool {
        title.localizedCaseInsensitiveCompare("Rest") == .orderedSame
    }

    var methodology: TrainingMethodology {
        TrainingMethodology(rawValue: methodologyKey) ?? .default
    }

    var methodologySourceValue: MethodologySource {
        MethodologySource(rawValue: methodologySource) ?? .settings
    }

    var timeBiasValue: TimeBias {
        TimeBias(rawValue: timeBias) ?? .planned
    }

    var loadBiasValue: LoadBias {
        LoadBias(rawValue: loadBias) ?? .prescribed
    }

    var fitnessLevel: FitnessLevel {
        FitnessLevel(rawValue: fitnessLevelKey) ?? .default
    }

    var canEditScale: Bool {
        !isCompleted && !isRestDay && startedAt == nil
    }
}
