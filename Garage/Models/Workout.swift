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
    var isCompleted: Bool
    var completedAt: Date?
    /// When the session began. Set by phone Complete or Watch Start. Not a time domain.
    var startedAt: Date? = nil
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \WorkoutSlot.workout)
    var slots: [WorkoutSlot]

    init(
        id: String = UUID().uuidString,
        title: String,
        scheduledDate: Date,
        estimatedMinutes: Int,
        methodologyKey: String,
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
}
