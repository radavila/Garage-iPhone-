import Foundation

/// Session-only “Equipment taken” / “Busy gym” overlay. Re-runs `AdaptationEngine` with the gym's
/// inventory minus the taken keys. Never writes to the gym and never drops a slot.
enum SessionOverlay {
    /// Busy gym preset: keep only these (when the gym has them) and mark the rest of the gym taken.
    static let quietCornerKeeps: Set<String> = ["floor_space", "dumbbells", "kettlebells", "bands", "ab_mat"]
    /// Busy gym preset: cardio machines taken.
    static let cardioKeys: Set<String> = ["rower", "bike", "ski_erg"]
    /// Floor space is the last-resort surface for every pattern, so it is never offered as taken.
    static let neverTakenKeys: Set<String> = ["floor_space"]

    enum Preset: String, CaseIterable, Identifiable {
        case quietCorner
        case cardioTaken
        case reset

        var id: String { rawValue }

        var label: String {
            switch self {
            case .quietCorner: return "Quiet corner"
            case .cardioTaken: return "Cardio taken"
            case .reset: return "Reset"
            }
        }

        var detail: String {
            switch self {
            case .quietCorner: return "Keep only floor space, dumbbells, kettlebells, bands, and mats this gym has."
            case .cardioTaken: return "Rower, bike, and ski erg are taken."
            case .reset: return "Everything in this gym is free again."
            }
        }
    }

    /// Gym equipment that can be marked taken, sorted by key.
    static func takeableKeys(gymKeys: Set<String>) -> [String] {
        gymKeys.subtracting(neverTakenKeys).sorted()
    }

    /// Taken keys for a preset, limited to what this gym stores.
    static func keys(for preset: Preset, gymKeys: Set<String>) -> [String] {
        switch preset {
        case .quietCorner:
            return normalized(gymKeys.subtracting(quietCornerKeeps), gymKeys: gymKeys)
        case .cardioTaken:
            return normalized(cardioKeys, gymKeys: gymKeys)
        case .reset:
            return []
        }
    }

    /// Unique, sorted keys that the gym stores and that may be taken.
    static func normalized(_ keys: some Sequence<String>, gymKeys: Set<String>) -> [String] {
        Set(keys).intersection(gymKeys).subtracting(neverTakenKeys).sorted()
    }

    /// Adapts slots for the gym with the overlay applied, and marks slots the overlay swapped.
    static func render(
        slots: [WorkoutSlot],
        profile: GymInventoryProfile,
        unavailable: [String],
        movements: [Movement],
        substitutions: [MovementSubstitution],
        limitations: Set<LimitationFlag> = []
    ) -> [AdaptedSlot] {
        let byKey = Dictionary(uniqueKeysWithValues: movements.map { ($0.key, $0) })
        let base = droppingPlannedGearStamps(
            AdaptationEngine.render(
                slots: slots,
                profile: profile,
                movements: movements,
                substitutions: substitutions,
                limitations: limitations
            ),
            movementsByKey: byKey
        )
        let taken = Set(unavailable).intersection(profile.enabledKeys)
        guard !taken.isEmpty else { return base }

        let overlaid = droppingPlannedGearStamps(
            AdaptationEngine.render(
                slots: slots,
                profile: profile.excluding(taken),
                movements: movements,
                substitutions: substitutions,
                limitations: limitations
            ),
            movementsByKey: byKey
        )
        let baseByPosition = Dictionary(base.map { ($0.position, $0) }, uniquingKeysWith: { first, _ in first })

        return overlaid.map { slot in
            guard let planned = baseByPosition[slot.position],
                  planned.renderedMovementKey != slot.renderedMovementKey else {
                return slot
            }
            let needed = byKey[planned.renderedMovementKey]?.requiredEquipmentKeys ?? []
            var forced = needed.filter { taken.contains($0) }
            if forced.isEmpty { forced = taken.sorted() }
            var marked = slot
            marked.takenEquipmentKeys = forced
            return marked
        }
    }

    /// A swapped-in movement without loadable gear (Air squat for Goblet squat) must not keep the planned
    /// movement's ` · 30 lb` stamp: that load belongs to gear the slot no longer uses.
    private static func droppingPlannedGearStamps(
        _ slots: [AdaptedSlot],
        movementsByKey: [String: Movement]
    ) -> [AdaptedSlot] {
        slots.map { slot in
            guard slot.wasAdapted,
                  let rendered = movementsByKey[slot.renderedMovementKey],
                  !PrescriptionTuning.canCarryStamp(requiredEquipmentKeys: rendered.requiredEquipmentKeys) else {
                return slot
            }
            var cleaned = slot
            cleaned.prescription = PrescriptionTuning.removingStamp(slot.prescription)
            return cleaned
        }
    }

    /// Equipment the Equipment taken sheet lists for one slot: what the shown movement needs plus what
    /// is already taken for it, limited to gym gear that can be taken.
    static func slotEquipmentKeys(
        for slot: AdaptedSlot,
        movements: [Movement],
        gymKeys: Set<String>
    ) -> [String] {
        let needed = movements.first { $0.key == slot.renderedMovementKey }?.requiredEquipmentKeys ?? []
        var ordered: [String] = []
        for key in slot.takenEquipmentKeys + needed where !ordered.contains(key) {
            ordered.append(key)
        }
        return ordered.filter { gymKeys.contains($0) && !neverTakenKeys.contains($0) }
    }

    /// `bench`, `barbell and plates`, `barbell, plates and rack`.
    static func takenPhrase(_ keys: [String]) -> String {
        let names = keys.map(shortName(for:))
        switch names.count {
        case 0: return "equipment"
        case 1: return names[0]
        default: return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        }
    }

    /// Lowercase equipment name for swap labels.
    static func shortName(for key: String) -> String {
        shortNames[key] ?? key.replacingOccurrences(of: "_", with: " ")
    }

    private static let shortNames: [String: String] = [
        "bumper_plates": "bumper plates",
        "rack": "rack",
        "pull_up_bar": "pull-up bar",
        "medicine_ball": "medicine ball",
        "wall_ball": "wall ball",
        "ski_erg": "ski erg",
        "climbing_rope": "rope",
        "ghd": "GHD",
        "cable_machine": "cable machine",
        "leg_press": "leg press",
        "jump_rope": "jump rope",
        "ab_mat": "ab mat",
        "floor_space": "floor space",
    ]
}
