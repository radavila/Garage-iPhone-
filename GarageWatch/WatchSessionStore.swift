import Foundation
import WatchConnectivity

/// Watch-side session mirror + command sender. Phone owns SwiftData.
@MainActor
final class WatchSessionStore: NSObject, ObservableObject {
    @Published private(set) var payload: WatchTodayPayload = .empty
    @Published private(set) var isReachable = false
    @Published private(set) var statusMessage: String?
    @Published var isSessionStarted = false
    @Published var lastError: String?

    override init() {
        super.init()
        activate()
    }

    func activate() {
        guard WCSession.isSupported() else {
            statusMessage = "WatchConnectivity unavailable"
            loadPreviewIfNeeded()
            return
        }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func refreshFromContext() {
        guard WCSession.isSupported() else { return }
        let context = WCSession.default.receivedApplicationContext
        apply(applicationContext: context)
    }

    func startSession() {
        guard let workout = payload.workout, !workout.isCompleted, !workout.isRestDay else { return }
        isSessionStarted = true
        send(.start(workoutId: workout.id))
    }

    func completeSimple(score: Int) {
        guard let workout = payload.workout, !workout.isCompleted else { return }
        send(.completeSimple(workoutId: workout.id, score: score)) { [weak self] ok in
            Task { @MainActor in
                guard let self else { return }
                if ok {
                    self.isSessionStarted = false
                    // Optimistic local mark until phone republishes.
                    var next = self.payload
                    if var updated = next.workout {
                        updated.isCompleted = true
                        updated.loggedScore = score
                        next.workout = updated
                        self.payload = next
                    }
                }
            }
        }
    }

    func openFullLogOnPhone() {
        guard let workout = payload.workout else { return }
        send(.openFullLog(workoutId: workout.id))
        statusMessage = "Open Log on iPhone"
    }

    private func send(
        _ message: WatchPhoneMessage,
        completion: ((Bool) -> Void)? = nil
    ) {
        guard WCSession.isSupported() else {
            lastError = "WatchConnectivity unavailable"
            completion?(false)
            return
        }
        let session = WCSession.default
        guard session.activationState == .activated else {
            lastError = "Not connected to iPhone"
            completion?(false)
            return
        }

        do {
            let dictionary = try message.asDictionary()
            if session.isReachable {
                session.sendMessage(dictionary, replyHandler: { reply in
                    let ok = (reply["ok"] as? Bool) ?? false
                    Task { @MainActor in
                        self.lastError = ok ? nil : (reply["error"] as? String)
                        completion?(ok)
                    }
                }, errorHandler: { error in
                    // Fall back to queued transfer when interactive send fails.
                    session.transferUserInfo(dictionary)
                    Task { @MainActor in
                        self.lastError = error.localizedDescription
                        completion?(true)
                    }
                })
            } else {
                session.transferUserInfo(dictionary)
                lastError = nil
                completion?(true)
            }
        } catch {
            lastError = "Could not send to iPhone"
            completion?(false)
        }
    }

    private func apply(applicationContext: [String: Any]) {
        guard !applicationContext.isEmpty else {
            loadPreviewIfNeeded()
            return
        }
        do {
            let next = try WatchTodayPayload.decode(fromApplicationContext: applicationContext)
            payload = next
            if next.workout?.isCompleted == true {
                isSessionStarted = false
            }
            statusMessage = nil
            lastError = nil
        } catch {
            loadPreviewIfNeeded()
        }
    }

    /// Simulator / unpaired preview so the Watch UI is reviewable without a live phone mirror.
    private func loadPreviewIfNeeded() {
        guard payload.workout == nil else { return }
        #if DEBUG
        payload = .previewSample
        statusMessage = "Preview · connect iPhone for live session"
        #endif
    }
}

extension WatchSessionStore: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        Task { @MainActor in
            self.isReachable = session.isReachable
            if let error {
                self.lastError = error.localizedDescription
            }
            self.refreshFromContext()
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.isReachable = session.isReachable
        }
    }

    nonisolated func session(
        _ session: WCSession,
        didReceiveApplicationContext applicationContext: [String: Any]
    ) {
        Task { @MainActor in
            self.apply(applicationContext: applicationContext)
        }
    }
}

extension WatchTodayPayload {
    static var previewSample: WatchTodayPayload {
        WatchTodayPayload(
            version: payloadVersion,
            updatedAt: .now,
            activeGymName: "Home Garage",
            activeGymId: "preview-gym",
            workout: WatchWorkoutPayload(
                id: "preview-workout",
                title: "Lower strength",
                estimatedMinutes: 55,
                isCompleted: false,
                isRestDay: false,
                loggedScore: nil,
                slots: [
                    WatchSlotPayload(
                        id: "1-back_squat",
                        position: 1,
                        movementName: "Back squat",
                        prescription: "5×5",
                        pattern: "squat",
                        adaptedLabel: nil
                    ),
                    WatchSlotPayload(
                        id: "2-romanian_deadlift",
                        position: 2,
                        movementName: "Romanian deadlift",
                        prescription: "3×8",
                        pattern: "hinge",
                        adaptedLabel: nil
                    ),
                    WatchSlotPayload(
                        id: "3-row",
                        position: 3,
                        movementName: "Row",
                        prescription: "1000 m",
                        pattern: "monostructural",
                        adaptedLabel: "Adapted · was Assault bike"
                    ),
                ]
            )
        )
    }
}
