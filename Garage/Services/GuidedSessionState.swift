import Foundation

enum GuidedPhase: String, Codable, Sendable {
    case work
    case rest
    case finished
}

/// Guided session position, saved inside the Log draft (`LogDraft.guided`) so it survives backgrounding
/// and relaunch, and Log opens with the same sets.
struct GuidedProgress: Codable, Equatable, Sendable {
    var slotIndex: Int = 0
    var phase: GuidedPhase = .work
    /// Epoch seconds when the current rest ends.
    var restEndsAt: Double? = nil
    /// Length of the current rest, for the countdown ring.
    var restTotalSeconds: Int? = nil
    /// Epoch seconds when the running work timer ends (timed sets and duration blocks).
    var workEndsAt: Double? = nil
    /// Epoch seconds when the timed-set start countdown ends.
    var workCountdownEndsAt: Double? = nil
    /// Rest per slot id after a ±15 s change during the session.
    var restSecondsBySlot: [String: Int] = [:]

    init(slotIndex: Int = 0) {
        self.slotIndex = slotIndex
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        slotIndex = try container.decodeIfPresent(Int.self, forKey: .slotIndex) ?? 0
        phase = try container.decodeIfPresent(GuidedPhase.self, forKey: .phase) ?? .work
        restEndsAt = try container.decodeIfPresent(Double.self, forKey: .restEndsAt)
        restTotalSeconds = try container.decodeIfPresent(Int.self, forKey: .restTotalSeconds)
        workEndsAt = try container.decodeIfPresent(Double.self, forKey: .workEndsAt)
        workCountdownEndsAt = try container.decodeIfPresent(Double.self, forKey: .workCountdownEndsAt)
        restSecondsBySlot = try container.decodeIfPresent([String: Int].self, forKey: .restSecondsBySlot) ?? [:]
    }
}

enum GuidedEvent: Equatable, Sendable {
    case none
    case restEnded
    case workEnded
    case countdownEnded
}

/// Pure state machine for guided sessions: current slot, next open set, work or rest, and rest end.
/// Every change goes through the Log draft. Android mirrors these rules in `GuidedSessionState.kt`.
enum GuidedSessionState {
    static func progress(_ draft: LogDraft) -> GuidedProgress {
        draft.guided ?? GuidedProgress()
    }

    /// Adds guided progress to a draft, starting at the first slot that still has an open set.
    static func start(_ draft: LogDraft) -> LogDraft {
        var next = draft
        if next.guided == nil {
            next.guided = GuidedProgress(slotIndex: nextOpenSlot(in: draft.slots, from: 0) ?? 0)
            if isFinished(next) { next.guided?.phase = .finished }
        }
        if let index = currentSlotIndex(next) { next.guided?.slotIndex = index }
        return next
    }

    static func currentSlotIndex(_ draft: LogDraft) -> Int? {
        guard !draft.slots.isEmpty else { return nil }
        return min(max(progress(draft).slotIndex, 0), draft.slots.count - 1)
    }

    static func currentSlot(_ draft: LogDraft) -> SlotLogDraft? {
        currentSlotIndex(draft).map { draft.slots[$0] }
    }

    /// The first set in the current slot that is not done yet.
    static func currentSetIndex(_ draft: LogDraft) -> Int? {
        currentSlot(draft)?.sets.firstIndex { !$0.isCompleted }
    }

    static func nextSlot(_ draft: LogDraft) -> SlotLogDraft? {
        guard let index = currentSlotIndex(draft), index + 1 < draft.slots.count else { return nil }
        return draft.slots[index + 1]
    }

    static func isSlotDone(_ slot: SlotLogDraft) -> Bool {
        slot.sets.allSatisfy(\.isCompleted)
    }

    static func isFinished(_ draft: LogDraft) -> Bool {
        draft.slots.allSatisfy(isSlotDone)
    }

    static func restSeconds(for slot: SlotLogDraft, methodology: TrainingMethodology, progress: GuidedProgress) -> Int {
        progress.restSecondsBySlot[slot.id] ?? RestDefaults.seconds(for: methodology, pattern: slot.pattern)
    }

    /// Marks the current open set done and starts rest. After a slot's last set, moves to the next open slot.
    static func completeSet(_ draft: LogDraft, methodology: TrainingMethodology, now: Date) -> LogDraft {
        var next = start(draft)
        guard let slotIndex = currentSlotIndex(next) else { return next }
        guard let setIndex = currentSetIndex(next) else {
            let open = nextOpenSlot(in: next.slots, from: slotIndex) ?? slotIndex
            next.guided?.slotIndex = open
            return next
        }
        return markDone(next, slotIndex: slotIndex, setIndex: setIndex, methodology: methodology, now: now)
    }

    /// **Set done** from outside the guided view (Live Activity, Watch). The tap names the set it saw, so a
    /// repeated or late tap that no longer matches the current open set is ignored.
    static func completeSetExternally(
        _ draft: LogDraft,
        expectedSetId: String,
        methodology: TrainingMethodology,
        now: Date
    ) -> (draft: LogDraft, applied: Bool) {
        let started = start(draft)
        guard let slot = currentSlot(started),
              let setIndex = currentSetIndex(started),
              slot.sets[setIndex].id == expectedSetId else { return (draft, false) }
        return (completeSet(started, methodology: methodology, now: now), true)
    }

    /// The checklist's done check. Marking a set done starts rest like **Set done**; clearing it reopens the set.
    static func toggleSet(
        _ draft: LogDraft,
        slotId: String,
        setId: String,
        methodology: TrainingMethodology,
        now: Date
    ) -> LogDraft {
        var next = start(draft)
        guard let slotIndex = next.slots.firstIndex(where: { $0.id == slotId }),
              let setIndex = next.slots[slotIndex].sets.firstIndex(where: { $0.id == setId }) else { return next }
        if next.slots[slotIndex].sets[setIndex].isCompleted {
            next.slots[slotIndex].sets[setIndex].isCompleted = false
            if next.guided?.phase == .finished { next.guided?.phase = .work }
            return next
        }
        return markDone(next, slotIndex: slotIndex, setIndex: setIndex, methodology: methodology, now: now)
    }

    static func skipRest(_ draft: LogDraft) -> LogDraft {
        var next = start(draft)
        let finished = isFinished(next)
        next.guided?.restEndsAt = nil
        next.guided?.restTotalSeconds = nil
        next.guided?.phase = finished ? .finished : .work
        return next
    }

    /// ±15 s. Changes the running rest and keeps the new length for the current slot's later sets.
    static func adjustRest(_ draft: LogDraft, by delta: Int, methodology: TrainingMethodology, now: Date) -> LogDraft {
        var next = start(draft)
        guard let slot = currentSlot(next), var progress = next.guided else { return next }
        let base = restSeconds(for: slot, methodology: methodology, progress: progress)
        progress.restSecondsBySlot[slot.id] = RestDefaults.clamped(base + delta)

        if progress.phase == .rest, let endsAt = progress.restEndsAt {
            let moved = max(now.timeIntervalSince1970, endsAt + Double(delta))
            progress.restTotalSeconds = max(0, (progress.restTotalSeconds ?? 0) + delta)
            if moved <= now.timeIntervalSince1970 {
                progress.restEndsAt = nil
                progress.restTotalSeconds = nil
                progress.phase = .work
            } else {
                progress.restEndsAt = moved
            }
        }
        next.guided = progress
        return next
    }

    /// Starts the work timer for a timed set or duration block. Ends any rest.
    /// `countdownSeconds` of 5 or 10 inserts a start countdown; 0 starts work immediately.
    static func startWork(_ draft: LogDraft, now: Date, countdownSeconds: Int = 0) -> LogDraft {
        var next = start(draft)
        guard let slotIndex = currentSlotIndex(next),
              let setIndex = currentSetIndex(next),
              let seconds = next.slots[slotIndex].sets[setIndex].durationSeconds,
              seconds > 0,
              next.slots[slotIndex].sets[setIndex].kind == .time else { return next }
        next.guided?.restEndsAt = nil
        next.guided?.restTotalSeconds = nil
        next.guided?.phase = .work
        let epoch = now.timeIntervalSince1970
        let countdown = countdownSeconds == 5 || countdownSeconds == 10 ? countdownSeconds : 0
        if countdown > 0 {
            next.guided?.workCountdownEndsAt = epoch + Double(countdown)
            next.guided?.workEndsAt = nil
        } else {
            next.guided?.workCountdownEndsAt = nil
            next.guided?.workEndsAt = epoch + Double(seconds)
        }
        return next
    }

    static func skipWorkCountdown(_ draft: LogDraft, now: Date) -> LogDraft {
        var next = start(draft)
        guard next.guided?.workCountdownEndsAt != nil,
              let slotIndex = currentSlotIndex(next),
              let setIndex = currentSetIndex(next),
              let seconds = next.slots[slotIndex].sets[setIndex].durationSeconds,
              seconds > 0 else { return next }
        next.guided?.workCountdownEndsAt = nil
        next.guided?.workEndsAt = now.timeIntervalSince1970 + Double(seconds)
        return next
    }

    static func stopWork(_ draft: LogDraft) -> LogDraft {
        var next = start(draft)
        next.guided?.workEndsAt = nil
        next.guided?.workCountdownEndsAt = nil
        return next
    }

    /// Moves to a slot. A running rest keeps counting; a running work timer stops.
    static func goTo(_ draft: LogDraft, slotIndex: Int) -> LogDraft {
        var next = start(draft)
        guard !next.slots.isEmpty else { return next }
        next.guided?.slotIndex = min(max(slotIndex, 0), next.slots.count - 1)
        next.guided?.workEndsAt = nil
        next.guided?.workCountdownEndsAt = nil
        return next
    }

    /// Ends rest or completes a timed set when its time is up.
    static func tick(_ draft: LogDraft, methodology: TrainingMethodology, now: Date) -> (LogDraft, GuidedEvent) {
        guard let progress = draft.guided else { return (draft, .none) }
        let nowSeconds = now.timeIntervalSince1970
        if progress.phase == .rest, let endsAt = progress.restEndsAt, endsAt <= nowSeconds {
            return (skipRest(draft), .restEnded)
        }
        if let countdownEnds = progress.workCountdownEndsAt, countdownEnds <= nowSeconds {
            var started = skipWorkCountdown(draft, now: Date(timeIntervalSince1970: countdownEnds))
            if let workEndsAt = started.guided?.workEndsAt, workEndsAt <= nowSeconds {
                return (completeSet(started, methodology: methodology, now: now), .workEnded)
            }
            return (started, .countdownEnded)
        }
        if let workEndsAt = progress.workEndsAt, workEndsAt <= nowSeconds {
            return (completeSet(draft, methodology: methodology, now: now), .workEnded)
        }
        return (draft, .none)
    }

    /// Whole seconds left until `endsAt`, never negative.
    static func remainingSeconds(until endsAt: Double?, now: Date) -> Int {
        guard let endsAt else { return 0 }
        return max(0, Int((endsAt - now.timeIntervalSince1970).rounded(.up)))
    }

    private static func markDone(
        _ draft: LogDraft,
        slotIndex: Int,
        setIndex: Int,
        methodology: TrainingMethodology,
        now: Date
    ) -> LogDraft {
        var next = draft
        next.slots[slotIndex].sets[setIndex].isCompleted = true
        next.guided?.workEndsAt = nil
        next.guided?.workCountdownEndsAt = nil

        if isFinished(next) {
            next.guided?.slotIndex = slotIndex
            next.guided?.phase = .finished
            next.guided?.restEndsAt = nil
            next.guided?.restTotalSeconds = nil
            return next
        }

        let rest = restSeconds(for: next.slots[slotIndex], methodology: methodology, progress: progress(next))
        let focus = isSlotDone(next.slots[slotIndex])
            ? nextOpenSlot(in: next.slots, from: slotIndex) ?? slotIndex
            : slotIndex
        next.guided?.slotIndex = focus
        if rest > 0 {
            next.guided?.phase = .rest
            next.guided?.restEndsAt = now.timeIntervalSince1970 + Double(rest)
            next.guided?.restTotalSeconds = rest
        } else {
            next.guided?.phase = .work
            next.guided?.restEndsAt = nil
            next.guided?.restTotalSeconds = nil
        }
        return next
    }

    /// First slot with an open set, searching forward from `index` and then wrapping.
    private static func nextOpenSlot(in slots: [SlotLogDraft], from index: Int) -> Int? {
        guard !slots.isEmpty else { return nil }
        let order = Array(index..<slots.count) + Array(0..<min(index, slots.count))
        return order.first { !isSlotDone(slots[$0]) }
    }
}
