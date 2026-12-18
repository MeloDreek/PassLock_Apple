import Foundation
import Combine
import PassLockKit

/// File-backed windows share a catalog, but each window selects its own vault.
/// Preview routes receive a separate, memory-only catalog.
final class KakaVaultLibrary {
    static let shared = KakaVaultLibrary()
    let changes = PassthroughSubject<(old: String, new: String)?, Never>()
    private let store: KakaVaultStore?
    private let directory: URL?
    private let preferences: UserDefaults?
    private let recentKey = "PassLock.v3.recentVaults"
    private let pinKey = "PassLock.v3.pinnedVault"
    private(set) var names: [String] = []
    private(set) var recent: [String] = []
    private(set) var pinned: String?
    private(set) var demoName: String?
    private(set) var loadError: Error?

    var isPreview: Bool { preferences == nil }

    init(preview: Bool = false) {
        if preview {
            store = nil
            directory = nil
            preferences = nil
            names = [KakaL("日常", "Everyday"), KakaL("工作室", "Studio"), KakaL("旅行", "Travel")]
            recent = names
            pinned = names.first
            demoName = names.first
            return
        }
        preferences = .standard
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        directory = base?.appendingPathComponent("Vaults", isDirectory: true)
        store = directory.map(KakaVaultStore.init(directory:))
        do {
            guard var url = directory, let store = store else { throw KakaVaultError.unavailable }
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try url.setResourceValues(values)
            names = try store.list()
            let saved = preferences?.stringArray(forKey: recentKey) ?? []
            recent = saved.filter(names.contains) + names.filter { !saved.contains($0) }
            if let pin = preferences?.string(forKey: pinKey), names.contains(pin) { pinned = pin }
        } catch { loadError = error }
    }

    func validated(_ raw: String, editing old: String? = nil) throws -> String {
        let name = try KakaVaultStore.displayName(raw)
        guard !names.contains(where: { $0 != old && $0.caseInsensitiveCompare(name) == .orderedSame }) else {
            throw KakaVaultError.duplicate
        }
        return name
    }

    private func checkStorage() throws {
        if let error = loadError { throw error }
        if !isPreview && store == nil { throw KakaVaultError.unavailable }
    }

    func create(_ raw: String) throws -> String {
        try checkStorage()
        let valid = try validated(raw)
        let name = try store?.create(valid) ?? valid
        names.append(name)
        return name
    }

    func rename(_ old: String, to raw: String, pin: Bool) throws {
        try checkStorage()
        let valid = try validated(raw, editing: old)
        guard let i = names.firstIndex(of: old) else { throw KakaVaultError.unavailable }
        let name = old == valid ? old : try store?.rename(old, to: valid) ?? valid
        names[i] = name
        if demoName == old { demoName = name }
        if pin { pinned = name } else if pinned == old { pinned = nil }
        preferences?.set(pinned, forKey: pinKey)
        recent = recent.map { $0 == old ? name : $0 }
        preferences?.set(recent, forKey: recentKey)
        changes.send((old, name))
    }

    func recordOpen(_ name: String) throws {
        try checkStorage()
        guard names.contains(name) else { throw KakaVaultError.unavailable }
        if let store = store, try !store.list().contains(name) { throw KakaVaultError.invalidFile }
        recent = [name] + recent.filter { $0 != name }
        preferences?.set(recent, forKey: recentKey)
        changes.send(nil)
    }

    func openFile(_ url: URL) throws -> String {
        try checkStorage()
        guard let store = store else { throw KakaVaultError.unavailable }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if url.deletingLastPathComponent().standardizedFileURL == directory?.standardizedFileURL,
           url.pathExtension == "passlock", names.contains(url.deletingPathExtension().lastPathComponent) {
            return url.deletingPathExtension().lastPathComponent
        }
        let name = try store.importVault(from: url)
        names.append(name)
        return name
    }

    static func explanation(_ error: Error) -> String {
        switch error as? KakaVaultError {
        case .duplicate:
            return KakaL("已有同名保险库，请换个名称。", "A vault with this name already exists. Choose another name.")
        case .invalidName:
            return KakaL("请缩短名称，避免以点开头或使用斜杠、冒号等特殊字符。", "Use a shorter name without a leading dot, slashes, colons or other special characters.")
        case .invalidFile:
            return KakaL("无法识别这个文件。当前版本仅能打开本版创建的空保险库。", "Unrecognized file. This build can only open empty vaults created with this version.")
        default:
            return KakaL("无法访问保险库，请检查本机存储空间和文件权限。", "Couldn’t access the vault. Check local storage and file permissions.")
        }
    }
}
