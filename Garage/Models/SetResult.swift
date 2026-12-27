import Foundation
import SwiftData

/// One logged set under a `SlotResult`. Every attribute is optional or defaulted for CloudKit mirroring.
@Model
final class SetResult {
    var id: String = UUID().uuidString
    var index: Int = 0
    /// `reps` / `time` / `distance` (see `SetKind`).
    var kind: String = SetKind.reps.rawValue
    var reps: Int? = nil
    var loadValue: Double? = nil
    /// `lb` / `kg`.
    var loadUnit: String = WeightUnit.lb.rawValue
    var durationSeconds: Int? = nil
    var distanceMeters: Double? = nil
    /// Canonical effort as RPE (6–10 in half steps). Reps in reserve is shown as `10 - rpe`.
    var rpe: Double? = nil
    var isCompleted: Bool = true

    var slotResult: SlotResult?

    init(
        id: String = UUID().uuidString,
        index: Int,
        kind: SetKind = .reps,
        reps: Int? = nil,
        loadValue: Double? = nil,
        loadUnit: String = WeightUnit.lb.rawValue,
        durationSeconds: Int? = nil,
        distanceMeters: Double? = nil,
        rpe: Double? = nil,
        isCompleted: Bool = true
    ) {
        self.id = id
        self.index = index
        self.kind = kind.rawValue
        self.reps = reps
        self.loadValue = loadValue
        self.loadUnit = loadUnit
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.rpe = rpe
        self.isCompleted = isCompleted
    }

    convenience init(entry: SetEntry, index: Int) {
        self.init(
            id: entry.id,
            index: index,
            kind: entry.kind,
            reps: entry.reps,
            loadValue: entry.loadValue,
            loadUnit: entry.loadUnit,
            durationSeconds: entry.durationSeconds,
            distanceMeters: entry.distanceMeters,
            rpe: entry.rpe,
            isCompleted: entry.isCompleted
        )
    }

    var entry: SetEntry {
        SetEntry(
            id: id,
            kind: SetKind(rawValue: kind) ?? .reps,
            reps: reps,
            loadValue: loadValue,
            loadUnit: loadUnit,
            durationSeconds: durationSeconds,
            distanceMeters: distanceMeters,
            rpe: rpe,
            isCompleted: isCompleted
        )
    }
}
