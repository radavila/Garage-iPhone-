import SwiftData
import XCTest
@testable import Garage

@MainActor
final class AdaptationEngineTests: XCTestCase {
    private var container: ModelContainer!
    private var movements: [Movement] = []
    private var substitutions: [MovementSubstitution] = []

    override func setUpWithError() throws {
        container = try GarageModelContainer.make(inMemory: true)
        movements = try container.mainContext.fetch(FetchDescriptor<Movement>())
        substitutions = try container.mainContext.fetch(FetchDescriptor<MovementSubstitution>())
    }

    override func tearDown() {
        container = nil
        movements = []
        substitutions = []
    }

    func testSeedCatalogMatchesAndroidCounts() throws {
        XCTAssertEqual(try container.mainContext.fetch(FetchDescriptor<EquipmentCatalogItem>()).count, 24)
        XCTAssertEqual(movements.count, 41)
        XCTAssertEqual(substitutions.count, 40)
        XCTAssertEqual(MovementPattern.allCases.count, 6)
    }

    func testHotelGymAdaptsRowAndNeverDropsSlots() {
        let slots = [
            slot(1, "goblet_squat", "Goblet squat", .squat, "4×8"),
            slot(2, "kettlebell_swing", "Kettlebell swing", .hinge, "4×12"),
            slot(3, "push_up", "Push-up", .press, "3×12"),
            slot(4, "row", "Row", .monostructural, "500 m"),
            slot(5, "v_up", "V-up", .core, "3×15"),
        ]
        let adapted = render(slots, template: .hotelGym)

        XCTAssertEqual(adapted.count, 5)
        let row = try? XCTUnwrap(adapted.first { $0.originalMovementKey == "row" })
        XCTAssertEqual(row?.wasAdapted, true)
        XCTAssertEqual(row?.renderedMovementKey, "run")
        XCTAssertEqual(row?.adaptedLabel, "Adapted · was Row")
        XCTAssertFalse(adapted.contains { $0.renderedMovementName.isEmpty })
    }

    func testHomeGarageKeepsEquippedMovements() {
        let slots = [
            slot(1, "row", "Row", .monostructural, "500 m"),
            slot(2, "goblet_squat", "Goblet squat", .squat, "4×8"),
        ]
        let adapted = render(slots, template: .fullGarageGym)

        XCTAssertEqual(adapted.map(\.renderedMovementKey), ["row", "goblet_squat"])
        XCTAssertTrue(adapted.allSatisfy { !$0.wasAdapted })
    }

    func testBodyweightGymKeepsEverySlotInItsPattern() {
        let slots = [
            slot(1, "back_squat", "Back squat", .squat, "5×5"),
            slot(2, "deadlift", "Deadlift", .hinge, "5×3"),
            slot(3, "bench_press", "Bench press", .press, "5×5"),
            slot(4, "barbell_row", "Barbell row", .pull, "4×8"),
            slot(5, "ski", "Ski erg", .monostructural, "500 m"),
            slot(6, "ghd_sit_up", "GHD sit-up", .core, "3×15"),
        ]
        let adapted = render(slots, template: .bodyweightOnly)
        let byKey = Dictionary(uniqueKeysWithValues: movements.map { ($0.key, $0) })

        XCTAssertEqual(adapted.map(\.position), [1, 2, 3, 4, 5, 6])
        for (original, result) in zip(slots, adapted) {
            XCTAssertTrue(result.wasAdapted, "\(original.movementKey) should adapt in a bodyweight gym")
            XCTAssertEqual(byKey[result.renderedMovementKey]?.pattern, original.pattern)
        }
    }

    private func render(_ slots: [WorkoutSlot], template: GymTemplateKey) -> [AdaptedSlot] {
        AdaptationEngine.render(
            slots: slots,
            inventory: Set(template.equipmentKeys),
            movements: movements,
            substitutions: substitutions
        )
    }

    private func slot(
        _ position: Int,
        _ key: String,
        _ name: String,
        _ pattern: MovementPattern,
        _ prescription: String
    ) -> WorkoutSlot {
        WorkoutSlot(
            position: position,
            movementKey: key,
            movementName: name,
            pattern: pattern,
            prescription: prescription
        )
    }
}
