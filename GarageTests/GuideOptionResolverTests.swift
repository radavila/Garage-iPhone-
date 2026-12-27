import XCTest
@testable import Garage

/// Same table as `MovementGuideParityTest.kt`.
final class GuideOptionResolverTests: XCTestCase {
    private let movements = Dictionary(uniqueKeysWithValues: SeedData.movements.map {
        ($0.key, GuideMovementInfo(key: $0.key, name: $0.name, pattern: $0.pattern, requiredEquipmentKeys: $0.equipment))
    })
    private let homeGarage = Set(GymTemplateKey.fullGarageGym.equipmentKeys)
    private let hotel = Set(GymTemplateKey.hotelGym.equipmentKeys)

    func testAvailabilityLabelsHomeGarageVersusHotel() throws {
        let table: [(guide: String, section: String, title: String, home: String, hotel: String)] = [
            ("back_squat", "easier", "Goblet squat", "Available here", "Available here"),
            ("back_squat", "easier", "Box squat", "Available here", "Needs: Barbell, Plates, Squat / power rack, Plyo box"),
            ("pull_up", "easier", "Banded pull-up", "Available here", "Available here"),
            ("ring_dip", "easier", "Banded ring dip", "Available here", "Needs: Gymnastic rings"),
            ("row", "harder", "Ski erg", "Needs: Ski erg", "Needs: Ski erg"),
            ("ghd_sit_up", "harder", "GHD sit-up holding a medicine ball at the chest", "Needs: GHD, Medicine ball", "Needs: GHD"),
        ]
        for row in table {
            let guide = try XCTUnwrap(MovementGuideCatalog.shared.guide(for: row.guide))
            let options = row.section == "easier" ? guide.easier : guide.harder
            let atHome = GuideOptionResolver.resolve(options, movements: movements, inventory: homeGarage)
            let atHotel = GuideOptionResolver.resolve(options, movements: movements, inventory: hotel)
            let home = try XCTUnwrap(atHome.first { $0.title == row.title }, "\(row.guide) \(row.title)")
            let away = try XCTUnwrap(atHotel.first { $0.title == row.title }, "\(row.guide) \(row.title)")
            XCTAssertEqual(home.availabilityLabel(), row.home, "\(row.guide) home")
            XCTAssertEqual(away.availabilityLabel(), row.hotel, "\(row.guide) hotel")
        }
    }

    func testUnknownMovementKeyIsSkipped() {
        let resolved = GuideOptionResolver.resolve(
            [MovementGuideOption(movementKey: "not_a_movement"), MovementGuideOption(movementKey: "air_squat")],
            movements: movements,
            inventory: []
        )
        XCTAssertEqual(resolved.map(\.title), ["Air squat"])
        XCTAssertEqual(resolved.first?.availabilityLabel(), "Needs: Floor space")
    }

    func testAdaptationExplanationNamesPatternAndMissingEquipment() {
        let table: [(rendered: String, pattern: MovementPattern, original: [String], gym: Set<String>, notes: String?, expected: String)] = [
            ("Goblet squat", .squat, ["barbell", "plates", "rack"], hotel, "No barbell/rack → goblet",
             "Goblet squat keeps the squat pattern. This gym has no barbell, plates, or squat / power rack."),
            ("Push-up", .press, ["rings"], hotel, "No rings → push-up",
             "Push-up keeps the press pattern. This gym has no gymnastic rings."),
            ("V-up", .core, ["ghd"], homeGarage, "No GHD → V-up",
             "V-up keeps the core pattern. This gym has no GHD."),
            ("Run", .monostructural, ["rower"], ["floor_space", "rower"], "Cardio fallback",
             "Run keeps the monostructural pattern. Cardio fallback."),
            ("Run", .monostructural, [], [], nil,
             "Run keeps the monostructural pattern."),
        ]
        for row in table {
            XCTAssertEqual(
                AdaptationExplanation.sentence(
                    renderedName: row.rendered,
                    pattern: row.pattern,
                    originalRequiredEquipment: row.original,
                    inventory: row.gym,
                    substitutionNotes: row.notes
                ),
                row.expected
            )
        }
    }

    func testFirstCueFeedsTheWatch() {
        XCTAssertEqual(
            MovementGuideCatalog.shared.firstCue(for: "back_squat"),
            "Set the bar on the upper back, grip tight, and brace your trunk before each rep."
        )
        XCTAssertNil(MovementGuideCatalog.shared.firstCue(for: "not_a_movement"))
    }

    func testWatchSlotPayloadDecodesWithoutCue() throws {
        let json = #"{"id":"1-row","position":1,"movementName":"Row","prescription":"500 m","pattern":"monostructural"}"#
        let slot = try JSONDecoder().decode(WatchSlotPayload.self, from: Data(json.utf8))
        XCTAssertNil(slot.cue)
    }
}
