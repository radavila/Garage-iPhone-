import Foundation
import SwiftData
import SwiftUI

struct CelebrationSlot: Identifiable, Equatable {
    var id: String
    var position: Int
    var movementName: String
    var pattern: String
    var loadText: String
    var notes: String
}

struct CelebrationSnapshot: Identifiable, Equatable {
    var id: String { resultId }
    var workoutId: String
    var resultId: String
    var title: String
    var weekday: String
    var score: Int
    var gymName: String?
    var completedAt: Date
    var slots: [CelebrationSlot]
    var records: [PersonalRecord]
}

struct ScalingSnapshot: Equatable {
    var resultId: String
    var timeFit: TimeFit
    var loadFit: LoadFit
    var plannedMinutes: Int?
    var durationSeconds: Int?

    var line: String {
        "Time: \(timeFit.label) · Load: \(loadFit.label)"
    }
}

enum FinishPresentation: Identifiable, Equatable {
    case celebration(CelebrationSnapshot)
    case newBest(CelebrationSnapshot, durationSeconds: Int?, timeDomain: String?)
    case scaling(ScalingSnapshot)

    var id: String {
        switch self {
        case .celebration(let snapshot):
            return "celebration-\(snapshot.resultId)"
        case .newBest(let snapshot, _, _):
            return "new-best-\(snapshot.resultId)"
        case .scaling(let snapshot):
            return "scaling-\(snapshot.resultId)"
        }
    }
}

/// In-memory finish flow. Not restored after a kill; the session itself stays saved.
@MainActor
final class SessionFinishCoordinator: ObservableObject {
    static let shared = SessionFinishCoordinator()

    @Published var presented: FinishPresentation?
    @Published var isAppActive = false

    private init() {}

    func presentAfterPhoneSave(workout: Workout, result: SessionResult, context: ModelContext) {
        let next = snapshot(workout: workout, result: result, context: context)
        // Wait for the Log sheet to finish dismissing before covering the tabs.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            self.presented = .celebration(next)
        }
    }

    func presentWatchSaveIfForeground(workout: Workout, result: SessionResult, context: ModelContext) {
        guard isAppActive else { return }
        presented = .celebration(snapshot(workout: workout, result: result, context: context))
    }

    func completeCelebration(context: ModelContext) {
        guard case .celebration(let snapshot) = presented else { return }
        let recorded = SessionCompletionService.recordCompletedTimeDomains(
            workoutId: snapshot.workoutId,
            context: context
        )
        PhoneWatchBridge.shared.publishTodayIfPossible()
        if snapshot.records.isEmpty {
            presented = .scaling(scalingSnapshot(from: recorded, resultId: snapshot.resultId))
        } else {
            presented = .newBest(
                snapshot,
                durationSeconds: recorded?.durationSeconds,
                timeDomain: recorded?.timeDomain
            )
        }
    }

    func dismissNewBest(context: ModelContext) {
        guard case .newBest(let snapshot, _, _) = presented else {
            presented = nil
            return
        }
        let result = SessionCompletionService.recordCompletedTimeDomains(
            workoutId: snapshot.workoutId,
            context: context
        )
        presented = .scaling(scalingSnapshot(from: result, resultId: snapshot.resultId))
    }

    func dismissScaling() {
        presented = nil
    }

    private func scalingSnapshot(from result: SessionResult?, resultId: String) -> ScalingSnapshot {
        ScalingSnapshot(
            resultId: resultId,
            timeFit: result?.timeFitValue ?? .unknown,
            loadFit: result?.loadFitValue ?? .unknown,
            plannedMinutes: result?.plannedMinutes,
            durationSeconds: result?.durationSeconds
        )
    }

    @MainActor
    static func snapshot(workout: Workout, result: SessionResult, context: ModelContext) -> CelebrationSnapshot {
        let gyms = (try? context.fetch(FetchDescriptor<Gym>())) ?? []
        let gymName: String? = {
            guard let gymId = result.gymId else { return nil }
            return gyms.first(where: { $0.id == gymId })?.name
        }()

        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.setLocalizedDateFormatFromTemplate("EEE")

        let slots = result.orderedSlotResults.map { slot in
            CelebrationSlot(
                id: slot.id,
                position: slot.position,
                movementName: slot.movementName,
                pattern: slot.pattern,
                loadText: slot.loadText,
                notes: slot.notes
            )
        }

        return CelebrationSnapshot(
            workoutId: workout.id,
            resultId: result.id,
            title: workout.title,
            weekday: formatter.string(from: workout.scheduledDate),
            score: result.score,
            gymName: gymName,
            completedAt: workout.completedAt ?? result.loggedAt,
            slots: slots,
            records: PersonalRecordService.records(for: result, context: context)
        )
    }

    private func snapshot(workout: Workout, result: SessionResult, context: ModelContext) -> CelebrationSnapshot {
        Self.snapshot(workout: workout, result: result, context: context)
    }
}

enum SessionDurationFormat {
    static func line(seconds: Int?, timeDomain: String?) -> String? {
        guard let seconds else { return nil }
        let minutes = seconds / 60
        let remainder = seconds % 60
        let duration: String
        if minutes >= 1 {
            duration = remainder == 0 ? "\(minutes) min" : "\(minutes) min \(remainder) s"
        } else {
            duration = "\(seconds) s"
        }
        if let timeDomain, !timeDomain.isEmpty {
            return "\(duration) · \(timeDomain)"
        }
        return duration
    }
}
