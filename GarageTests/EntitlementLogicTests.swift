import XCTest
@testable import Garage

/// Same tables as Android `EntitlementParityTest`.
final class EntitlementLogicTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testFreeWhenNothingIsOwned() {
        XCTAssertEqual(EntitlementLogic.access(for: .free, now: now), .free)
        XCTAssertFalse(EntitlementLogic.canUse(.progress, snapshot: .free, now: now))
        XCTAssertTrue(EntitlementLogic.canAddGym(existingCount: 0, snapshot: .free, now: now))
        XCTAssertFalse(EntitlementLogic.canAddGym(existingCount: 1, snapshot: .free, now: now))
    }

    func testLifetimeIsPaidForeverEvenAfterMonthlyExpires() {
        let snapshot = EntitlementSnapshot(
            hasLifetime: true,
            monthlyExpiration: now.addingTimeInterval(-86_400),
            inGracePeriod: false,
            graceExpiration: nil,
            updatedAt: now,
            fromStore: true
        )
        XCTAssertEqual(EntitlementLogic.access(for: snapshot, now: now), .paid)
        XCTAssertTrue(EntitlementLogic.canUse(.multiGym, snapshot: snapshot, now: now))
        XCTAssertTrue(EntitlementLogic.canAddGym(existingCount: 3, snapshot: snapshot, now: now))
    }

    func testMonthlyIsPaidUntilExpiration() {
        let active = monthly(expires: now.addingTimeInterval(60))
        let expired = monthly(expires: now.addingTimeInterval(-1))
        XCTAssertEqual(EntitlementLogic.access(for: active, now: now), .paid)
        XCTAssertEqual(EntitlementLogic.access(for: expired, now: now), .free)
    }

    func testGracePeriodKeepsPaidUntilGraceEnds() {
        let inGrace = EntitlementSnapshot(
            hasLifetime: false,
            monthlyExpiration: now.addingTimeInterval(-60),
            inGracePeriod: true,
            graceExpiration: now.addingTimeInterval(3_600),
            updatedAt: now,
            fromStore: true
        )
        let graceOver = EntitlementSnapshot(
            hasLifetime: false,
            monthlyExpiration: now.addingTimeInterval(-60),
            inGracePeriod: true,
            graceExpiration: now.addingTimeInterval(-1),
            updatedAt: now,
            fromStore: true
        )
        XCTAssertEqual(EntitlementLogic.access(for: inGrace, now: now), .paid)
        XCTAssertEqual(EntitlementLogic.access(for: graceOver, now: now), .free)
    }

    func testPaidFeaturesShareOneCheck() {
        let paid = monthly(expires: now.addingTimeInterval(60))
        for feature in PaidFeature.allCases {
            XCTAssertFalse(EntitlementLogic.canUse(feature, snapshot: .free, now: now), feature.rawValue)
            XCTAssertTrue(EntitlementLogic.canUse(feature, snapshot: paid, now: now), feature.rawValue)
        }
    }

    func testFailedStoreReadKeepsLastKnownEntitlement() {
        let cached = monthly(expires: now.addingTimeInterval(86_400))
        let kept = EntitlementLogic.snapshotAfterRefresh(store: nil, cached: cached, storeSucceeded: false)
        XCTAssertEqual(kept, cached)
        XCTAssertEqual(EntitlementLogic.access(for: kept, now: now), .paid)
    }

    func testSuccessfulEmptyStoreReadClearsPaidCache() {
        let cached = monthly(expires: now.addingTimeInterval(86_400))
        let cleared = EntitlementLogic.snapshotAfterRefresh(store: .free, cached: cached, storeSucceeded: true)
        XCTAssertEqual(EntitlementLogic.access(for: cleared, now: now), .free)
    }

    func testCacheRoundTrip() {
        let cache = MemoryEntitlementCache()
        let snapshot = monthly(expires: now.addingTimeInterval(120))
        cache.save(snapshot)
        XCTAssertEqual(cache.load(), snapshot)
    }

    func testProductIDsAndDisplayNames() {
        XCTAssertEqual(SweatBuddyProduct.monthly.rawValue, "com.garage.Garage.monthly")
        XCTAssertEqual(SweatBuddyProduct.lifetime.rawValue, "com.garage.Garage.lifetime")
        XCTAssertEqual(SweatBuddyProduct.lifetime.displayName, "Sweat Buddy Lifetime")
        XCTAssertEqual(SweatBuddyLinks.terms.absoluteString, "https://example.com/sweat-buddy/terms")
        XCTAssertEqual(SweatBuddyLinks.privacy.absoluteString, "https://example.com/sweat-buddy/privacy")
    }

    private func monthly(expires: Date) -> EntitlementSnapshot {
        EntitlementSnapshot(
            hasLifetime: false,
            monthlyExpiration: expires,
            inGracePeriod: false,
            graceExpiration: nil,
            updatedAt: now,
            fromStore: true
        )
    }
}
