import CloudKit
import Combine
import CoreData
import Foundation
import Network

/// Observes iCloud account status and SwiftData/CloudKit remote-change signals.
/// Does **not** sync HealthKit — Apple Health stays on-device via `HealthKitService`.
@MainActor
final class CloudSyncService: ObservableObject {
    static let shared = CloudSyncService()

    enum AccountState: Equatable {
        case checking
        case available
        case noAccount
        case restricted
        case couldNotDetermine
        case temporarilyUnavailable
    }

    enum SyncPhase: Equatable {
        case off
        case waitingForRestart
        case idle
        case syncing
        case offline
        case error
    }

    @Published private(set) var accountState: AccountState = .checking
    @Published private(set) var phase: SyncPhase = .off
    @Published private(set) var lastSyncAt: Date?
    @Published private(set) var lastErrorMessage: String?
    @Published private(set) var isNetworkSatisfied: Bool = true

    /// Preference mirror — source of truth is `CloudSyncPreferences`.
    @Published private(set) var isEnabled: Bool = CloudSyncPreferences.isEnabled

    /// Nil when the binary lacks the iCloud/CloudKit entitlement (e.g. free Personal Team builds).
    /// Constructing `CKContainer` without that entitlement traps on device (`SIGTRAP`).
    private let container: CKContainer?
    private let pathMonitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "com.garage.CloudSync.path")
    private var observers: [NSObjectProtocol] = []
    private var syncingResetTask: Task<Void, Never>?

    private init() {
        container = Self.makeContainerIfEntitled()
        lastSyncAt = CloudSyncPreferences.lastSyncAt
        lastErrorMessage = CloudSyncPreferences.lastErrorMessage
        refreshFromPreferences()
        startPathMonitor()
        startNotificationObservers()
        Task { await refreshAccountStatus() }
    }

    private static func makeContainerIfEntitled() -> CKContainer? {
        guard hasCloudKitEntitlement else { return nil }
        return CKContainer(identifier: CloudSyncPreferences.containerIdentifier)
    }

    /// Best-effort probe: the embedded provisioning profile contains entitlement strings in plaintext.
    private static var hasCloudKitEntitlement: Bool {
        guard
            let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
            let data = try? Data(contentsOf: url),
            let ascii = String(data: data, encoding: .isoLatin1)
        else {
            // Simulator / ad-hoc builds may lack a profile — allow CloudKit there.
            // Except when hosting XCTest: unsigned test builds (CODE_SIGNING_ALLOWED=NO) carry no entitlements.
            #if targetEnvironment(simulator)
            let env = ProcessInfo.processInfo.environment
            return env["XCTestConfigurationFilePath"] == nil
                && env["XCTestBundlePath"] == nil
                && env["XCTestSessionIdentifier"] == nil
            #else
            return false
            #endif
        }
        return ascii.contains("com.apple.developer.icloud-services")
            && ascii.contains("CloudKit")
    }

    // MARK: - Public API

    func refreshFromPreferences() {
        isEnabled = CloudSyncPreferences.isEnabled
        lastSyncAt = CloudSyncPreferences.lastSyncAt
        lastErrorMessage = CloudSyncPreferences.lastErrorMessage
        recomputePhase()
    }

    /// Toggle iCloud sync. Changing the store configuration requires an app relaunch.
    func setEnabled(_ enabled: Bool) {
        let previous = CloudSyncPreferences.isEnabled
        guard previous != enabled else { return }
        CloudSyncPreferences.isEnabled = enabled
        CloudSyncPreferences.pendingRestart = true
        CloudSyncPreferences.lastErrorMessage = nil
        isEnabled = enabled
        lastErrorMessage = nil
        recomputePhase()
    }

    func clearPendingRestartIfApplied() {
        // After launch, the container already matches the preference — clear the banner.
        if CloudSyncPreferences.pendingRestart {
            CloudSyncPreferences.pendingRestart = false
            recomputePhase()
        }
    }

    func refreshAccountStatus() async {
        accountState = .checking
        guard let container else {
            // No CloudKit entitlement in this build — local-only is fine.
            accountState = .restricted
            let message = "iCloud sync is unavailable in this build (CloudKit entitlement not present)."
            if CloudSyncPreferences.isEnabled {
                CloudSyncPreferences.lastErrorMessage = message
                lastErrorMessage = message
            }
            recomputePhase()
            return
        }
        do {
            let status = try await container.accountStatus()
            accountState = Self.mapAccountStatus(status)
            if accountState != .available {
                let message = Self.message(for: accountState)
                CloudSyncPreferences.lastErrorMessage = message
                lastErrorMessage = message
            } else if phase != .error {
                // Clear stale account errors when signed in again.
                if lastErrorMessage == Self.message(for: .noAccount)
                    || lastErrorMessage == Self.message(for: .restricted)
                    || lastErrorMessage == Self.message(for: .temporarilyUnavailable)
                    || lastErrorMessage == Self.message(for: .couldNotDetermine)
                {
                    CloudSyncPreferences.lastErrorMessage = nil
                    lastErrorMessage = nil
                }
            }
        } catch {
            accountState = .couldNotDetermine
            let message = error.localizedDescription
            CloudSyncPreferences.lastErrorMessage = message
            lastErrorMessage = message
        }
        recomputePhase()
    }

    func noteRemoteStoreChange() {
        guard CloudSyncPreferences.isEnabled, !CloudSyncPreferences.pendingRestart else { return }
        let now = Date.now
        CloudSyncPreferences.lastSyncAt = now
        lastSyncAt = now
        CloudSyncPreferences.lastErrorMessage = nil
        lastErrorMessage = nil
        phase = .syncing
        syncingResetTask?.cancel()
        syncingResetTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            recomputePhase()
        }
    }

    func noteSyncError(_ message: String) {
        CloudSyncPreferences.lastErrorMessage = message
        lastErrorMessage = message
        recomputePhase()
    }

    // MARK: - Internals

    private func startPathMonitor() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                guard let self else { return }
                self.isNetworkSatisfied = path.status == .satisfied
                self.recomputePhase()
            }
        }
        pathMonitor.start(queue: monitorQueue)
    }

    private func startNotificationObservers() {
        let center = NotificationCenter.default

        observers.append(
            center.addObserver(
                forName: Notification.Name.NSPersistentStoreRemoteChange,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.noteRemoteStoreChange()
                }
            }
        )

        observers.append(
            center.addObserver(
                forName: Notification.Name.CKAccountChanged,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    await self?.refreshAccountStatus()
                }
            }
        )
    }

    private func recomputePhase() {
        guard isEnabled else {
            phase = .off
            return
        }
        if CloudSyncPreferences.pendingRestart {
            phase = .waitingForRestart
            return
        }
        if let lastErrorMessage, !lastErrorMessage.isEmpty, accountState != .available {
            phase = .error
            return
        }
        if !isNetworkSatisfied {
            phase = .offline
            return
        }
        if accountState == .checking {
            phase = .idle
            return
        }
        if accountState != .available {
            phase = .error
            return
        }
        if let lastErrorMessage, !lastErrorMessage.isEmpty {
            phase = .error
            return
        }
        phase = .idle
    }

    private static func mapAccountStatus(_ status: CKAccountStatus) -> AccountState {
        switch status {
        case .available: return .available
        case .noAccount: return .noAccount
        case .restricted: return .restricted
        case .couldNotDetermine: return .couldNotDetermine
        case .temporarilyUnavailable: return .temporarilyUnavailable
        @unknown default: return .couldNotDetermine
        }
    }

    private static func message(for state: AccountState) -> String? {
        switch state {
        case .checking, .available:
            return nil
        case .noAccount:
            return "Sign in to iCloud in Settings to sync Sweat Buddy across your devices."
        case .restricted:
            return "iCloud is restricted on this device. Local training still works."
        case .couldNotDetermine:
            return "Could not determine iCloud account status. Try again when online."
        case .temporarilyUnavailable:
            return "iCloud is temporarily unavailable. Your data stays on this device."
        }
    }
}
