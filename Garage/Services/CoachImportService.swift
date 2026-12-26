import Foundation
import SwiftData

/// Parses portable coach JSON and merges into local SwiftData.
/// Default policy never wipes the store — only inserts, or optionally replaces conflicts.
enum CoachImportService {
    enum ConflictPolicy: String, CaseIterable, Identifiable {
        case skipExisting
        case replaceExisting

        var id: String { rawValue }

        var label: String {
            switch self {
            case .skipExisting: return "Skip conflicts"
            case .replaceExisting: return "Replace conflicts"
            }
        }

        var detail: String {
            switch self {
            case .skipExisting:
                return "Keep your local workout/gym when it already exists. Only add new items."
            case .replaceExisting:
                return "Overwrite matching local workouts (same id or day) and gyms (same id or name). Completed sessions can be replaced too."
            }
        }
    }

    enum ParseError: LocalizedError {
        case empty
        case invalidEncoding
        case invalidJSON(String)
        case unsupportedFormat(String)
        case unsupportedVersion(Int)

        var errorDescription: String? {
            switch self {
            case .empty:
                return "Paste or choose a Sweat Buddy coach import JSON file."
            case .invalidEncoding:
                return "Could not read the file as UTF-8 text."
            case .invalidJSON(let detail):
                return "Invalid JSON: \(detail)"
            case .unsupportedFormat(let format):
                return "Unsupported format “\(format)”. Expected \(CoachImportDocument.expectedFormat)."
            case .unsupportedVersion(let version):
                return "Unsupported version \(version). This build reads version \(CoachImportDocument.supportedVersion)."
            }
        }
    }

    struct PreviewItem: Identifiable, Equatable {
        enum Kind: String { case workout, gym }
        enum Outcome: String {
            case willInsert
            case willSkip
            case willReplace
            case warning
        }

        let id: String
        let kind: Kind
        let title: String
        let detail: String
        let outcome: Outcome
    }

    struct Preview: Equatable {
        var document: CoachImportDocument
        var items: [PreviewItem]
        var warnings: [String]
        var insertWorkoutCount: Int
        var replaceWorkoutCount: Int
        var skipWorkoutCount: Int
        var insertGymCount: Int
        var replaceGymCount: Int
        var skipGymCount: Int
    }

    struct ApplyResult: Equatable {
        var insertedWorkouts: Int
        var replacedWorkouts: Int
        var skippedWorkouts: Int
        var insertedGyms: Int
        var replacedGyms: Int
        var skippedGyms: Int
        var warnings: [String]
    }

    // MARK: - Parse

    static func parse(jsonString: String) throws -> CoachImportDocument {
        let trimmed = jsonString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ParseError.empty }
        guard let data = trimmed.data(using: .utf8) else { throw ParseError.invalidEncoding }
        return try parse(data: data)
    }

    static func parse(data: Data) throws -> CoachImportDocument {
        guard !data.isEmpty else { throw ParseError.empty }
        let decoder = makeDecoder()
        let document: CoachImportDocument
        do {
            document = try decoder.decode(CoachImportDocument.self, from: data)
        } catch {
            throw ParseError.invalidJSON(error.localizedDescription)
        }
        guard document.format == CoachImportDocument.expectedFormat else {
            throw ParseError.unsupportedFormat(document.format)
        }
        guard document.version == CoachImportDocument.supportedVersion else {
            throw ParseError.unsupportedVersion(document.version)
        }
        return document
    }

    // MARK: - Preview

    static func preview(
        document: CoachImportDocument,
        policy: ConflictPolicy,
        context: ModelContext
    ) throws -> Preview {
        let movements = try context.fetch(FetchDescriptor<Movement>())
        let movementKeys = Set(movements.map(\.key))
        let existingWorkouts = try context.fetch(FetchDescriptor<Workout>())
        let existingGyms = try context.fetch(FetchDescriptor<Gym>())

        var items: [PreviewItem] = []
        var warnings: [String] = []
        var insertW = 0, replaceW = 0, skipW = 0
        var insertG = 0, replaceG = 0, skipG = 0

        for (index, workout) in document.workouts.enumerated() {
            let date = try parseDay(workout.scheduledDate)
            let match = findWorkoutConflict(workout, on: date, in: existingWorkouts)
            let unknownKeys = workout.slots
                .map(\.movementKey)
                .filter { !movementKeys.contains($0) }
            if !unknownKeys.isEmpty {
                let message = "Workout “\(workout.title)” has unknown movement keys: \(unknownKeys.joined(separator: ", ")). Names/patterns from the file will be used when possible."
                warnings.append(message)
                items.append(
                    PreviewItem(
                        id: "warn-w-\(index)",
                        kind: .workout,
                        title: workout.title,
                        detail: message,
                        outcome: .warning
                    )
                )
            }

            let dayLabel = Self.dayFormatter.string(from: date)
            if let match {
                let completedNote = match.isCompleted ? " (completed locally)" : ""
                switch policy {
                case .skipExisting:
                    skipW += 1
                    items.append(
                        PreviewItem(
                            id: "w-\(index)",
                            kind: .workout,
                            title: workout.title,
                            detail: "Skip — local session on \(dayLabel)\(completedNote)",
                            outcome: .willSkip
                        )
                    )
                case .replaceExisting:
                    replaceW += 1
                    items.append(
                        PreviewItem(
                            id: "w-\(index)",
                            kind: .workout,
                            title: workout.title,
                            detail: "Replace local session on \(dayLabel)\(completedNote)",
                            outcome: .willReplace
                        )
                    )
                }
            } else {
                insertW += 1
                items.append(
                    PreviewItem(
                        id: "w-\(index)",
                        kind: .workout,
                        title: workout.title,
                        detail: "Insert · \(dayLabel) · \(workout.slots.count) slots",
                        outcome: .willInsert
                    )
                )
            }
        }

        for (index, gym) in document.gyms.enumerated() {
            if let templateKey = gym.templateKey, GymTemplateKey(rawValue: templateKey) == nil {
                let message = "Gym “\(gym.name)” has unknown templateKey “\(templateKey)” — will use equipment list or bodyweight-only fallback."
                warnings.append(message)
                items.append(
                    PreviewItem(
                        id: "warn-g-\(index)",
                        kind: .gym,
                        title: gym.name,
                        detail: message,
                        outcome: .warning
                    )
                )
            }

            let match = findGymConflict(gym, in: existingGyms)
            if let match {
                switch policy {
                case .skipExisting:
                    skipG += 1
                    items.append(
                        PreviewItem(
                            id: "g-\(index)",
                            kind: .gym,
                            title: gym.name,
                            detail: "Skip — local gym “\(match.name)”",
                            outcome: .willSkip
                        )
                    )
                case .replaceExisting:
                    replaceG += 1
                    items.append(
                        PreviewItem(
                            id: "g-\(index)",
                            kind: .gym,
                            title: gym.name,
                            detail: "Replace local gym “\(match.name)”",
                            outcome: .willReplace
                        )
                    )
                }
            } else {
                insertG += 1
                items.append(
                    PreviewItem(
                        id: "g-\(index)",
                        kind: .gym,
                        title: gym.name,
                        detail: "Insert gym profile",
                        outcome: .willInsert
                    )
                )
            }
        }

        if document.workouts.isEmpty && document.gyms.isEmpty {
            warnings.append("Document contains no workouts or gyms.")
        }

        return Preview(
            document: document,
            items: items,
            warnings: warnings,
            insertWorkoutCount: insertW,
            replaceWorkoutCount: replaceW,
            skipWorkoutCount: skipW,
            insertGymCount: insertG,
            replaceGymCount: replaceG,
            skipGymCount: skipG
        )
    }

    // MARK: - Apply

    @discardableResult
    static func apply(
        document: CoachImportDocument,
        policy: ConflictPolicy,
        context: ModelContext
    ) throws -> ApplyResult {
        let movements = try context.fetch(FetchDescriptor<Movement>())
        let byKey = Dictionary(uniqueKeysWithValues: movements.map { ($0.key, $0) })
        var existingWorkouts = try context.fetch(FetchDescriptor<Workout>())
        var existingGyms = try context.fetch(FetchDescriptor<Gym>())

        var result = ApplyResult(
            insertedWorkouts: 0,
            replacedWorkouts: 0,
            skippedWorkouts: 0,
            insertedGyms: 0,
            replacedGyms: 0,
            skippedGyms: 0,
            warnings: []
        )

        for gym in document.gyms {
            if let match = findGymConflict(gym, in: existingGyms) {
                switch policy {
                case .skipExisting:
                    result.skippedGyms += 1
                case .replaceExisting:
                    try replaceGym(match, with: gym, context: context)
                    result.replacedGyms += 1
                    existingGyms = try context.fetch(FetchDescriptor<Gym>())
                }
            } else {
                try insertGym(gym, context: context)
                result.insertedGyms += 1
                existingGyms = try context.fetch(FetchDescriptor<Gym>())
            }
        }

        for workout in document.workouts {
            let day = try parseDay(workout.scheduledDate)
            if let match = findWorkoutConflict(workout, on: day, in: existingWorkouts) {
                switch policy {
                case .skipExisting:
                    result.skippedWorkouts += 1
                case .replaceExisting:
                    context.delete(match)
                    try insertWorkout(workout, on: day, movements: byKey, context: context, warnings: &result.warnings)
                    result.replacedWorkouts += 1
                    existingWorkouts = try context.fetch(FetchDescriptor<Workout>())
                }
            } else {
                try insertWorkout(workout, on: day, movements: byKey, context: context, warnings: &result.warnings)
                result.insertedWorkouts += 1
                existingWorkouts = try context.fetch(FetchDescriptor<Workout>())
            }
        }

        try context.save()
        return result
    }

    // MARK: - Internals

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = ISO8601DateFormatter().date(from: raw) {
                return date
            }
            if let date = dayFormatter.date(from: raw) {
                return date
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unrecognized date: \(raw)"
            )
        }
        return decoder
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static func parseDay(_ raw: String) throws -> Date {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let dayPart = String(trimmed.prefix(10))
        let parts = dayPart.split(separator: "-").compactMap { Int($0) }
        if parts.count == 3 {
            var components = DateComponents()
            components.year = parts[0]
            components.month = parts[1]
            components.day = parts[2]
            if let date = Calendar.current.date(from: components) {
                return Calendar.current.startOfDay(for: date)
            }
        }
        if let date = ISO8601DateFormatter().date(from: trimmed) {
            return Calendar.current.startOfDay(for: date)
        }
        throw ParseError.invalidJSON("Bad scheduledDate “\(raw)”. Use yyyy-MM-dd.")
    }

    private static func findWorkoutConflict(
        _ incoming: CoachImportWorkout,
        on day: Date,
        in existing: [Workout]
    ) -> Workout? {
        if let id = incoming.id {
            if let byId = existing.first(where: { $0.id == id }) {
                return byId
            }
        }
        // One planned session per calendar day in v1 UI — treat same day as conflict.
        return existing.first { Calendar.current.isDate($0.scheduledDate, inSameDayAs: day) }
    }

    private static func findGymConflict(
        _ incoming: CoachImportGym,
        in existing: [Gym]
    ) -> Gym? {
        if let id = incoming.id, let byId = existing.first(where: { $0.id == id }) {
            return byId
        }
        let name = incoming.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return existing.first {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines)
                .localizedCaseInsensitiveCompare(name) == .orderedSame
        }
    }

    private static func insertWorkout(
        _ incoming: CoachImportWorkout,
        on day: Date,
        movements: [String: Movement],
        context: ModelContext,
        warnings: inout [String]
    ) throws {
        let methodologyKey = incoming.methodologyKey
            ?? TrainingMethodology.default.rawValue
        let resolvedKey = TrainingMethodology(rawValue: methodologyKey)?.rawValue
            ?? TrainingMethodology.default.rawValue
        let settings = try? WorkoutPlanWriter.fetchSettings(context: context)
        let source: MethodologySource = (settings?.methodologyKey == resolvedKey) ? .settings : .override
        let workout = Workout(
            id: incoming.id ?? UUID().uuidString,
            title: incoming.title,
            scheduledDate: day,
            estimatedMinutes: max(incoming.estimatedMinutes, 1),
            methodologyKey: resolvedKey,
            methodologySource: source.rawValue,
            fitnessLevelKey: settings?.fitnessLevelKey ?? FitnessLevel.default.rawValue
        )

        let orderedSlots = incoming.slots.enumerated().sorted { lhs, rhs in
            let lp = lhs.element.position ?? (lhs.offset + 1)
            let rp = rhs.element.position ?? (rhs.offset + 1)
            return lp < rp
        }

        for (offset, slotSpec) in orderedSlots {
            let position = slotSpec.position ?? (offset + 1)
            if let catalog = movements[slotSpec.movementKey] {
                let slot = WorkoutSlot(
                    id: slotSpec.id ?? UUID().uuidString,
                    position: position,
                    movementKey: catalog.key,
                    movementName: slotSpec.movementName?.nilIfEmpty ?? catalog.name,
                    pattern: MovementPattern(rawValue: slotSpec.pattern ?? "") ?? catalog.movementPattern,
                    prescription: slotSpec.prescription,
                    notes: slotSpec.notes ?? ""
                )
                slot.workout = workout
                workout.slots.append(slot)
                context.insert(slot)
            } else if let name = slotSpec.movementName?.nilIfEmpty {
                let pattern = MovementPattern(rawValue: slotSpec.pattern ?? "") ?? .core
                let slot = WorkoutSlot(
                    id: slotSpec.id ?? UUID().uuidString,
                    position: position,
                    movementKey: slotSpec.movementKey,
                    movementName: name,
                    pattern: pattern,
                    prescription: slotSpec.prescription,
                    notes: slotSpec.notes ?? ""
                )
                slot.workout = workout
                workout.slots.append(slot)
                context.insert(slot)
                warnings.append(
                    "Used file metadata for unknown movement “\(slotSpec.movementKey)” in “\(incoming.title)”."
                )
            } else {
                warnings.append(
                    "Skipped slot \(position) in “\(incoming.title)” — unknown movementKey “\(slotSpec.movementKey)” and no movementName."
                )
            }
        }

        context.insert(workout)
    }

    private static func insertGym(_ incoming: CoachImportGym, context: ModelContext) throws {
        let gym = try buildGym(from: incoming, context: context)
        context.insert(gym)
        for row in gym.equipment {
            context.insert(row)
        }
        if incoming.isDefault == true {
            try GymFactory.setDefaultGym(gym, context: context)
        }
    }

    private static func replaceGym(_ existing: Gym, with incoming: CoachImportGym, context: ModelContext) throws {
        // Preserve the local gym id so activeGymId / result stamps keep resolving.
        existing.name = incoming.name
        existing.updatedAt = .now
        for row in existing.equipment {
            context.delete(row)
        }
        existing.equipment.removeAll()

        if let equipment = incoming.equipment, !equipment.isEmpty {
            existing.templateKey = incoming.templateKey
            for item in equipment {
                let row = makeEquipmentRow(from: item)
                row.gym = existing
                existing.equipment.append(row)
                context.insert(row)
            }
        } else if let templateKey = incoming.templateKey,
                  let template = GymTemplateKey(rawValue: templateKey) {
            GymFactory.applyTemplate(template, to: existing, context: context)
        } else if let templateKey = incoming.templateKey {
            // Unknown template — clear inventory rather than invent branded kits.
            existing.templateKey = templateKey
        } else {
            existing.templateKey = nil
        }

        if incoming.isDefault == true {
            try GymFactory.setDefaultGym(existing, context: context)
        }
    }

    private static func buildGym(from incoming: CoachImportGym, context _: ModelContext) throws -> Gym {
        let gymId = incoming.id ?? UUID().uuidString

        if let equipment = incoming.equipment, !equipment.isEmpty {
            let gym = Gym(
                id: gymId,
                name: incoming.name,
                templateKey: incoming.templateKey,
                isDefault: false
            )
            for item in equipment {
                let row = makeEquipmentRow(from: item)
                row.gym = gym
                gym.equipment.append(row)
            }
            return gym
        }

        let template = incoming.templateKey.flatMap(GymTemplateKey.init(rawValue:))
            ?? .bodyweightOnly
        let gym = Gym(
            id: gymId,
            name: incoming.name,
            templateKey: template.rawValue,
            isDefault: false
        )
        GymFactory.applyTemplate(template, to: gym, context: nil)
        return gym
    }

    private static func makeEquipmentRow(from item: CoachImportEquipment) -> GymEquipment {
        let enabled = item.enabled ?? true
        let unit = item.attributeUnit.flatMap(EquipmentAttributeUnit.init(rawValue:))
        let values = item.attributeValues ?? []
        let row = GymEquipment(
            equipmentKey: item.equipmentKey,
            quantity: max(item.quantity ?? 1, 0),
            enabled: enabled,
            attributeUnit: unit,
            attributeValues: values
        )
        if enabled {
            row.ensureDefaultAttributesIfNeeded()
            // Prefer explicit import values when provided.
            if !values.isEmpty {
                row.attributeValues = values
            }
            if let unit {
                row.attributeUnit = unit
            }
        }
        return row
    }
}

private extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
