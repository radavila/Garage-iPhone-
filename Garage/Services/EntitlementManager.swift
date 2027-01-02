import Foundation
import StoreKit

/// Free vs paid access. Starts from the last cached snapshot so an existing
/// install keeps working offline, then refreshes StoreKit 2 in the background.
final class EntitlementManager: ObservableObject {
    static let shared = EntitlementManager()

    @Published private(set) var snapshot: EntitlementSnapshot
    @Published var paywallPresented = false
    @Published var paywallFeature: PaidFeature?
    @Published private(set) var products: [Product] = []
    @Published var purchaseError: String?
    @Published private(set) var isBusy = false

    private let cache: EntitlementCaching
    private var didStart = false
    private var updatesTask: Task<Void, Never>?
    private let now: () -> Date

    var isPaid: Bool { EntitlementLogic.isPaid(snapshot, now: now()) }

    var access: AccessLevel { EntitlementLogic.access(for: snapshot, now: now()) }

    init(
        cache: EntitlementCaching = UserDefaultsEntitlementCache(),
        now: @escaping () -> Date = Date.init,
        startStore: Bool = true
    ) {
        self.cache = cache
        self.now = now
        self.snapshot = cache.load() ?? .free
        if startStore {
            start()
        }
    }

    func start() {
        guard !didStart else { return }
        didStart = true
        // Hosted XCTest owns StoreKit Testing through SKTestSession. Listening to
        // Transaction.updates here finishes those transactions and races the suite.
        // Still refresh once so a leftover paid cache cannot leak into free-install tests.
        let env = ProcessInfo.processInfo.environment
        let hostingTests = env["XCTestConfigurationFilePath"] != nil || env["XCTestBundlePath"] != nil
        if !hostingTests {
            updatesTask = Task { [weak self] in
                for await update in Transaction.updates {
                    await self?.handle(transactionResult: update)
                }
            }
        }
        Task { await refresh() }
        Task { await loadProducts() }
    }

    func canUse(_ feature: PaidFeature) -> Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-GarageUnlockPaid") { return true }
        #endif
        return EntitlementLogic.canUse(feature, snapshot: snapshot, now: now())
    }

    func canAddGym(existingCount: Int) -> Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-GarageUnlockPaid") { return true }
        #endif
        return EntitlementLogic.canAddGym(existingCount: existingCount, snapshot: snapshot, now: now())
    }

    /// Returns true when the feature is already unlocked. Otherwise presents the paywall sheet.
    @discardableResult
    func request(_ feature: PaidFeature) -> Bool {
        if canUse(feature) { return true }
        paywallFeature = feature
        paywallPresented = true
        return false
    }

    func requestAddGym(existingCount: Int) -> Bool {
        if canAddGym(existingCount: existingCount) { return true }
        paywallFeature = .multiGym
        paywallPresented = true
        return false
    }

    func dismissPaywall() {
        paywallPresented = false
        paywallFeature = nil
        purchaseError = nil
    }

    func loadProducts() async {
        do {
            let loaded = try await Product.products(for: SweatBuddyProduct.allIDs)
            products = loaded.sorted { lhs, rhs in
                lhs.id == SweatBuddyProduct.monthly.rawValue && rhs.id != SweatBuddyProduct.monthly.rawValue
            }
        } catch {
            products = []
        }
    }

    func product(for id: SweatBuddyProduct) -> Product? {
        products.first { $0.id == id.rawValue }
    }

    func priceText(for id: SweatBuddyProduct) -> String {
        if let product = product(for: id) {
            if id == .monthly {
                return "\(product.displayPrice)/mo"
            }
            return product.displayPrice
        }
        return id.fallbackPrice
    }

    func purchase(_ id: SweatBuddyProduct) async {
        purchaseError = nil
        isBusy = true
        defer { isBusy = false }
        do {
            if product(for: id) == nil {
                await loadProducts()
            }
            guard let product = product(for: id) else {
                purchaseError = "This plan is not available yet. Create the App Store Connect products, then try again."
                return
            }
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                await handle(transactionResult: verification)
                if isPaid { dismissPaywall() }
            case .userCancelled:
                break
            case .pending:
                purchaseError = "The purchase is pending approval."
            @unknown default:
                purchaseError = "The purchase could not finish."
            }
        } catch {
            purchaseError = error.localizedDescription
        }
    }

    func restore() async {
        purchaseError = nil
        isBusy = true
        defer { isBusy = false }
        do {
            try await AppStore.sync()
            await refresh()
            if isPaid { dismissPaywall() }
            else { purchaseError = "No Sweat Buddy purchase was found for this Apple ID." }
        } catch {
            purchaseError = error.localizedDescription
        }
    }

    func refresh() async {
        let storeSucceeded: Bool
        let storeSnapshot: EntitlementSnapshot?
        do {
            storeSnapshot = try await readStoreSnapshot()
            storeSucceeded = true
        } catch {
            storeSnapshot = nil
            storeSucceeded = false
        }
        let cached = cache.load() ?? snapshot
        let next = EntitlementLogic.snapshotAfterRefresh(
            store: storeSnapshot,
            cached: cached,
            storeSucceeded: storeSucceeded
        )
        publish(next)
        if storeSucceeded {
            cache.save(next)
        }
    }

    private func publish(_ next: EntitlementSnapshot) {
        if Thread.isMainThread {
            snapshot = next
        } else {
            DispatchQueue.main.async { self.snapshot = next }
        }
    }

    private func handle(transactionResult: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = transactionResult else { return }
        await transaction.finish()
        await refresh()
    }

    private func apply(
        _ entitlement: VerificationResult<Transaction>,
        hasLifetime: inout Bool,
        monthlyExpiration: inout Date?
    ) {
        guard case .verified(let transaction) = entitlement else { return }
        if transaction.revocationDate != nil { return }
        switch transaction.productID {
        case SweatBuddyProduct.lifetime.rawValue:
            hasLifetime = true
        case SweatBuddyProduct.monthly.rawValue:
            if let expiration = transaction.expirationDate {
                if monthlyExpiration == nil || expiration > monthlyExpiration! {
                    monthlyExpiration = expiration
                }
            } else {
                monthlyExpiration = Date.distantFuture
            }
        default:
            break
        }
    }

    private func readStoreSnapshot() async throws -> EntitlementSnapshot {
        var hasLifetime = false
        var monthlyExpiration: Date?
        var inGrace = false
        var graceExpiration: Date?

        for await entitlement in Transaction.currentEntitlements {
            apply(entitlement, hasLifetime: &hasLifetime, monthlyExpiration: &monthlyExpiration)
        }

        if !hasLifetime, let monthly = try? await Product.products(for: [SweatBuddyProduct.monthly.rawValue]).first,
           let statuses = try? await monthly.subscription?.status {
            for status in statuses {
                guard case .verified(let renewal) = status.renewalInfo else { continue }
                if status.state == .inGracePeriod {
                    inGrace = true
                    graceExpiration = renewal.gracePeriodExpirationDate
                    if monthlyExpiration == nil, case .verified(let transaction) = status.transaction {
                        monthlyExpiration = transaction.expirationDate
                    }
                }
            }
        }

        return EntitlementSnapshot(
            hasLifetime: hasLifetime,
            monthlyExpiration: monthlyExpiration,
            inGracePeriod: inGrace,
            graceExpiration: graceExpiration,
            updatedAt: now(),
            fromStore: true
        )
    }
}
