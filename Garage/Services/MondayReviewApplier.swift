import Foundation
import SwiftData

/// Applies an accepted Monday review adjustment to the generated week. Keep as-is writes nothing.
enum MondayReviewApplier {
    @discardableResult
    static func accept(_ review: MondayReview, context: ModelContext) throws -> String {
        switch review.adjustment.kind {
        case .dropDays(_, let to, _):
            let settings = try WorkoutPlanWriter.fetchSettings(context: context)
            settings.trainingDaysPerWeek = TrainingDaySchedule.clamp(to)
            settings.updatedAt = .now
            try context.save()
            _ = try WeekPlanGenerator.generateCurrentWeek(context: context)
            return "This week is set to \(to) training days."
        case .addLoad(let key, let name, let delta):
            try bumpLoad(movementKey: key, movementName: name, deltaPounds: delta, context: context)
            return "This week's \(name.lowercased()) top set is up 5 lb."
        case .holdLoad:
            return "This week's loads stay as prescribed."
        case .keepPlan:
            return "This week's plan is unchanged."
        }
    }

    private static func bumpLoad(
        movementKey: String,
        movementName: String,
        deltaPounds: Double,
        context: ModelContext
    ) throws {
        let workouts = try context.fetch(FetchDescriptor<Workout>())
        let calendar = Calendar.current
        let weekStart = ProgressCalendar.weekStart(.now, calendar: calendar)
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart
        var bumped = false
        var lastTop: Double = 0

        let results = try context.fetch(FetchDescriptor<SessionResult>())
        for result in results {
            for slot in result.orderedSlotResults where slot.movementKey == movementKey {
                if let top = ProgressService.heaviest(slot.setEntries)?.loadPounds {
                    lastTop = max(lastTop, top)
                }
            }
        }
        let target = (lastTop > 0 ? lastTop : 0) + deltaPounds

        for workout in workouts where !workout.isCompleted && workout.scheduledDate >= weekStart && workout.scheduledDate < weekEnd {
            for slot in workout.orderedSlots where slot.movementKey == movementKey {
                let next = MondayReviewService.bumpLoad(in: slot.prescription, targetPounds: target)
                slot.prescription = next
                if slot.basePrescription.isEmpty {
                    slot.basePrescription = next
                } else {
                    slot.basePrescription = MondayReviewService.bumpLoad(in: slot.basePrescription, targetPounds: target)
                }
                bumped = true
            }
        }

        if !bumped {
            for workout in workouts where workout.canEditScale && workout.scheduledDate >= weekStart && workout.scheduledDate < weekEnd {
                if workout.orderedSlots.contains(where: { $0.movementKey == movementKey }) {
                    workout.loadBias = LoadBias.heavier.rawValue
                    bumped = true
                }
            }
        }
        try context.save()
    }
}
