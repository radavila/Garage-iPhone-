import StoreKit
import StoreKitTest
import XCTest
@testable import Garage

/// StoreKit Testing against `SweatBuddy.storekit`. Uses `SKTestSession` so purchases
/// do not need a confirmation sheet. The test environment is process-wide.
@MainActor
final class StoreKitEntitlementTests: XCTestCase {
    private var session: SKTestSession!

    override func setUp() async throws {
        let url = Bundle(for: StoreKitEntitlementTests.self).url(forResource: "SweatBuddy", withExtension: "storekit")
            ?? Bundle.main.url(forResource: "SweatBuddy", withExtension: "storekit")
        guard let url else {
            throw XCTSkip("SweatBuddy.storekit is missing from the test bundle")
        }
        session = try SKTestSession(contentsOf: url)
        session.disableDialogs = true
        session.clearTransactions()
        session.resetToDefaultState()
    }

    override func tearDown() async throws {
        session?.clearTransactions()
        session = nil
    }

    func testStoreKitConfigurationLoadsBothProducts() async throws {
        let products = try await Product.products(for: SweatBuddyProduct.allIDs)
        XCTAssertEqual(Set(products.map(\.id)), SweatBuddyProduct.allIDs, "StoreKit configuration should vend both products")
        XCTAssertEqual(
            products.first { $0.id == SweatBuddyProduct.lifetime.rawValue }?.displayName,
            "Sweat Buddy Lifetime"
        )
    }

    func testMonthlyPurchaseUnlocksPaid() async throws {
        try await buy(SweatBuddyProduct.monthly.rawValue)
        let manager = makeManager()
        await refresh(manager) { $0.isPaid && !$0.snapshot.hasLifetime }
        XCTAssertFalse(session.allTransactions().isEmpty)
        XCTAssertTrue(manager.isPaid, snapshotMessage(manager))
        XCTAssertTrue(manager.canUse(.progress))
        XCTAssertFalse(manager.snapshot.hasLifetime)
    }

    func testLifetimeOverridesExpiredMonthly() async throws {
        try await buy(SweatBuddyProduct.monthly.rawValue)
        try session.expireSubscription(productIdentifier: SweatBuddyProduct.monthly.rawValue)
        try await buy(SweatBuddyProduct.lifetime.rawValue)
        let manager = makeManager()
        await refresh(manager) { $0.snapshot.hasLifetime && $0.isPaid }
        XCTAssertTrue(manager.snapshot.hasLifetime, snapshotMessage(manager))
        XCTAssertTrue(manager.isPaid)
    }

    func testExpiredMonthlyWithoutGraceReturnsToFree() async throws {
        session.billingGracePeriodIsEnabled = false
        try await buy(SweatBuddyProduct.monthly.rawValue)
        try session.expireSubscription(productIdentifier: SweatBuddyProduct.monthly.rawValue)
        let manager = makeManager()
        await refresh(manager) { !$0.isPaid }
        XCTAssertFalse(manager.isPaid, snapshotMessage(manager))
        XCTAssertFalse(manager.canUse(.progress))
    }

    func testGracePeriodKeepsPaidAccess() async throws {
        session.billingGracePeriodIsEnabled = true
        session.shouldEnterBillingRetryOnRenewal = true
        try await buy(SweatBuddyProduct.monthly.rawValue)
        try session.forceRenewalOfSubscription(productIdentifier: SweatBuddyProduct.monthly.rawValue)
        let manager = makeManager()
        await refresh(manager) { $0.isPaid }
        XCTAssertTrue(manager.isPaid, snapshotMessage(manager))
    }

    func testRestoreReadsExistingLifetime() async throws {
        try await buy(SweatBuddyProduct.lifetime.rawValue)
        let cache = MemoryEntitlementCache()
        let manager = EntitlementManager(cache: cache, startStore: false)
        await refresh(manager) { $0.snapshot.hasLifetime && $0.isPaid }
        XCTAssertTrue(manager.snapshot.hasLifetime, snapshotMessage(manager))
        XCTAssertTrue(manager.isPaid)
        XCTAssertEqual(cache.load()?.hasLifetime, true)
    }

    func testOfflineCacheKeepsPaidWhenStoreRefreshFails() async {
        let cached = EntitlementSnapshot(
            hasLifetime: true,
            monthlyExpiration: nil,
            inGracePeriod: false,
            graceExpiration: nil,
            updatedAt: Date(),
            fromStore: true
        )
        let cache = MemoryEntitlementCache(snapshot: cached)
        let manager = EntitlementManager(cache: cache, startStore: false)
        XCTAssertTrue(manager.isPaid)
        XCTAssertEqual(cache.load()?.hasLifetime, true)
    }

    private func buy(_ productID: String) async throws {
        try await session.buyProduct(identifier: productID)
    }

    /// StoreKit Testing on this simulator can lag `Transaction.currentEntitlements`
    /// by a beat after `SKTestSession` records the purchase or expiry.
    private func refresh(_ manager: EntitlementManager, until matches: (EntitlementManager) -> Bool) async {
        for _ in 0..<20 {
            await manager.refresh()
            if matches(manager) { return }
            try? await Task.sleep(for: .milliseconds(50))
        }
        await manager.refresh()
    }

    private func makeManager() -> EntitlementManager {
        EntitlementManager(cache: MemoryEntitlementCache(), startStore: false)
    }

    private func snapshotMessage(_ manager: EntitlementManager) -> String {
        "snapshot=\(manager.snapshot) tx=\(session.allTransactions().map { "\($0.productIdentifier):\($0.state.rawValue)" })"
    }
}
