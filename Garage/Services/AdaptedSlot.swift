import Foundation

/// One workout slot after gym adaptation. Slots are never omitted.
struct AdaptedSlot: Identifiable, Equatable {
    var id: String { "\(position)-\(originalMovementKey)-\(renderedMovementKey)" }

    let position: Int
    let prescription: String

    let originalMovementKey: String
    let originalMovementName: String

    let renderedMovementKey: String
    let renderedMovementName: String
    let pattern: String

    var wasAdapted: Bool {
        originalMovementKey != renderedMovementKey
    }

    /// UI mark for substituted slots, e.g. “Adapted · was Rope climb”.
    var adaptedLabel: String? {
        guard wasAdapted else { return nil }
        return "Adapted · was \(originalMovementName)"
    }
}
