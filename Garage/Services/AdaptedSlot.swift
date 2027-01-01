import Foundation

/// Why a slot shows a different movement than planned.
enum AdaptationReason: String, Equatable {
    /// The active gym does not store the planned movement's equipment.
    case gymLacksEquipment
    /// The gym has it, but it is marked taken for this session only.
    case takenThisSession
    /// A paid limitation flag swapped the movement. Slots are never dropped.
    case limitationFlags
}

/// One workout slot after gym adaptation. Slots are never omitted.
struct AdaptedSlot: Identifiable, Equatable {
    var id: String { "\(position)-\(originalMovementKey)-\(renderedMovementKey)" }

    let position: Int
    var prescription: String

    let originalMovementKey: String
    let originalMovementName: String

    let renderedMovementKey: String
    let renderedMovementName: String
    let pattern: String

    /// Gym equipment marked taken this session that forced this slot's swap. Empty when not swapped by the overlay.
    var takenEquipmentKeys: [String] = []
    /// True when a limitation flag swapped this slot after gym adaptation.
    var limitationSwap: Bool = false

    var wasAdapted: Bool {
        originalMovementKey != renderedMovementKey
    }

    var reason: AdaptationReason? {
        if !takenEquipmentKeys.isEmpty { return .takenThisSession }
        if limitationSwap { return .limitationFlags }
        return wasAdapted ? .gymLacksEquipment : nil
    }

    /// UI mark for substituted slots: “Adapted · was Rope climb” (gym lacks it) or “Swapped · bench taken” (session overlay).
    var adaptedLabel: String? {
        switch reason {
        case .takenThisSession:
            return "Swapped · \(SessionOverlay.takenPhrase(takenEquipmentKeys)) taken"
        case .gymLacksEquipment, .limitationFlags:
            return "Adapted · was \(originalMovementName)"
        case nil:
            return nil
        }
    }
}
