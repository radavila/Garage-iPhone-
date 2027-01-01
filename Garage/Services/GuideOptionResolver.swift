import Foundation

/// Catalog facts the guide needs about a movement, independent of SwiftData.
struct GuideMovementInfo: Equatable {
    var key: String
    var name: String
    var pattern: MovementPattern
    var requiredEquipmentKeys: [String]

    init(key: String, name: String, pattern: MovementPattern, requiredEquipmentKeys: [String]) {
        self.key = key
        self.name = name
        self.pattern = pattern
        self.requiredEquipmentKeys = requiredEquipmentKeys
    }

    init(movement: Movement) {
        self.init(
            key: movement.key,
            name: movement.name,
            pattern: movement.movementPattern,
            requiredEquipmentKeys: movement.requiredEquipmentKeys
        )
    }
}

/// An easier or harder option checked against the active gym. Information only; it never swaps a slot.
struct ResolvedGuideOption: Equatable, Identifiable {
    var title: String
    var movementKey: String?
    var needs: [String]
    var missing: [String]

    var id: String { movementKey ?? title }

    var isAvailable: Bool { missing.isEmpty }

    func availabilityLabel(equipmentName: (String) -> String = SeedData.equipmentName(for:)) -> String {
        if isAvailable { return "Available here" }
        return "Needs: " + missing.map(equipmentName).joined(separator: ", ")
    }
}

enum GuideOptionResolver {
    static func resolve(
        _ option: MovementGuideOption,
        movements: [String: GuideMovementInfo],
        inventory: Set<String>
    ) -> ResolvedGuideOption? {
        if let key = option.movementKey {
            guard let movement = movements[key] else { return nil }
            return ResolvedGuideOption(
                title: movement.name,
                movementKey: key,
                needs: movement.requiredEquipmentKeys,
                missing: movement.requiredEquipmentKeys.filter { !inventory.contains($0) }
            )
        }
        guard let text = option.text, !text.isEmpty else { return nil }
        let needs = option.needs ?? []
        return ResolvedGuideOption(
            title: text,
            movementKey: nil,
            needs: needs,
            missing: needs.filter { !inventory.contains($0) }
        )
    }

    static func resolve(
        _ options: [MovementGuideOption],
        movements: [String: GuideMovementInfo],
        inventory: Set<String>
    ) -> [ResolvedGuideOption] {
        options.compactMap { resolve($0, movements: movements, inventory: inventory) }
    }
}

/// Plain-language reason for an Adapted swap, built from the pattern and the gym's missing equipment.
enum AdaptationExplanation {
    static func sentence(
        renderedName: String,
        pattern: MovementPattern,
        originalRequiredEquipment: [String],
        inventory: Set<String>,
        substitutionNotes: String? = nil,
        equipmentName: (String) -> String = SeedData.equipmentName(for:)
    ) -> String {
        let first = "\(renderedName) keeps the \(pattern.rawValue) pattern."
        let missing = originalRequiredEquipment
            .filter { !inventory.contains($0) }
            .map { lowercasedName(equipmentName($0)) }
        if !missing.isEmpty {
            return "\(first) This gym has no \(joinedWithOr(missing))."
        }
        if let notes = substitutionNotes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
            return "\(first) \(notes)."
        }
        return first
    }

    /// Explanation for an adapted Today slot, or nil when the planned movement is kept.
    static func note(
        for slot: AdaptedSlot,
        movements: [Movement],
        substitutions: [MovementSubstitution],
        inventory: Set<String>
    ) -> String? {
        guard slot.wasAdapted else { return nil }
        if slot.reason == .takenThisSession {
            return "\(slot.renderedMovementName) keeps the \(slot.pattern) pattern. Taken this session: \(SessionOverlay.takenPhrase(slot.takenEquipmentKeys))."
        }
        if slot.reason == .limitationFlags {
            return "\(slot.renderedMovementName) keeps the \(slot.pattern) pattern. Your flags asked to train around this movement. Slots are never dropped."
        }
        let original = movements.first { $0.key == slot.originalMovementKey }
        let notes = substitutions
            .filter { $0.fromMovementKey == slot.originalMovementKey && $0.toMovementKey == slot.renderedMovementKey }
            .min { $0.priority < $1.priority }?
            .notes
        return sentence(
            renderedName: slot.renderedMovementName,
            pattern: MovementPattern(rawValue: slot.pattern) ?? .core,
            originalRequiredEquipment: original?.requiredEquipmentKeys ?? [],
            inventory: inventory,
            substitutionNotes: notes
        )
    }

    static func joinedWithOr(_ items: [String]) -> String {
        switch items.count {
        case 0: return ""
        case 1: return items[0]
        case 2: return "\(items[0]) or \(items[1])"
        default: return items.dropLast().joined(separator: ", ") + ", or " + items[items.count - 1]
        }
    }

    /// Keeps acronyms such as "GHD" intact.
    private static func lowercasedName(_ name: String) -> String {
        name == name.uppercased() ? name : name.lowercased()
    }
}
