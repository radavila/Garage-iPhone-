import XCTest
@testable import Garage

final class WarmUpGeneratorTests: XCTestCase {
    private let home: Set<String> = [
        "barbell", "plates", "rack", "dumbbells", "kettlebells", "rower", "bike",
        "box", "bands", "bench", "pull_up_bar", "floor_space",
    ]

    func testSquatDayUsesHipOpenersSquatsAndBridges() {
        let log = WarmUpGenerator.generate(.init(patterns: ["squat", "hinge"], equipment: home, limitations: []))
        let keys = log.items.map(\.key)
        XCTAssertTrue(keys.contains("hip_openers"))
        XCTAssertTrue(keys.contains("air_squat") || keys.contains("box_squat_target"))
        XCTAssertTrue(keys.contains("glute_bridge"))
        XCTAssertEqual(log.items.first { $0.key == "air_squat" }?.name, "Bodyweight squat")
    }

    func testPressDayUsesBandPullApartsAndScapPushUps() {
        let log = WarmUpGenerator.generate(.init(patterns: ["press"], equipment: home, limitations: []))
        let keys = Set(log.items.map(\.key))
        XCTAssertTrue(keys.contains("band_pull_apart"))
        XCTAssertTrue(keys.contains("scap_push_up"))
    }

    func testPressDayWithoutBandsDropsBandPullApart() {
        var gear = home
        gear.remove("bands")
        let log = WarmUpGenerator.generate(.init(patterns: ["press"], equipment: gear, limitations: []))
        XCTAssertFalse(log.items.contains { $0.key == "band_pull_apart" })
        XCTAssertTrue(log.items.contains { $0.key == "arm_circles" })
    }

    func testDifferentPatternsProduceDifferentWarmUps() {
        let squat = WarmUpGenerator.generate(.init(patterns: ["squat"], equipment: home, limitations: []))
        let press = WarmUpGenerator.generate(.init(patterns: ["press"], equipment: home, limitations: []))
        XCTAssertNotEqual(Set(squat.items.map(\.key)), Set(press.items.map(\.key)))
    }

    func testDurationStaysFiveToEightMinutes() {
        let cases: [[String]] = [
            ["squat"],
            ["press"],
            ["hinge"],
            ["pull"],
            ["core"],
            ["monostructural"],
            ["squat", "hinge", "core"],
            ["press", "pull", "monostructural", "core"],
        ]
        for patterns in cases {
            let log = WarmUpGenerator.generate(.init(patterns: patterns, equipment: home, limitations: []))
            XCTAssertGreaterThanOrEqual(log.estimatedSeconds, WarmUpGenerator.minSeconds, patterns.joined())
            XCTAssertLessThanOrEqual(log.estimatedSeconds, WarmUpGenerator.maxSeconds, patterns.joined())
            XCTAssertGreaterThanOrEqual(log.estimatedMinutes, 5)
            XCTAssertLessThanOrEqual(log.estimatedMinutes, 8)
        }
    }

    func testKneesFlagReplacesBodyweightSquat() {
        let log = WarmUpGenerator.generate(.init(patterns: ["squat"], equipment: home, limitations: [.knees]))
        XCTAssertFalse(log.items.contains { $0.key == "air_squat" })
        XCTAssertTrue(log.items.contains { $0.key == "box_squat_target" || $0.key == "sit_to_stand" || $0.key == "glute_bridge_hold" })
        XCTAssertTrue(log.items.contains { $0.key == "glute_bridge" })
    }

    func testWristsFlagDropsScapPushUp() {
        let log = WarmUpGenerator.generate(.init(patterns: ["press"], equipment: home, limitations: [.wristsElbows]))
        XCTAssertFalse(log.items.contains { $0.key == "scap_push_up" })
        XCTAssertTrue(log.items.contains { $0.key == "shoulder_blade_squeeze" })
    }

    func testSkipNeverCountsAsAMissedWorkout() {
        XCTAssertFalse(WarmUpGenerator.countsAsMissedWorkout(.skipped))
        XCTAssertFalse(WarmUpGenerator.countsAsMissedWorkout(.none))
        XCTAssertFalse(WarmUpGenerator.countsAsMissedWorkout(.partial))
        let skipped = WarmUpGenerator.skipping(
            WarmUpGenerator.generate(.init(patterns: ["squat"], equipment: home, limitations: []))
        )
        XCTAssertEqual(skipped.status, .skipped)
    }

    func testCheckOffCompletesTheWarmUp() {
        var log = WarmUpGenerator.generate(.init(patterns: ["press"], equipment: home, limitations: []))
        for item in log.items {
            log = WarmUpGenerator.toggling(log, itemId: item.id)
        }
        XCTAssertEqual(log.status, .completed)
        XCTAssertEqual(log.doneCount, log.items.count)
    }

    func testReconcileKeepsChecksWhenThePlanIsUnchanged() {
        let input = WarmUpGenerator.Input(patterns: ["squat"], equipment: home, limitations: [])
        var saved = WarmUpGenerator.generate(input)
        saved = WarmUpGenerator.toggling(saved, itemId: saved.items[0].id)
        let next = WarmUpGenerator.reconcile(saved: saved, input: input)
        XCTAssertTrue(next.items[0].done)
        XCTAssertEqual(next.status, .partial)
    }

    func testRoundTripJSON() throws {
        let log = WarmUpGenerator.generate(.init(patterns: ["press", "pull"], equipment: home, limitations: []))
        let decoded = try XCTUnwrap(WarmUpLog.decode(log.encoded()))
        XCTAssertEqual(decoded.items.map(\.key), log.items.map(\.key))
        XCTAssertEqual(decoded.estimatedSeconds, log.estimatedSeconds)
    }

    func testWarmUpCardStartsCollapsedWhenNothingChecked() {
        let log = WarmUpGenerator.generate(.init(patterns: ["squat"], equipment: home, limitations: []))
        XCTAssertEqual(log.status, .none)
        XCTAssertEqual(log.doneCount, 0)
        XCTAssertFalse(WarmUpCardPresentation.startsExpanded(log))
        XCTAssertTrue(WarmUpCardPresentation.collapsedSubtitle(log).contains("pieces"))
        XCTAssertTrue(WarmUpCardPresentation.collapsedSubtitle(log).contains("~\(log.estimatedMinutes) min"))
    }

    func testWarmUpCardStartsExpandedWhenPartiallyChecked() {
        var log = WarmUpGenerator.generate(.init(patterns: ["press"], equipment: home, limitations: []))
        log = WarmUpGenerator.toggling(log, itemId: log.items[0].id)
        XCTAssertEqual(log.status, .partial)
        XCTAssertGreaterThan(log.doneCount, 0)
        XCTAssertTrue(WarmUpCardPresentation.startsExpanded(log))
        XCTAssertEqual(WarmUpCardPresentation.progressLabel(log), "\(log.doneCount)/\(log.items.count)")
    }

    func testSkipStillNeverMarksWorkoutMissed() {
        XCTAssertFalse(WarmUpGenerator.countsAsMissedWorkout(.skipped))
        let skipped = WarmUpGenerator.skipping(
            WarmUpGenerator.generate(.init(patterns: ["hinge"], equipment: home, limitations: []))
        )
        XCTAssertEqual(skipped.status, .skipped)
        XCTAssertFalse(WarmUpGenerator.countsAsMissedWorkout(skipped.status))
    }
}
