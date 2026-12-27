import Foundation
import SwiftData

enum GarageModelContainer {
    /// Builds the app store. When iCloud sync is enabled (and not in-memory),
    /// SwiftData mirrors the private CloudKit database for gyms, settings,
    /// workouts, and session results. HealthKit data is never stored here.
    /// `skipOnboarding` defaults to true for in-memory stores (previews and tests get sample
    /// gyms and a week) and for `-GarageSkipOnboarding` screenshot runs.
    static func make(inMemory: Bool = false, skipOnboarding: Bool? = nil) throws -> ModelContainer {
        let skip = skipOnboarding ?? (inMemory || ScreenshotLaunch.skipOnboarding)
        let schema = Schema([
            EquipmentCatalogItem.self,
            Movement.self,
            UserSettings.self,
            Workout.self,
            WorkoutSlot.self,
            SessionResult.self,
            SlotResult.self,
            SetResult.self,
            Gym.self,
            GymEquipment.self,
            MovementSubstitution.self,
        ])

        let useCloudKit = !inMemory && CloudSyncPreferences.isEnabled
        let cloudKitDatabase: ModelConfiguration.CloudKitDatabase = useCloudKit
            ? .private(CloudSyncPreferences.containerIdentifier)
            : .none

        let configuration = ModelConfiguration(
            "Garage",
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: cloudKitDatabase
        )

        do {
            let container = try ModelContainer(for: schema, configurations: [configuration])
            let context = ModelContext(container)
            try SeedData.seedIfNeeded(context: context, skipOnboarding: skip)
            // Relaunch already applied the preferred configuration.
            CloudSyncPreferences.pendingRestart = false
            return container
        } catch {
            // If CloudKit setup fails (missing capability / simulator quirks), fall back to local-only
            // so offline training never bricks launch.
            if useCloudKit {
                CloudSyncPreferences.lastErrorMessage =
                    "iCloud sync could not start (\(error.localizedDescription)). Using on-device storage."
                CloudSyncPreferences.pendingRestart = false
                let local = ModelConfiguration(
                    "Garage",
                    schema: schema,
                    isStoredInMemoryOnly: false,
                    cloudKitDatabase: .none
                )
                let container = try ModelContainer(for: schema, configurations: [local])
                let context = ModelContext(container)
                try SeedData.seedIfNeeded(context: context, skipOnboarding: skip)
                return container
            }
            throw error
        }
    }
}
