import Foundation
import SwiftData

/// One Log card. `movementKey` is the movement Today rendered for the active gym; the plan’s original stays in
/// `plannedMovementKey`.
struct SlotLogDraft: Codable, Equatable, Identifiable {
    var id: String
    var position: Int
    var movementKey: String
    var movementName: String
    var pattern: String
    var plannedMovementKey: String
    var plannedPrescription: String
    var adaptedLabel: String?
    var loadUnit: String
    var notes: String = ""
    var sets: [SetEntry]

    var summary: String { SetSummaryFormatter.summary(sets) }
}

/// Autosaved Log state, stored as JSON in `Workout.logDraftJSON`. Guided sessions reuse the same draft.
struct LogDraft: Codable, Equatable {
    var version: Int = 1
    var scoreText: String = ""
    var slots: [SlotLogDraft]
    /// Guided session position; nil until **Start session**. Older drafts decode without it.
    var guided: GuidedProgress? = nil
    /// Conditioning timer. Older drafts decode without it.
    var conditioning: ConditioningRun? = nil

    static func decode(_ json: String?) -> LogDraft? {
        guard let json, let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(LogDraft.self, from: data)
    }

    func encoded() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

enum LogDraftBuilder {
    /// Fresh cards from the adapted render, with set rows planned from each prescription.
    static func freshSlots(
        workout: Workout,
        adapted: [AdaptedSlot],
        profile: GymInventoryProfile?,
        movements: [Movement]
    ) -> [SlotLogDraft] {
        let byKey = Dictionary(movements.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        return workout.orderedSlots.map { slot in
            let render = adapted.first { $0.position == slot.position }
            let movementKey = render?.renderedMovementKey ?? slot.movementKey
            let prescription = render?.prescription ?? slot.prescription
            let unit = defaultUnit(
                requiredEquipmentKeys: byKey[movementKey]?.requiredEquipmentKeys ?? [],
                profile: profile
            )
            return SlotLogDraft(
                id: slot.id,
                position: slot.position,
                movementKey: movementKey,
                movementName: render?.renderedMovementName ?? slot.movementName,
                pattern: render?.pattern ?? slot.pattern,
                plannedMovementKey: slot.movementKey,
                plannedPrescription: prescription,
                adaptedLabel: render?.adaptedLabel,
                loadUnit: unit.rawValue,
                sets: PrescriptionParser.plannedSets(from: prescription, defaultUnit: unit)
            )
        }
    }

    /// Keeps each saved card whose performed movement still matches the render. A card whose movement changed
    /// (Equipment taken, Busy gym, or a gym switch) restarts with the new movement’s planned sets, because sets
    /// are never moved to a different movement.
    static func reconcile(saved: LogDraft?, fresh: [SlotLogDraft]) -> LogDraft {
        guard let saved else { return LogDraft(slots: fresh) }
        let byId = Dictionary(saved.slots.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let slots = fresh.map { card in
            guard let kept = byId[card.id], kept.movementKey == card.movementKey else { return card }
            return kept
        }
        return LogDraft(version: saved.version, scoreText: saved.scoreText, slots: slots, guided: saved.guided, conditioning: saved.conditioning)
    }

    @MainActor
    static func load(workout: Workout, context: ModelContext) -> LogDraft {
        let adapted = (try? WorkoutAdaptation.renderForActiveGym(workout: workout, context: context)) ?? []
        let profile = (try? GymFactory.activeGym(context: context))?.inventoryProfile
        let movements = (try? context.fetch(FetchDescriptor<Movement>())) ?? []
        let fresh = freshSlots(workout: workout, adapted: adapted, profile: profile, movements: movements)
        return reconcile(saved: LogDraft.decode(workout.logDraftJSON), fresh: fresh)
    }

    /// Plate math inventory per barbell movement in the draft: the active gym minus this session's taken gear.
    @MainActor
    static func plateProfiles(for draft: LogDraft, workout: Workout, context: ModelContext) -> [String: GymInventoryProfile] {
        guard let gym = try? GymFactory.activeGym(context: context) else { return [:] }
        let profile = gym.inventoryProfile.excluding(workout.unavailableEquipmentKeys)
        let movements = (try? context.fetch(FetchDescriptor<Movement>())) ?? []
        let byKey = Dictionary(movements.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        var profiles: [String: GymInventoryProfile] = [:]
        for slot in draft.slots {
            if let slotProfile = PlateInventory.slotProfile(
                requiredEquipmentKeys: byKey[slot.movementKey]?.requiredEquipmentKeys ?? [],
                profile: profile
            ) {
                profiles[slot.movementKey] = slotProfile
            }
        }
        return profiles
    }

    /// After a swap, rewrites a saved draft so swapped slots lose sets logged for the old movement.
    @MainActor
    static func reconcileSavedDraft(workout: Workout, context: ModelContext) {
        guard workout.logDraftJSON != nil else { return }
        autosave(load(workout: workout, context: context), workout: workout, context: context)
    }

    @MainActor
    static func autosave(_ draft: LogDraft, workout: Workout, context: ModelContext) {
        guard !workout.isCompleted else { return }
        let json = draft.encoded()
        guard workout.logDraftJSON != json else { return }
        workout.logDraftJSON = json
        try? context.save()
    }

    /// Weight unit for a slot: the movement’s own weighted gear, then the gym’s plates or free weights, then lb.
    static func defaultUnit(requiredEquipmentKeys: [String], profile: GymInventoryProfile?) -> WeightUnit {
        guard let profile else { return .lb }
        // The bar's own unit does not decide the load unit; the plates do.
        let weighted = requiredEquipmentKeys.filter {
            $0 != EquipmentAttributeDefaults.barbellKey && EquipmentAttributeDefaults.kind(for: $0) == .weightSet
        }
        let fallbacks = ["plates", "bumper_plates", "dumbbells", "kettlebells"]
        for key in weighted + fallbacks where profile.enabledKeys.contains(key) {
            switch profile.unit(for: key) {
            case .kg: return .kg
            case .lb: return .lb
            case .inch, .cm: continue
            }
        }
        return .lb
    }

    static func completionDrafts(_ draft: LogDraft) -> [SessionCompletionService.SlotDraft] {
        draft.slots.map { slot in
            SessionCompletionService.SlotDraft(
                position: slot.position,
                movementKey: slot.movementKey,
                movementName: slot.movementName,
                pattern: slot.pattern,
                loadText: slot.summary,
                notes: slot.notes,
                plannedMovementKey: slot.plannedMovementKey,
                plannedPrescription: slot.plannedPrescription,
                sets: slot.sets
            )
        }
    }
}
