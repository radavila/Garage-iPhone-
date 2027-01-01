import XCTest
@testable import Garage

/// Same table as Android `FormCheckParityTest`.
final class FormCheckRulesTests: XCTestCase {
    func testCueCyclesAndWraps() {
        let cues = ["Brace.", "Sit.", "Stand."]
        XCTAssertEqual(FormCheckRules.cue(at: 0, cues: cues), "Brace.")
        XCTAssertEqual(FormCheckRules.nextCueIndex(0, count: 3), 1)
        XCTAssertEqual(FormCheckRules.nextCueIndex(1, count: 3), 2)
        XCTAssertEqual(FormCheckRules.nextCueIndex(2, count: 3), 0)
        XCTAssertEqual(FormCheckRules.cue(at: 3, cues: cues), "Brace.")
        XCTAssertEqual(FormCheckRules.cueLabel(index: 0, count: 3), "1 of 3")
        XCTAssertEqual(FormCheckRules.cueLabel(index: 2, count: 3), "3 of 3")
        XCTAssertNil(FormCheckRules.cue(at: 0, cues: []))
        XCTAssertEqual(FormCheckRules.nextCueIndex(0, count: 0), 0)
    }

    func testInitialMovementPrefersSessionThenCatalog() {
        XCTAssertEqual(
            FormCheckRules.initialMovementKey(
                preferred: "goblet_squat",
                sessionKeys: ["back_squat"],
                catalogKeys: ["back_squat", "goblet_squat"]
            ),
            "goblet_squat"
        )
        XCTAssertEqual(
            FormCheckRules.initialMovementKey(
                preferred: "missing",
                sessionKeys: ["back_squat", "row"],
                catalogKeys: ["back_squat", "goblet_squat"]
            ),
            "back_squat"
        )
        XCTAssertEqual(
            FormCheckRules.initialMovementKey(
                preferred: nil,
                sessionKeys: [],
                catalogKeys: ["air_squat", "back_squat"]
            ),
            "air_squat"
        )
        XCTAssertNil(
            FormCheckRules.initialMovementKey(preferred: nil, sessionKeys: [], catalogKeys: [])
        )
    }

    func testGuideHasThreeCuesForFormCheck() throws {
        let guide = try XCTUnwrap(MovementGuideCatalog.shared.guide(for: "back_squat"))
        XCTAssertEqual(guide.cues.count, 3)
        XCTAssertFalse(guide.faults.isEmpty)
        XCTAssertFalse(guide.easier.isEmpty)
        XCTAssertFalse(guide.harder.isEmpty)
    }
}
