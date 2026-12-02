import Foundation

/// UserDefaults-backed iCloud sync preference.
/// Lives outside SwiftData so the toggle works before the container exists and
/// survives CloudKit merges of `UserSettings`.
enum CloudSyncPreferences {
    static let enabledKey = "garage.icloudSyncEnabled"
    static let lastSyncAtKey = "garage.icloudLastSyncAt"
    static let pendingRestartKey = "garage.icloudSyncPendingRestart"
    static let lastErrorKey = "garage.icloudLastError"

    /// CloudKit container id — must match `Garage.entitlements`.
    static let containerIdentifier = "iCloud.com.garage.Garage"

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    static var lastSyncAt: Date? {
        get {
            let interval = UserDefaults.standard.double(forKey: lastSyncAtKey)
            guard interval > 0 else { return nil }
            return Date(timeIntervalSince1970: interval)
        }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue.timeIntervalSince1970, forKey: lastSyncAtKey)
            } else {
                UserDefaults.standard.removeObject(forKey: lastSyncAtKey)
            }
        }
    }

    /// True when the enable toggle changed and the store configuration needs a relaunch.
    static var pendingRestart: Bool {
        get { UserDefaults.standard.bool(forKey: pendingRestartKey) }
        set { UserDefaults.standard.set(newValue, forKey: pendingRestartKey) }
    }

    static var lastErrorMessage: String? {
        get { UserDefaults.standard.string(forKey: lastErrorKey) }
        set {
            if let newValue, !newValue.isEmpty {
                UserDefaults.standard.set(newValue, forKey: lastErrorKey)
            } else {
                UserDefaults.standard.removeObject(forKey: lastErrorKey)
            }
        }
    }
}
