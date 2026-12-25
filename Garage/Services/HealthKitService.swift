import Foundation
import HealthKit

/// Apple Health (HealthKit) read/write boundary for Garage.
/// Cloud agents cannot compile iOS — keep call sites resilient to deny / unavailable.
@MainActor
final class HealthKitService: ObservableObject {
    static let shared = HealthKitService()

    enum Availability: Equatable {
        case unavailable
        case available
    }

    enum AuthorizationPhase: Equatable {
        case notDetermined
        case denied
        case authorized
    }

    struct RecentWorkout: Identifiable, Equatable {
        let id: UUID
        let name: String
        let activityLabel: String
        let start: Date
        let end: Date
        let durationMinutes: Int
        let sourceName: String
    }

    struct ActivitySnapshot: Equatable {
        var exerciseMinutesToday: Int?
        var activeEnergyKcalToday: Double?
        var recentWorkouts: [RecentWorkout]
    }

    @Published private(set) var availability: Availability
    @Published private(set) var writeAuthorization: AuthorizationPhase
    @Published private(set) var lastErrorMessage: String?
    @Published private(set) var activitySnapshot: ActivitySnapshot = .empty

    private let store: HKHealthStore?

    private init() {
        if HKHealthStore.isHealthDataAvailable() {
            store = HKHealthStore()
            availability = .available
            writeAuthorization = Self.currentWritePhase(store: store)
        } else {
            store = nil
            availability = .unavailable
            writeAuthorization = .denied
        }
    }

    // MARK: - Types

    private static var shareTypes: Set<HKSampleType> {
        var types: Set<HKSampleType> = [HKObjectType.workoutType()]
        if let energy = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) {
            types.insert(energy)
        }
        return types
    }

    private static var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = [HKObjectType.workoutType()]
        if let energy = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) {
            types.insert(energy)
        }
        if let exercise = HKQuantityType.quantityType(forIdentifier: .appleExerciseTime) {
            types.insert(exercise)
        }
        return types
    }

    // MARK: - Authorization

    func refreshAuthorizationStatus() {
        guard let store else {
            availability = .unavailable
            writeAuthorization = .denied
            return
        }
        availability = .available
        writeAuthorization = Self.currentWritePhase(store: store)
    }

    /// Requests write + read access. Safe to call repeatedly; HealthKit may no-op if already determined.
    func requestAuthorization() async -> Bool {
        guard let store else {
            lastErrorMessage = "Apple Health is not available on this device."
            return false
        }

        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                store.requestAuthorization(toShare: Self.shareTypes, read: Self.readTypes) { success, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if success {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: HealthKitServiceError.authorizationFailed)
                    }
                }
            }
            refreshAuthorizationStatus()
            lastErrorMessage = nil
            await refreshActivitySnapshot()
            return writeAuthorization == .authorized
        } catch {
            lastErrorMessage = error.localizedDescription
            refreshAuthorizationStatus()
            return false
        }
    }

    // MARK: - Write

    /// Saves a completed Garage session as an `HKWorkout`. Returns the HealthKit UUID string when saved.
    @discardableResult
    func saveCompletedSession(
        workoutTitle: String,
        methodology: TrainingMethodology,
        estimatedMinutes: Int,
        completedAt: Date,
        sessionResultId: String,
        existingHealthKitUUID: String?
    ) async -> String? {
        guard let store else { return nil }
        refreshAuthorizationStatus()
        guard writeAuthorization == .authorized else { return nil }
        if let existingHealthKitUUID { return existingHealthKitUUID }

        let end = completedAt
        let duration = TimeInterval(max(estimatedMinutes, 1) * 60)
        let start = end.addingTimeInterval(-duration)
        let activityType = Self.activityType(for: methodology)

        var metadata: [String: Any] = [
            HKMetadataKeyWorkoutBrandName: "Sweat Buddy",
            "GarageSessionResultId": sessionResultId,
            "GarageWorkoutTitle": workoutTitle,
            "GarageMethodologyKey": methodology.rawValue,
        ]
        metadata[HKMetadataKeyExternalUUID] = sessionResultId

        // Retrospective save: session already finished in Garage before Health write.
        let hkWorkout = HKWorkout(
            activityType: activityType,
            start: start,
            end: end,
            duration: duration,
            totalEnergyBurned: nil,
            totalDistance: nil,
            device: .local(),
            metadata: metadata
        )

        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                store.save(hkWorkout) { success, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if success {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: HealthKitServiceError.saveFailed)
                    }
                }
            }
            lastErrorMessage = nil
            await refreshActivitySnapshot()
            return hkWorkout.uuid.uuidString
        } catch {
            lastErrorMessage = error.localizedDescription
            return nil
        }
    }

    // MARK: - Read

    func refreshActivitySnapshot(limit: Int = 8) async {
        guard let store, availability == .available else {
            activitySnapshot = .empty
            return
        }

        async let workouts = fetchRecentWorkouts(store: store, limit: limit)
        async let exercise = fetchTodaySum(
            store: store,
            identifier: .appleExerciseTime,
            unit: .minute()
        )
        async let energy = fetchTodaySum(
            store: store,
            identifier: .activeEnergyBurned,
            unit: .kilocalorie()
        )

        let (recent, exerciseMinutes, energyKcal) = await (workouts, exercise, energy)
        activitySnapshot = ActivitySnapshot(
            exerciseMinutesToday: exerciseMinutes.map { Int($0.rounded()) },
            activeEnergyKcalToday: energyKcal,
            recentWorkouts: recent
        )
    }

    // MARK: - Private helpers

    private static func currentWritePhase(store: HKHealthStore?) -> AuthorizationPhase {
        guard let store else { return .denied }
        switch store.authorizationStatus(for: HKObjectType.workoutType()) {
        case .notDetermined:
            return .notDetermined
        case .sharingDenied:
            return .denied
        case .sharingAuthorized:
            return .authorized
        @unknown default:
            return .notDetermined
        }
    }

    private static func activityType(for methodology: TrainingMethodology) -> HKWorkoutActivityType {
        switch methodology {
        case .strength, .hypertrophy, .power:
            return .traditionalStrengthTraining
        case .generalConditioning:
            return .functionalStrengthTraining
        case .endurance:
            return .mixedCardio
        case .hiitFatLoss:
            return .highIntensityIntervalTraining
        }
    }

    private static func activityLabel(for type: HKWorkoutActivityType) -> String {
        switch type {
        case .traditionalStrengthTraining: return "Strength"
        case .functionalStrengthTraining: return "Functional strength"
        case .highIntensityIntervalTraining: return "HIIT"
        case .mixedCardio: return "Cardio"
        case .running: return "Run"
        case .cycling: return "Bike"
        case .rowing: return "Row"
        default: return "Workout"
        }
    }

    private static func displayName(for type: HKWorkoutActivityType) -> String {
        switch type {
        case .traditionalStrengthTraining: return "Strength training"
        case .functionalStrengthTraining: return "Functional strength"
        case .highIntensityIntervalTraining: return "Interval training"
        case .mixedCardio: return "Mixed cardio"
        default: return "Workout"
        }
    }

    private func fetchRecentWorkouts(store: HKHealthStore, limit: Int) async -> [RecentWorkout] {
        let end = Date()
        let start = Calendar.current.date(byAdding: .day, value: -14, to: end) ?? end.addingTimeInterval(-14 * 86400)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: HKObjectType.workoutType(),
                predicate: predicate,
                limit: limit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]
            ) { _, samples, _ in
                let workouts = (samples as? [HKWorkout] ?? []).map { workout -> RecentWorkout in
                    let minutes = Int((workout.duration / 60.0).rounded())
                    let title = (workout.metadata?["GarageWorkoutTitle"] as? String)
                        ?? Self.displayName(for: workout.workoutActivityType)
                    return RecentWorkout(
                        id: workout.uuid,
                        name: title,
                        activityLabel: Self.activityLabel(for: workout.workoutActivityType),
                        start: workout.startDate,
                        end: workout.endDate,
                        durationMinutes: max(minutes, 1),
                        sourceName: workout.sourceRevision.source.name
                    )
                }
                continuation.resume(returning: workouts)
            }
            store.execute(query)
        }
    }

    private func fetchTodaySum(
        store: HKHealthStore,
        identifier: HKQuantityTypeIdentifier,
        unit: HKUnit
    ) async -> Double? {
        guard let quantityType = HKQuantityType.quantityType(forIdentifier: identifier) else {
            return nil
        }
        let start = Calendar.current.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate)

        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: quantityType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, statistics, _ in
                let value = statistics?.sumQuantity()?.doubleValue(for: unit)
                continuation.resume(returning: value)
            }
            store.execute(query)
        }
    }
}

extension HealthKitService.ActivitySnapshot {
    static let empty = HealthKitService.ActivitySnapshot(
        exerciseMinutesToday: nil,
        activeEnergyKcalToday: nil,
        recentWorkouts: []
    )
}

private enum HealthKitServiceError: LocalizedError {
    case authorizationFailed
    case saveFailed

    var errorDescription: String? {
        switch self {
        case .authorizationFailed:
            return "Apple Health did not grant access."
        case .saveFailed:
            return "Could not save the workout to Apple Health."
        }
    }
}
