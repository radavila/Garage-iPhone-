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
            // Phone has no separate “started” persistence; acknowledge for Watch UI.
            publishTodayIfPossible()
            return ["ok": true, "command": message.command.rawValue]

        case .completeSimple:
            guard applySimpleCompletion(message, context: modelContext) else {
                return ["ok": false, "error": "complete_failed"]
            }
            publishTodayIfPossible()
            return ["ok": true, "command": message.command.rawValue]

        case .openFullLog:
            pendingOpenLogWorkoutId = message.workoutId
            return ["ok": true, "command": message.command.rawValue]
        }
    }

    private func applySimpleCompletion(_ message: WatchPhoneMessage, context: ModelContext) -> Bool {
        let workoutId = message.workoutId
        var descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.id == workoutId }
        )
        descriptor.fetchLimit = 1
        guard let workout = try? context.fetch(descriptor).first else { return false }
        if workout.isCompleted { return true }

        let score = message.score ?? 0
        SessionCompletionService.complete(
            workout: workout,
            score: score,
            skipDetails: message.skipDetails ?? true,
            context: context
        )
        return true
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
