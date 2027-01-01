#if DEBUG
import Foundation
import SwiftData

/// `-GarageProgressDemo` fills a store with no results with eight weeks of logs for Progress screenshots.
/// It includes an older free-text log, a log from a deleted gym, and an Adapted swap at the hotel gym.
enum ProgressDemoSeeder {
    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-GarageProgressDemo")
    }

    private struct DemoSlot {
        var key: String
        var name: String
        var pattern: MovementPattern
        var sets: [SetEntry] = []
        var loadText: String? = nil
        var plannedKey: String? = nil
    }

    @MainActor
    static func seedIfRequested(context: ModelContext, now: Date = .now) {
        guard isRequested else { return }
        guard ((try? context.fetchCount(FetchDescriptor<SessionResult>())) ?? 0) == 0 else { return }
        let gyms = (try? context.fetch(FetchDescriptor<Gym>())) ?? []
        guard let home = gyms.first(where: \.isDefault) ?? gyms.first else { return }
        let hotel = gyms.first { $0.name == "Hotel Downtown" } ?? home
        let workouts = (try? context.fetch(FetchDescriptor<Workout>())) ?? []

        let calendar = Calendar.current
        let monday = ProgressCalendar.weekStart(now, calendar: calendar)

        func add(day: Int, title: String, slots: [DemoSlot], gymId: String?, weekStart: Date) {
            guard let date = calendar.date(byAdding: .day, value: day, to: weekStart),
                  let loggedAt = calendar.date(bySettingHour: 18, minute: 30, second: 0, of: date),
                  loggedAt < now else { return }
            let startedAt = loggedAt.addingTimeInterval(-Double(42 + day * 3) * 60)
            let workout = workouts.first { calendar.isDate($0.scheduledDate, inSameDayAs: date) && !$0.isRestDay }
                ?? {
                    let created = Workout(
                        title: title,
                        scheduledDate: date,
                        estimatedMinutes: 45,
                        methodologyKey: TrainingMethodology.default.rawValue
                    )
                    context.insert(created)
                    return created
                }()
            workout.isCompleted = true
            workout.completedAt = loggedAt
            workout.startedAt = startedAt

            let slotResults = slots.enumerated().map { index, slot in
                let row = SlotResult(
                    position: index + 1,
                    movementKey: slot.key,
                    movementName: slot.name,
                    pattern: slot.pattern.rawValue,
                    loadText: slot.loadText ?? SetSummaryFormatter.summary(slot.sets),
                    plannedMovementKey: slot.plannedKey
                )
                row.sets = slot.sets.enumerated().map { SetResult(entry: $0.element, index: $0.offset) }
                return row
            }
            context.insert(SessionResult(
                workoutId: workout.id,
                score: 0,
                loggedAt: loggedAt,
                gymId: gymId,
                startedAt: startedAt,
                endedAt: loggedAt,
                durationSeconds: Int(loggedAt.timeIntervalSince(startedAt)),
                warmUpStatus: WarmUpStatus.completed.rawValue,
                slotResults: slotResults
            ))
        }

        for weeksAgo in (0...7).reversed() {
            let step = Double(7 - weeksAgo)
            guard let weekStart = calendar.date(byAdding: .day, value: -7 * weeksAgo, to: monday) else { continue }

            let strengthA: [DemoSlot]
            if weeksAgo == 7 {
                strengthA = [
                    DemoSlot(key: "back_squat", name: "Back squat", pattern: .squat, loadText: "3×5 @ 185 lb"),
                    DemoSlot(key: "bench_press", name: "Bench press", pattern: .press, loadText: "3x5 @ 135 lb"),
                    DemoSlot(key: "pull_up", name: "Pull-up", pattern: .pull, loadText: "3×6"),
                ]
            } else {
                strengthA = [
                    DemoSlot(key: "back_squat", name: "Back squat", pattern: .squat,
                             sets: reps(3, 5, load: 185 + step * 5, lastRPE: 8), plannedKey: "back_squat"),
                    DemoSlot(key: "bench_press", name: "Bench press", pattern: .press,
                             sets: reps(3, 5, load: 135 + step * 2.5, lastRPE: 8.5), plannedKey: "bench_press"),
                    DemoSlot(key: "pull_up", name: "Pull-up", pattern: .pull,
                             sets: reps(3, 6 + Int(step / 2)), plannedKey: "pull_up"),
                    DemoSlot(key: "plank", name: "Plank", pattern: .core,
                             sets: (0..<3).map { _ in done(SetEntry(kind: .time, durationSeconds: 45)) }, plannedKey: "plank"),
                ]
            }
            add(day: 0, title: weeksAgo == 7 ? "Strength" : "Squat + press", slots: strengthA,
                gymId: weeksAgo == 7 ? nil : home.id, weekStart: weekStart)

            if weeksAgo != 7 {
                add(day: 2, title: "Conditioning", slots: [
                    DemoSlot(key: "bike", name: "Bike", pattern: .monostructural,
                             sets: [done(SetEntry(kind: .time, durationSeconds: 1200))], plannedKey: "bike"),
                    DemoSlot(key: "kettlebell_swing", name: "Kettlebell swing", pattern: .hinge,
                             sets: reps(5, 15, load: 53), plannedKey: "kettlebell_swing"),
                    DemoSlot(key: "burpee", name: "Burpee", pattern: .monostructural,
                             sets: reps(5, 10), plannedKey: "burpee"),
                ], gymId: home.id, weekStart: weekStart)
            } else {
                add(day: 2, title: "Conditioning", slots: [
                    DemoSlot(key: "row", name: "Row", pattern: .monostructural, loadText: "4:05"),
                ], gymId: nil, weekStart: weekStart)
            }

            if weeksAgo == 5 || weeksAgo == 2 {
                add(day: 3, title: "Hotel session", slots: [
                    DemoSlot(key: "goblet_squat", name: "Goblet squat", pattern: .squat,
                             sets: reps(3, 10, load: 50), plannedKey: "back_squat"),
                    DemoSlot(key: "push_up", name: "Push-up", pattern: .press,
                             sets: reps(3, 15 + Int(step)), plannedKey: "push_up"),
                    DemoSlot(key: "run", name: "Run", pattern: .monostructural,
                             sets: [done(SetEntry(kind: .distance, durationSeconds: 560 - Int(step) * 4, distanceMeters: 1609.344))],
                             plannedKey: "row"),
                ], gymId: hotel.id, weekStart: weekStart)
            } else {
                add(day: 3, title: "Hinge + pull", slots: [
                    DemoSlot(key: "deadlift", name: "Deadlift", pattern: .hinge,
                             sets: reps(3, 5, load: 255 + step * 10, lastRPE: 8), plannedKey: "deadlift"),
                    DemoSlot(key: "strict_press", name: "Strict press", pattern: .press,
                             sets: reps(3, 5, load: 95 + step * 2.5), plannedKey: "strict_press"),
                    DemoSlot(key: "row", name: "Row", pattern: .monostructural,
                             sets: [done(SetEntry(kind: .distance, durationSeconds: 236 - Int(step) * 2, distanceMeters: 1000))],
                             plannedKey: "row"),
                ], gymId: weeksAgo == 6 ? "deleted-demo-gym" : home.id, weekStart: weekStart)
            }
        }
        try? context.save()
    }

    private static func reps(_ count: Int, _ reps: Int, load: Double? = nil, lastRPE: Double? = nil) -> [SetEntry] {
        (0..<count).map { index in
            done(SetEntry(
                kind: .reps,
                reps: reps,
                loadValue: load,
                rpe: index == count - 1 ? lastRPE : nil
            ))
        }
    }

    private static func done(_ entry: SetEntry) -> SetEntry {
        var copy = entry
        copy.isCompleted = true
        return copy
    }
}
#endif
