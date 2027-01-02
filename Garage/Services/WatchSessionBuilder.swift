import Foundation
import SwiftData

/// Builds the WatchConnectivity today snapshot from SwiftData + AdaptationEngine.
enum WatchSessionBuilder {
    @MainActor
    static func makeTodayPayload(context: ModelContext) -> WatchTodayPayload {
        let settings = (try? context.fetch(FetchDescriptor<UserSettings>()))?.first
        let gyms = (try? context.fetch(FetchDescriptor<Gym>())) ?? []
        let movements = (try? context.fetch(FetchDescriptor<Movement>())) ?? []
        let substitutions = (try? context.fetch(FetchDescriptor<MovementSubstitution>())) ?? []

        let activeGym: Gym? = {
            if let activeId = settings?.activeGymId,
               let match = gyms.first(where: { $0.id == activeId }) {
                return match
            }
            return gyms.first(where: \.isDefault) ?? gyms.first
        }()

        let start = Calendar.current.startOfDay(for: .now)
        var workoutDescriptor = FetchDescriptor<Workout>(
            sortBy: [SortDescriptor(\.scheduledDate, order: .reverse)]
        )
        let workouts = (try? context.fetch(workoutDescriptor)) ?? []
        let today = workouts.first { Calendar.current.isDate($0.scheduledDate, inSameDayAs: start) }

        var resultDescriptor = FetchDescriptor<SessionResult>()
        let results = (try? context.fetch(resultDescriptor)) ?? []
        let todayResult = today.flatMap { workout in
            results.first { $0.workoutId == workout.id }
        }

        let workoutPayload: WatchWorkoutPayload? = today.map { workout in
            let slots: [WatchSlotPayload]
            if workout.isRestDay {
                slots = []
            } else if let gym = activeGym {
                let adapted = WorkoutAdaptation.render(
                    workout: workout,
                    gym: gym,
                    movements: movements,
                    substitutions: substitutions,
                    limitations: WorkoutAdaptation.appliedLimitations(context: context),
                    preset: ScalingPresetStore.preset(for: gym.id, context: context)
                )
                let hints = LastTimeService.hints(
                    for: adapted.map { (position: $0.position, movementKey: $0.renderedMovementKey) },
                    workoutId: workout.id,
                    context: context
                )
                slots = adapted.map { slot in
                    WatchSlotPayload(
                        id: slot.id,
                        position: slot.position,
                        movementName: slot.renderedMovementName,
                        prescription: slot.prescription,
                        pattern: slot.pattern,
                        adaptedLabel: slot.adaptedLabel,
                        cue: MovementGuideCatalog.shared.firstCue(for: slot.renderedMovementKey),
                        lastTime: hints[slot.position]?.watchLine
                    )
                }
            } else {
                slots = workout.orderedSlots.map { slot in
                    WatchSlotPayload(
                        id: "\(slot.position)-\(slot.movementKey)",
                        position: slot.position,
                        movementName: slot.movementName,
                        prescription: slot.prescription,
                        pattern: slot.pattern,
                        adaptedLabel: nil,
                        cue: MovementGuideCatalog.shared.firstCue(for: slot.movementKey)
                    )
                }
            }

            let records = todayResult.map { PersonalRecordService.records(for: $0, context: context) } ?? []
            let adaptedForWarmUp: [AdaptedSlot]
            if workout.isRestDay {
                adaptedForWarmUp = []
            } else if let gym = activeGym {
                adaptedForWarmUp = WorkoutAdaptation.render(
                    workout: workout,
                    gym: gym,
                    movements: movements,
                    substitutions: substitutions,
                    limitations: WorkoutAdaptation.appliedLimitations(context: context),
                    preset: ScalingPresetStore.preset(for: gym.id, context: context)
                )
            } else {
                adaptedForWarmUp = []
            }
            let warmUp = workout.isRestDay || workout.isCompleted
                ? nil
                : WarmUpStore.ensure(workout: workout, adapted: adaptedForWarmUp, gym: activeGym, context: context)

            return WatchWorkoutPayload(
                id: workout.id,
                title: workout.title,
                estimatedMinutes: workout.estimatedMinutes,
                isCompleted: workout.isCompleted,
                isRestDay: workout.isRestDay,
                loggedScore: todayResult.flatMap { $0.score > 0 ? $0.score : nil },
                slots: slots,
                completedAt: workout.completedAt,
                loggedAt: todayResult?.loggedAt,
                durationSeconds: todayResult?.durationSeconds,
                timeDomain: todayResult?.timeDomain,
                newRecords: records.isEmpty ? nil : records.map(\.watchPayload),
                scalingLine: todayResult?.timeFit == nil ? nil : todayResult?.scalingLine,
                guided: workout.isCompleted ? nil : guidedPayload(draft: LogDraft.decode(workout.logDraftJSON)),
                warmup: warmUp.map(watchWarmUp),
                conditioning: workout.isCompleted ? nil : conditioningPayload(draft: LogDraft.decode(workout.logDraftJSON))
            )
        }

        return WatchTodayPayload(
            version: WatchTodayPayload.payloadVersion,
            updatedAt: .now,
            activeGymName: activeGym?.name,
            activeGymId: activeGym?.id,
            workout: workoutPayload
        )
    }

    static func watchWarmUp(_ log: WarmUpLog) -> WatchWarmUpPayload {
        WatchWarmUpPayload(
            status: log.status.rawValue,
            estimatedMinutes: log.estimatedMinutes,
            items: log.items.map {
                WatchWarmUpItemPayload(id: $0.id, name: $0.name, prescription: $0.prescription, done: $0.done)
            }
        )
    }

    /// The Watch guided card, from the same content as the Live Activity.
    static func guidedPayload(draft: LogDraft?) -> WatchGuidedPayload? {
        guard let draft, let state = GuidedActivityContent.state(for: draft) else { return nil }
        return WatchGuidedPayload(
            currentSlotPosition: state.slotPosition,
            movementName: state.movementName,
            setIndex: state.setNumber - 1,
            setCount: state.setCount,
            setId: state.setId,
            phase: state.phase,
            restEndsAt: state.restEndsAt,
            setDetail: state.setDetail
        )
    }

    static func conditioningPayload(draft: LogDraft?) -> WatchConditioningPayload? {
        guard let run = draft?.conditioning, run.isActive || run.phase == .scoring || run.phase == .finished else { return nil }
        return WatchConditioningPayload(
            modeLabel: run.mode.label,
            clockStartedAt: (run.phaseStartedAt ?? run.startedAt).map(Date.init(timeIntervalSince1970:)),
            clockEndsAt: run.phaseEndsAt.map(Date.init(timeIntervalSince1970:)),
            countsDown: run.mode != .forTime || run.phase == .countdown,
            completedRounds: run.completedRounds,
            canRoundDone: run.showsRoundDone,
            scoreLine: run.historyLine
        )
    }
}
