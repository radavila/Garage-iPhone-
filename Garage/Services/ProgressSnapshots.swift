import Foundation

/// Copies SwiftData rows into the value snapshots `ProgressService` reads.
enum ProgressSnapshots {
    static func sessions(
        results: [SessionResult],
        workouts: [Workout],
        movements: [Movement]
    ) -> [ProgressSession] {
        let titles = Dictionary(workouts.map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
        let names = movementNames(movements)
        return results.map { result in
            ProgressSession(
                id: result.id,
                workoutId: result.workoutId,
                title: titles[result.workoutId] ?? "Session",
                loggedAt: result.loggedAt,
                gymId: result.gymId.flatMap { $0.isEmpty ? nil : $0 },
                durationSeconds: result.durationSeconds,
                score: result.score,
                notes: result.notes,
                scalingLine: (result.timeFit != nil || result.loadFit != nil) ? result.scalingLine : nil,
                slots: result.orderedSlotResults.map { slot in
                    ProgressSlot(
                        id: slot.id,
                        position: slot.position,
                        movementKey: slot.movementKey,
                        movementName: slot.movementName,
                        pattern: slot.pattern,
                        plannedMovementKey: slot.plannedMovementKey,
                        plannedMovementName: slot.plannedMovementKey.flatMap { names[$0] },
                        loadText: slot.loadText,
                        notes: slot.notes,
                        sets: slot.setEntries
                    )
                },
                warmUpStatus: result.warmUpStatus,
                warmUpJSON: result.warmUpJSON,
                conditioningMode: result.conditioningMode,
                conditioningScore: result.conditioningScore
            )
        }
    }

    static func planned(_ workouts: [Workout]) -> [ProgressPlannedDay] {
        workouts.map {
            ProgressPlannedDay(scheduledDate: $0.scheduledDate, isRestDay: $0.isRestDay, isCompleted: $0.isCompleted)
        }
    }

    /// Movements whose catalog equipment includes a barbell; only these get an estimated 1RM.
    static func barbellKeys(_ movements: [Movement]) -> Set<String> {
        Set(movements.filter { $0.requiredEquipmentKeys.contains("barbell") }.map(\.key))
    }

    static func movementNames(_ movements: [Movement]) -> [String: String] {
        Dictionary(movements.map { ($0.key, $0.name) }, uniquingKeysWith: { first, _ in first })
    }

    static func gymNames(_ gyms: [Gym]) -> [String: String] {
        Dictionary(gyms.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    }
}
