import AuthenticationServices
import Combine
import CryptoKit
import KakaAutoFillKit
import PassLockKit

/// The system has one identity store for all windows. The last explicitly opened
/// vault owns it. Saving a different window never steals that selection.
@MainActor
final class KakaFillPublisher: ObservableObject {
    static let shared = KakaFillPublisher()

    enum Status: Equatable { case checking, disabled, noVault, ready(Int), manual(Int), failed }
    @Published private(set) var status = Status.checking
    // System approval is independent of whether this vault could publish its index.
    @Published private(set) var suggestionsEnabled: Bool?
    @Published private(set) var changingSettings = false

    var selectedName: String? { source?.name }
    private static let manualKey = "PassLock.v3.autoFill.keepManualCopy"

    /// The system may allow the password picker without enabling its suggestions store.
    /// In that case, retaining an offline copy requires a separate user choice.
    @Published var keepManualCopy = UserDefaults.standard.bool(forKey: manualKey) {
        didSet {
            UserDefaults.standard.set(keepManualCopy, forKey: Self.manualKey)
            if !keepManualCopy, case .manual = status { revoke() }
            refresh()
        }
    }

    private struct Source: Codable {
        var name: String
        let fingerprint: Data
    }

    private let sourceKey = "PassLock.v3.autoFill.source"
    private let store = KakaFillStore()
    private let identities = ASCredentialIdentityStore.shared
    private var source: Source? {
        didSet {
            let data = source.flatMap { try? PropertyListEncoder().encode($0) }
            UserDefaults.standard.set(data, forKey: sourceKey)
        }
    }
    private var revision = 0
    private var updating = false
    private var suspended = false
    private var nextEnablePrompt: TimeInterval = 0

    private init() {
        if let data = UserDefaults.standard.data(forKey: sourceKey) {
            source = try? PropertyListDecoder().decode(Source.self, from: data)
        }
    }

    func select(_ name: String, bytes: Data) {
        let next = Source(name: name, fingerprint: Data(SHA256.hash(data: bytes)))
        if source?.name != name || source?.fingerprint != next.fingerprint {
            revoke()
            source = next
        }
        refresh()
    }

    func renamed(_ old: String, to new: String) {
        if source?.name == old { source?.name = new; refresh() }
    }

    /// Revoke before replacing a file. A conflict must never republish a stale
    /// draft. Refresh checks the actual disk bytes even after a failed write.
    func willChange(_ name: String) {
        guard source?.name == name else { return }
        revoke()
        refresh()
    }

    func didSave(_ name: String, bytes: Data) {
        if source?.name == name { select(name, bytes: bytes) }
    }

    func removed(_ name: String) {
        guard source?.name == name else { return }
        source = nil
        revoke()
        refresh()
    }

    func lock(manual: Bool) {
        if manual {
            suspended = true
            revoke()
            refresh()
        } else if !suspended, (try? store.authorizationID()) != nil {
            // A background lock invalidates an open picker. A new request can
            // still authenticate independently while the host is suspended.
            do { try store.resetAuthorization() } catch { revoke() }
        }
    }

    func resume() {
        suspended = false
        refresh()
    }

    private func revoke() {
        revision &+= 1
        // Even when the epoch is unreadable, try removing the key and both files.
        try? store.invalidate()
    }

    enum SettingsResult { case handled, offerSettings, manualSteps }

    /// The system owns both approval and revocation. Never optimistically
    /// enable the switch or persist a second copy of the system preference.
    func requestAutoFill(_ enabled: Bool) async -> SettingsResult {
        guard !changingSettings, let current = suggestionsEnabled, enabled != current else { return .handled }
        changingSettings = true
        defer { changingSettings = false }
        guard #available(iOS 17, macOS 14, *) else { return .manualSteps }
        // Apple limits prompt requests to one per ten seconds, across all windows.
        let uptime = ProcessInfo.processInfo.systemUptime
        if #available(iOS 18, macOS 15, *), enabled, uptime >= nextEnablePrompt {
            nextEnablePrompt = uptime + 10
            let approved = await ASSettingsHelper.requestToTurnOnCredentialProviderExtension()
            await checkSettings()
            // An unconfirmed request may not have displayed a system prompt.
            // Offer a choice before leaving the app, including after a cancellation.
            return approved || suggestionsEnabled == true ? .handled : .offerSettings
        } else {
            do { try await ASSettingsHelper.openCredentialProviderAppSettings() }
            catch { return .manualSteps }
        }
        await checkSettings()
        return .handled
    }

    /// Settings may be visible beside PassLock. Avoid reading a vault or
    /// republishing its logins unless the system reports an actual change.
    private func checkSettings() async {
        guard !updating else { return }
        let enabled = await identities.state().isEnabled
        if !Task.isCancelled, !updating, enabled != suggestionsEnabled { refresh() }
    }

    func observeSettings() async {
        while !Task.isCancelled {
            await checkSettings()
            do { try await Task.sleep(nanoseconds: 2_000_000_000) }
            catch { return }
        }
    }

    /// Serialize the system's asynchronous replacements. A superseded callback
    /// may finish, but its record identifiers no longer resolve in the extension.
    func refresh() {
        revision &+= 1
        guard !updating else { return }
        updating = true
        Task {
            defer { updating = false }
            while true {
                let token = revision
                let result = await synchronize(token)
                if token == revision {
                    status = result
                    return
                }
            }
        }
    }

    private func synchronize(_ token: Int) async -> Status {
        let enabled = await identities.state().isEnabled
        guard token == revision else { return .checking }
        if suggestionsEnabled != enabled { suggestionsEnabled = enabled }
        guard enabled || keepManualCopy else {
            try? store.invalidate()
            return .disabled
        }
        guard !suspended, let source else {
            try? store.invalidate()
            guard enabled else { return .disabled }
            do {
                try await identities.removeAllCredentialIdentities()
                return .noVault
            } catch { return .failed }
        }
        do {
            // Never silently enroll a different file with the same name.
            let bytes = try KakaVaultLibrary.shared.exportData(for: source.name)
            let snapshot = try await Task.detached(priority: .userInitiated) {
                guard Data(SHA256.hash(data: bytes)) == source.fingerprint else { throw KakaVaultError.conflict }
                let archive = try KakaVaultSnapshot(name: source.name, bytes: bytes).archive
                return KakaFillSnapshot(vaultID: archive.document.id, entries: archive.document.autoFillEntries)
            }.value
            guard token == revision else { return .checking }
            let current: KakaFillSnapshot
            if let previous = try? store.read(), previous.vaultID == snapshot.vaultID,
               previous.entries == snapshot.entries {
                current = previous
            } else {
                try store.replace(snapshot)
                current = snapshot
            }
            if UserDefaults.standard.bool(forKey: KakaWebsiteIcons.preference) {
                await KakaWebsiteIcons.shared.attach(to: current.generation, hosts: Set(current.entries.flatMap(\.hosts)))
                guard token == revision else { return .checking }
            }
            guard enabled else { return .manual(current.entries.count) }
            let index = current.entries.flatMap { entry in
                entry.hosts.map { host in
                    ASPasswordCredentialIdentity(
                        serviceIdentifier: ASCredentialServiceIdentifier(identifier: host, type: .domain),
                        user: entry.username, recordIdentifier: current.recordIdentifier(for: entry, host: host)
                    )
                }
            }
            do {
                if #available(iOS 17, macOS 14, *) {
                    try await identities.replaceCredentialIdentities(index as [any ASCredentialIdentity])
                } else {
                    try await identities.replaceCredentialIdentities(with: index)
                }
                return .ready(current.entries.count)
            } catch where keepManualCopy {
                guard token == revision else { return .checking }
                try? await identities.removeAllCredentialIdentities()
                return .manual(current.entries.count)
            }
        } catch {
            guard token == revision else { return .checking }
            try? store.invalidate()
            if enabled { try? await identities.removeAllCredentialIdentities() }
            return .failed
        }
    }
}
