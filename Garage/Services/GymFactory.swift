import Foundation
import SwiftData

/// Creates gyms from templates and resolves the active gym for adaptation / logging.
enum GymFactory {
    static func makeGym(
        name: String,
        template: GymTemplateKey,
        isDefault: Bool = false
    ) -> Gym {
        let gym = Gym(
            name: name,
            templateKey: template.rawValue,
            isDefault: isDefault
        )
        applyTemplate(template, to: gym)
        return gym
    }

    static func applyTemplate(
        _ template: GymTemplateKey,
        to gym: Gym,
        context: ModelContext? = nil
    ) {
        if let context {
            for row in gym.equipment {
                context.delete(row)
            }
        }
        gym.equipment.removeAll()
        for key in template.equipmentKeys {
            let row = GymEquipment(equipmentKey: key, quantity: 1, enabled: true)
            row.ensureDefaultAttributesIfNeeded()
            row.gym = gym
            gym.equipment.append(row)
            context?.insert(row)
        }
        gym.templateKey = template.rawValue
        gym.updatedAt = .now
    }

    /// Ensures every catalog key has a gym_equipment row so inventory can be toggled item-by-item.
    static func ensureFullCatalogCoverage(
        gym: Gym,
        catalogKeys: [String],
        context: ModelContext
    ) {
        let existing = Set(gym.equipment.map(\.equipmentKey))
        for key in catalogKeys where !existing.contains(key) {
            let row = GymEquipment(equipmentKey: key, quantity: 1, enabled: false)
            row.gym = gym
            gym.equipment.append(row)
            context.insert(row)
        }
        for row in gym.equipment where row.enabled {
            row.ensureDefaultAttributesIfNeeded()
        }
        gym.updatedAt = .now
    }

    static func activeGym(context: ModelContext) throws -> Gym? {
        let settings = try fetchSettings(context: context)
        let gyms = try context.fetch(FetchDescriptor<Gym>())

        if let activeId = settings.activeGymId,
           let match = gyms.first(where: { $0.id == activeId }) {
            return match
        }
        if let defaultGym = gyms.first(where: \.isDefault) {
            settings.activeGymId = defaultGym.id
            return defaultGym
        }
        return gyms.first
    }

    static func setActiveGym(_ gym: Gym, context: ModelContext) throws {
        let settings = try fetchSettings(context: context)
        settings.activeGymId = gym.id
        settings.updatedAt = .now
        try context.save()
    }

    static func setDefaultGym(_ gym: Gym, context: ModelContext) throws {
        let gyms = try context.fetch(FetchDescriptor<Gym>())
        for item in gyms {
            item.isDefault = (item.id == gym.id)
            item.updatedAt = .now
        }
        let settings = try fetchSettings(context: context)
        if settings.activeGymId == nil {
            settings.activeGymId = gym.id
        }
        try context.save()
    }

    static func deleteGym(_ gym: Gym, context: ModelContext) throws {
        let settings = try fetchSettings(context: context)
        let wasActive = settings.activeGymId == gym.id
        let wasDefault = gym.isDefault
        context.delete(gym)
        try context.save()

        let remaining = try context.fetch(FetchDescriptor<Gym>())
        if wasDefault, let next = remaining.first {
            next.isDefault = true
            next.updatedAt = .now
        }
        if wasActive {
            settings.activeGymId = remaining.first(where: \.isDefault)?.id ?? remaining.first?.id
            settings.updatedAt = .now
        }
        try context.save()
    }

    static func insertNewGym(
        name: String,
        template: GymTemplateKey,
        context: ModelContext
    ) throws -> Gym {
        let existing = try context.fetch(FetchDescriptor<Gym>())
        let makeDefault = existing.isEmpty
        let gym = makeGym(name: name, template: template, isDefault: makeDefault)
        for row in gym.equipment {
            context.insert(row)
        }
        context.insert(gym)
        if makeDefault {
            let settings = try fetchSettings(context: context)
            settings.activeGymId = gym.id
        }
        try context.save()
        return gym
    }

    private static func fetchSettings(context: ModelContext) throws -> UserSettings {
        let descriptor = FetchDescriptor<UserSettings>(
            predicate: #Predicate { $0.id == "default" }
        )
        if let existing = try context.fetch(descriptor).first {
            return existing
        }
        let created = UserSettings()
        context.insert(created)
        return created
    }
}
