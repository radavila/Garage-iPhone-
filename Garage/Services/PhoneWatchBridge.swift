import Foundation
import SwiftData
import WatchConnectivity

/// iPhone WatchConnectivity hub: mirrors today’s session to the Watch and applies wrist commands.
@MainActor
final class PhoneWatchBridge: NSObject, ObservableObject {
    static let shared = PhoneWatchBridge()

    /// When Watch asks for full Log, Today opens `LogResultsView` for this workout id.
    @Published var pendingOpenLogWorkoutId: String?

    private var modelContext: ModelContext?
    private var lastPublishedPayload: WatchTodayPayload?

    private override init() {
        super.init()
    }

    func activate(modelContext: ModelContext) {
        self.modelContext = modelContext
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
        publishTodayIfPossible()
    }

    func publishTodayIfPossible() {
        guard let modelContext else { return }
        let payload = WatchSessionBuilder.makeTodayPayload(context: modelContext)
        publish(payload)
    }

    func publish(_ payload: WatchTodayPayload) {
        lastPublishedPayload = payload
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        guard session.isPaired, session.isWatchAppInstalled else { return }

        do {
            try session.updateApplicationContext(payload.asApplicationContext())
        } catch {
            // Best-effort mirror; next publish retries.
        }
    }

    private func handle(_ message: WatchPhoneMessage) -> [String: Any] {
        guard let modelContext else {
            return ["ok": false, "error": "no_context"]
        }

        switch message.command {
        case .startSession:
            applyStart(message, context: modelContext)
            publishTodayIfPossible()
            return ["ok": true, "command": message.command.rawValue]

        case .completeSimple:
            guard let reply = applySimpleCompletion(message, context: modelContext) else {
                return ["ok": false, "error": "complete_failed"]
            }
            publishTodayIfPossible()
            return reply

        case .openFullLog:
            pendingOpenLogWorkoutId = message.workoutId
            return ["ok": true, "command": message.command.rawValue]

        case .toggleWarmUp:
            guard let itemId = message.warmUpItemId else {
                return ["ok": false, "error": "missing_warmup_item"]
            }
            applyWarmUpToggle(workoutId: message.workoutId, itemId: itemId, context: modelContext)
            publishTodayIfPossible()
            return ["ok": true, "command": message.command.rawValue]

        case .skipWarmUp:
            applyWarmUpSkip(workoutId: message.workoutId, context: modelContext)
            publishTodayIfPossible()
            return ["ok": true, "command": message.command.rawValue]

        case .roundDone:
            let applied = GuidedSessionCenter.shared.roundDoneExternally(
                workoutId: message.workoutId,
                expectedCompleted: message.score ?? -1
            )
            publishTodayIfPossible()
            return ["ok": true, "command": message.command.rawValue, "applied": applied]

        case .completeSet:
            guard let setId = message.setId else {
                return ["ok": false, "error": "missing_set"]
            }
            let applied = GuidedSessionCenter.shared.completeSetExternally(workoutId: message.workoutId, setId: setId)
            publishTodayIfPossible()
            return ["ok": true, "command": message.command.rawValue, "applied": applied]

        case .finishCelebration:
            let recorded = SessionCompletionService.recordCompletedTimeDomains(
                workoutId: message.workoutId,
                context: modelContext
            )
            publishTodayIfPossible()
            var reply: [String: Any] = ["ok": true, "command": message.command.rawValue]
            if let seconds = recorded?.durationSeconds {
                reply["durationSeconds"] = seconds
            }
            if let timeDomain = recorded?.timeDomain {
                reply["timeDomain"] = timeDomain
            }
            if let scalingLine = recorded?.scalingLine {
                reply["scalingLine"] = scalingLine
            }
            return reply
        }
    }

    private func applyWarmUpToggle(workoutId: String, itemId: String, context: ModelContext) {
        var descriptor = FetchDescriptor<Workout>(predicate: #Predicate { $0.id == workoutId })
        descriptor.fetchLimit = 1
        guard let workout = try? context.fetch(descriptor).first else { return }
        WarmUpStore.toggle(workout: workout, itemId: itemId, context: context)
    }

    private func applyWarmUpSkip(workoutId: String, context: ModelContext) {
        var descriptor = FetchDescriptor<Workout>(predicate: #Predicate { $0.id == workoutId })
        descriptor.fetchLimit = 1
        guard let workout = try? context.fetch(descriptor).first else { return }
        WarmUpStore.skip(workout: workout, context: context)
    }

    private func applyStart(_ message: WatchPhoneMessage, context: ModelContext) {
        let workoutId = message.workoutId
        var descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.id == workoutId }
        )
        descriptor.fetchLimit = 1
        guard let workout = try? context.fetch(descriptor).first else { return }
        SessionCompletionService.markStarted(workout: workout, context: context)
    }

    private func applySimpleCompletion(_ message: WatchPhoneMessage, context: ModelContext) -> [String: Any]? {
        let workoutId = message.workoutId
        var descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.id == workoutId }
        )
        descriptor.fetchLimit = 1
        guard let workout = try? context.fetch(descriptor).first else { return nil }

        let result: SessionResult
        if workout.isCompleted {
            var resultDescriptor = FetchDescriptor<SessionResult>(
                predicate: #Predicate { $0.workoutId == workoutId }
            )
            resultDescriptor.fetchLimit = 1
            guard let existing = try? context.fetch(resultDescriptor).first else { return nil }
            result = existing
        } else {
            let score = message.score ?? 0
            result = SessionCompletionService.complete(
                workout: workout,
                score: score,
                skipDetails: message.skipDetails ?? true,
                context: context
            )
            SessionFinishCoordinator.shared.presentWatchSaveIfForeground(
                workout: workout,
                result: result,
                context: context
            )
        }

        var reply: [String: Any] = ["ok": true, "command": message.command.rawValue]
        let records = PersonalRecordService.records(for: result, context: context).map(\.watchPayload)
        if let data = try? JSONEncoder.watch.encode(records),
           let json = String(data: data, encoding: .utf8) {
            reply["recordsJSON"] = json
        }
        return reply
    }
}

extension PhoneWatchBridge: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        Task { @MainActor in
            publishTodayIfPossible()
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            publishTodayIfPossible()
        }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            publishTodayIfPossible()
        }
    }

    nonisolated func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        Task { @MainActor in
            do {
                let command = try WatchPhoneMessage.decode(from: message)
                replyHandler(handle(command))
            } catch {
                replyHandler(["ok": false, "error": "bad_message"])
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in
            guard let command = try? WatchPhoneMessage.decode(from: message) else { return }
            _ = handle(command)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        Task { @MainActor in
            guard let command = try? WatchPhoneMessage.decode(from: userInfo) else { return }
            _ = handle(command)
        }
    }
}
