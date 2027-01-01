import Foundation
import WatchConnectivity
import WatchKit

/// Watch-side session mirror + command sender. Phone owns SwiftData.
@MainActor
final class WatchSessionStore: NSObject, ObservableObject {
    @Published private(set) var payload: WatchTodayPayload = .empty
    @Published private(set) var isReachable = false
    @Published private(set) var statusMessage: String?
    @Published var isSessionStarted = false
    @Published var lastError: String?
    @Published var finishPhase: WatchFinishPhase = .idle
    @Published var finishRecords: [WatchPersonalRecord] = []
    @Published var finishDurationSeconds: Int?
    @Published var finishTimeDomain: String?
    @Published var finishScalingLine: String?

    private var lastKnownCompleted: Bool?
    private var restHapticTask: Task<Void, Never>?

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
        send(.completeSimple(workoutId: workout.id, score: score)) { [weak self] ok, reply in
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
                    if let json = reply?["recordsJSON"] as? String,
                       let data = json.data(using: .utf8),
                       let records = try? JSONDecoder.watch.decode([WatchPersonalRecord].self, from: data) {
                        self.finishRecords = records
                    } else {
                        self.finishRecords = self.payload.workout?.newRecords ?? []
                    }
                    self.lastKnownCompleted = true
                    self.finishPhase = .celebration
                }
            }
        }
    }

    func completeCelebration() {
        guard let workout = payload.workout else {
            finishPhase = .idle
            return
        }
        send(.finishCelebration(workoutId: workout.id)) { [weak self] _, reply in
            Task { @MainActor in
                guard let self else { return }
                if let seconds = reply?["durationSeconds"] as? Int {
                    self.finishDurationSeconds = seconds
                } else if let seconds = reply?["durationSeconds"] as? NSNumber {
                    self.finishDurationSeconds = seconds.intValue
                }
                if let domain = reply?["timeDomain"] as? String {
                    self.finishTimeDomain = domain
                }
                if let line = reply?["scalingLine"] as? String, !line.isEmpty {
                    self.finishScalingLine = line
                } else {
                    self.finishScalingLine = self.payload.workout?.scalingLine
                }
                self.refreshFromContext()
                if self.finishRecords.isEmpty {
                    self.finishRecords = self.payload.workout?.newRecords ?? []
                }
                if self.finishRecords.isEmpty {
                    self.showScalingOrIdle()
                } else {
                    self.finishPhase = .newBest
                }
            }
        }
        if finishRecords.isEmpty {
            finishRecords = payload.workout?.newRecords ?? []
        }
    }

    func dismissNewBest() {
        finishRecords = []
        showScalingOrIdle()
    }

    func dismissScaling() {
        finishPhase = .idle
        finishRecords = []
        finishDurationSeconds = nil
        finishTimeDomain = nil
        finishScalingLine = nil
    }

    private func showScalingOrIdle() {
        let line = finishScalingLine ?? payload.workout?.scalingLine
        if let line, !line.isEmpty {
            finishScalingLine = line
            finishPhase = .scaling
        } else {
            dismissScaling()
        }
    }

    func toggleWarmUp(itemId: String) {
        guard let workout = payload.workout, !workout.isCompleted else { return }
        send(.toggleWarmUp(workoutId: workout.id, itemId: itemId)) { [weak self] ok, _ in
            Task { @MainActor in
                guard let self, ok else { return }
                self.refreshFromContext()
            }
        }
    }

    func skipWarmUp() {
        guard let workout = payload.workout, !workout.isCompleted else { return }
        send(.skipWarmUp(workoutId: workout.id)) { [weak self] ok, _ in
            Task { @MainActor in
                guard let self, ok else { return }
                self.refreshFromContext()
            }
        }
    }

    /// Conditioning **Round done**. The phone applies it only if the completed-round count still matches.
    func roundDone() {
        guard let workout = payload.workout, !workout.isCompleted,
              let timer = workout.conditioning, timer.canRoundDone else { return }
        send(.roundDone(workoutId: workout.id, completedRounds: timer.completedRounds)) { [weak self] ok, _ in
            Task { @MainActor in
                guard let self, ok else { return }
                WKInterfaceDevice.current().play(.click)
                self.refreshFromContext()
            }
        }
    }

    /// Guided **Set done**. The phone applies it only if this set is still the next open one.
    func completeSet() {
        guard let workout = payload.workout, !workout.isCompleted,
              let setId = workout.guided?.setId else { return }
        send(.completeSet(workoutId: workout.id, setId: setId)) { [weak self] ok, _ in
            Task { @MainActor in
                guard let self, ok else { return }
                WKInterfaceDevice.current().play(.click)
                self.refreshFromContext()
            }
        }
    }

    /// Haptic at rest end while the Watch app is active.
    private func scheduleRestHaptic(for guided: WatchGuidedPayload?) {
        restHapticTask?.cancel()
        guard let guided, guided.isResting, let endsAt = guided.restEndsAt else { return }
        let delay = endsAt.timeIntervalSinceNow
        guard delay > 0 else { return }
        restHapticTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            WKInterfaceDevice.current().play(.notification)
        }
    }

    func openFullLogOnPhone() {
        guard let workout = payload.workout else { return }
        send(.openFullLog(workoutId: workout.id))
        statusMessage = "Open Log on iPhone"
    }

    private func send(
        _ message: WatchPhoneMessage,
        completion: ((Bool, [String: Any]?) -> Void)? = nil
    ) {
        guard WCSession.isSupported() else {
            lastError = "WatchConnectivity unavailable"
            completion?(false, nil)
            return
        }
        let session = WCSession.default
        guard session.activationState == .activated else {
            lastError = "Not connected to iPhone"
            completion?(false, nil)
            return
        }

        do {
            let dictionary = try message.asDictionary()
            if session.isReachable {
                session.sendMessage(dictionary, replyHandler: { reply in
                    let ok = (reply["ok"] as? Bool) ?? false
                    Task { @MainActor in
                        self.lastError = ok ? nil : (reply["error"] as? String)
                        completion?(ok, reply)
                    }
                }, errorHandler: { error in
                    // Fall back to queued transfer when interactive send fails.
                    session.transferUserInfo(dictionary)
                    Task { @MainActor in
                        self.lastError = error.localizedDescription
                        completion?(true, nil)
                    }
                })
            } else {
                session.transferUserInfo(dictionary)
                lastError = nil
                completion?(true, nil)
            }
        } catch {
            lastError = "Could not send to iPhone"
            completion?(false, nil)
        }
    }

    private func apply(applicationContext: [String: Any]) {
        guard !applicationContext.isEmpty else {
            loadPreviewIfNeeded()
            return
        }
        do {
            let next = try WatchTodayPayload.decode(fromApplicationContext: applicationContext)
            let wasCompleted = lastKnownCompleted
            if next.workout?.guided?.restEndsAt != payload.workout?.guided?.restEndsAt {
                scheduleRestHaptic(for: next.workout?.guided)
            }
            payload = next
            if let workout = next.workout {
                if workout.isCompleted {
                    isSessionStarted = false
                }
                if wasCompleted == false, workout.isCompleted, finishPhase == .idle {
                    finishRecords = workout.newRecords ?? []
                    finishPhase = .celebration
                }
                if finishPhase != .idle, let records = workout.newRecords, !records.isEmpty {
                    finishRecords = records
                }
                lastKnownCompleted = workout.isCompleted
            } else {
                lastKnownCompleted = nil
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
        if ProcessInfo.processInfo.arguments.contains("-GarageWatchGuidedPreview") {
            payload.workout?.guided = WatchGuidedPayload(
                currentSlotPosition: 1,
                movementName: "Back squat",
                setIndex: 1,
                setCount: 5,
                setId: "preview-set-2",
                phase: "rest",
                restEndsAt: Date.now.addingTimeInterval(150),
                setDetail: "185 lb × 5"
            )
            isSessionStarted = true
        }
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

enum WatchFinishPhase {
    case idle
    case celebration
    case newBest
    case scaling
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
                        adaptedLabel: nil,
                        cue: "Set the bar on the upper back, grip tight, and brace your trunk before each rep."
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
