import Foundation

/// Paid features named in issue #28. Later issues call `EntitlementManager.canUse(_:)`.
enum PaidFeature: String, CaseIterable, Identifiable, Sendable {
    case multiGym
    case progress
    case mondayReview
    case limitationFlags
    case conditioningTimers

    var id: String { rawValue }

    var lockTitle: String {
        switch self {
        case .multiGym: return "More gyms"
        case .progress: return "Progress"
        case .mondayReview: return "Monday review"
        case .limitationFlags: return "Limitation flags"
        case .conditioningTimers: return "Conditioning timers"
        }
    }

    var lockMessage: String {
        switch self {
        case .multiGym:
            return "Free keeps one gym profile. Monthly or Sweat Buddy Lifetime adds more gyms."
        case .progress:
            return "Progress, the PR board, and history are part of Monthly and Sweat Buddy Lifetime."
        case .mondayReview:
            return "Monday review is part of Monthly and Sweat Buddy Lifetime."
        case .limitationFlags:
            return "Limitation flags are part of Monthly and Sweat Buddy Lifetime."
        case .conditioningTimers:
            return "Conditioning timers are part of Monthly and Sweat Buddy Lifetime."
        }
    }
}

enum SweatBuddyProduct: String, CaseIterable, Sendable {
    case monthly = "com.garage.Garage.monthly"
    case lifetime = "com.garage.Garage.lifetime"

    static let allIDs: Set<String> = Set(allCases.map(\.rawValue))

    var displayName: String {
        switch self {
        case .monthly: return "Monthly"
        case .lifetime: return "Sweat Buddy Lifetime"
        }
    }

    var fallbackPrice: String {
        switch self {
        case .monthly: return "$28/mo"
        case .lifetime: return "$300"
        }
    }
}

enum SweatBuddyLinks {
    static let terms = URL(string: "https://example.com/sweat-buddy/terms")!
    static let privacy = URL(string: "https://example.com/sweat-buddy/privacy")!
}

/// Last known store snapshot. Written after a successful StoreKit read so offline
/// launches keep the previous entitlement instead of dropping to free.
struct EntitlementSnapshot: Codable, Equatable, Sendable {
    var hasLifetime: Bool
    var monthlyExpiration: Date?
    var inGracePeriod: Bool
    var graceExpiration: Date?
    var updatedAt: Date
    var fromStore: Bool

    static let free = EntitlementSnapshot(
        hasLifetime: false,
        monthlyExpiration: nil,
        inGracePeriod: false,
        graceExpiration: nil,
        updatedAt: .distantPast,
        fromStore: false
    )
}

enum AccessLevel: String, Equatable, Sendable {
    case free
    case paid
}

enum EntitlementLogic {
    /// Lifetime wins forever. Monthly stays paid while it has not expired, and
    /// during a billing grace period whose end is still in the future.
    static func access(for snapshot: EntitlementSnapshot, now: Date = Date()) -> AccessLevel {
        if snapshot.hasLifetime { return .paid }
        if snapshot.inGracePeriod {
            if let grace = snapshot.graceExpiration {
                return grace > now ? .paid : .free
            }
            return .paid
        }
        if let expiration = snapshot.monthlyExpiration, expiration > now {
            return .paid
        }
        return .free
    }

    static func isPaid(_ snapshot: EntitlementSnapshot, now: Date = Date()) -> Bool {
        access(for: snapshot, now: now) == .paid
    }

    static func canUse(_ feature: PaidFeature, snapshot: EntitlementSnapshot, now: Date = Date()) -> Bool {
        isPaid(snapshot, now: now)
    }

    /// Free includes the first gym. Gyms already on the device stay usable so an
    /// upgrade with sample gyms keeps working; creating another gym is paid.
    static func canAddGym(existingCount: Int, snapshot: EntitlementSnapshot, now: Date = Date()) -> Bool {
        existingCount < 1 || canUse(.multiGym, snapshot: snapshot, now: now)
    }

    /// A failed store read keeps the last cache. A successful empty read writes free.
    static func snapshotAfterRefresh(
        store: EntitlementSnapshot?,
        cached: EntitlementSnapshot,
        storeSucceeded: Bool
    ) -> EntitlementSnapshot {
        if storeSucceeded, let store {
            return store
        }
        return cached
    }
}

protocol EntitlementCaching: AnyObject {
    func load() -> EntitlementSnapshot?
    func save(_ snapshot: EntitlementSnapshot)
}

final class UserDefaultsEntitlementCache: EntitlementCaching {
    static let key = "sweatbuddy.entitlement.snapshot"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> EntitlementSnapshot? {
        guard let data = defaults.data(forKey: Self.key) else { return nil }
        return try? JSONDecoder().decode(EntitlementSnapshot.self, from: data)
    }

    func save(_ snapshot: EntitlementSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: Self.key)
    }
}

final class MemoryEntitlementCache: EntitlementCaching {
    private(set) var snapshot: EntitlementSnapshot?

    init(snapshot: EntitlementSnapshot? = nil) {
        self.snapshot = snapshot
    }

    func load() -> EntitlementSnapshot? { snapshot }

    func save(_ snapshot: EntitlementSnapshot) {
        self.snapshot = snapshot
    }
}
