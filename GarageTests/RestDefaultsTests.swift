import XCTest
@testable import Garage

/// Same input table as Android `GuidedSessionParityTest`.
final class RestDefaultsTests: XCTestCase {
    func testRestPerMethodology() {
        let table: [(TrainingMethodology, Int)] = [
            (.strength, 180),
            (.power, 180),
            (.hypertrophy, 90),
            (.generalConditioning, 60),
            (.endurance, 45),
            (.hiitFatLoss, 30),
        ]
        for (methodology, seconds) in table {
            XCTAssertEqual(RestDefaults.seconds(for: methodology), seconds, methodology.rawValue)
            XCTAssertEqual(RestDefaults.seconds(for: methodology, pattern: "squat"), seconds, methodology.rawValue)
        }
    }

    func testConditioningSlotsUseTheConditioningValue() {
        XCTAssertEqual(RestDefaults.seconds(for: .strength, pattern: "monostructural"), 60)
        XCTAssertEqual(RestDefaults.seconds(for: .hypertrophy, pattern: "monostructural"), 60)
        XCTAssertEqual(RestDefaults.seconds(for: .endurance, pattern: "monostructural"), 45)
        XCTAssertEqual(RestDefaults.seconds(for: .hiitFatLoss, pattern: "monostructural"), 30)
    }

    func testClampKeepsRestBetweenZeroAndTenMinutes() {
        XCTAssertEqual(RestDefaults.clamped(-15), 0)
        XCTAssertEqual(RestDefaults.clamped(615), 600)
        XCTAssertEqual(RestDefaults.clamped(195), 195)
    }
}
