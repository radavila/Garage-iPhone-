import Foundation

/// Paid gate for limitation flags. Tests can flip `unlockedForTests`.
enum LimitationAccess {
    #if DEBUG
    static var unlockedForTests = false
    #endif

    static var isEnabled: Bool {
        #if DEBUG
        if unlockedForTests { return true }
        #endif
        return EntitlementManager.shared.canUse(.limitationFlags)
    }
}
