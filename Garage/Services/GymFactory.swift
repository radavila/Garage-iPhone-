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

    static func applyTemplate(_ template: GymTemplateKey, to gym: Gym) {
        // Replace inventory with template keys (Phase 4b can toggle item-by-item).
        gym.equipment.removeAll()
        for key in template.equipmentKeys {
            let row = GymEquipment(equipmentKey: key, quantity: 1, enabled: true)
            row.gym = gym
            gym.equipment.append(row)
        }
        gym.templateKey = template.rawValue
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
