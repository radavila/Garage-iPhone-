import XCTest
@testable import Garage

final class SlotValueParserTests: XCTestCase {
    func testParsesPoundsAndConvertsKilograms() throws {
        let pounds = try XCTUnwrap(SlotValueParser.parseLoad("225 lb"))
        XCTAssertEqual(pounds.pounds, 225, accuracy: 0.001)
        XCTAssertEqual(pounds.display, "225 lb")

        let kilos = try XCTUnwrap(SlotValueParser.parseLoad("30 kg"))
        XCTAssertEqual(kilos.pounds, 66.139, accuracy: 0.01)

        XCTAssertNil(SlotValueParser.parseLoad(""))
        XCTAssertNil(SlotValueParser.parseLoad("3×12"))
    }

    func testParsesClockSecondsAndMinutes() throws {
        XCTAssertEqual(SlotValueParser.parseTime("3:42")?.seconds, 222)
        XCTAssertEqual(SlotValueParser.parseTime("1:02:03")?.seconds, 3723)
        XCTAssertEqual(SlotValueParser.parseTime("45 s")?.seconds, 45)
        XCTAssertEqual(SlotValueParser.parseTime("15 min easy")?.seconds, 900)
        XCTAssertNil(SlotValueParser.parseTime("225 lb"))
    }

    func testRepsIgnoreLoadsClocksAndDistance() {
        XCTAssertEqual(SlotValueParser.parseReps("3×12")?.count, 12)
        XCTAssertEqual(SlotValueParser.parseReps("4x8")?.count, 8)
        XCTAssertEqual(SlotValueParser.parseReps("12")?.count, 12)
        XCTAssertNil(SlotValueParser.parseReps("225 lb"))
        XCTAssertNil(SlotValueParser.parseReps("3:42"))
        XCTAssertNil(SlotValueParser.parseReps("500 m"))
    }

    func testTimeDomainBoundaries() {
        XCTAssertEqual(SessionTimeDomain.label(forDurationSeconds: 599), "short")
        XCTAssertEqual(SessionTimeDomain.label(forDurationSeconds: 600), "medium")
        XCTAssertEqual(SessionTimeDomain.label(forDurationSeconds: 1200), "medium")
        XCTAssertEqual(SessionTimeDomain.label(forDurationSeconds: 1201), "long")
    }
}
