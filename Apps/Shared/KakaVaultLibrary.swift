import Foundation
import Combine
import PassLockKit

/// File-backed windows share a catalog, but each window selects its own vault.
final class KakaVaultLibrary {
    static let shared = KakaVaultLibrary()
    enum Change {
        case update, rename(String, String), trashed(String)
    }
    let changes = PassthroughSubject<Change, Never>()
    private let store: KakaVaultStore?
    private let directory: URL?
    #if os(macOS)
    private let external = KakaMacVaultFiles()
    private let hiddenKey = "PassLock.v3.removedFromRecents"
    private var hidden: Set<String> = []
    #endif
    private let preferences = UserDefaults.standard
    private let recentKey = "PassLock.v3.recentVaults"
    private let pinKey = "PassLock.v3.pinnedVault"
    private(set) var names: [String] = []
    private(set) var recent: [String] = []
    private(set) var pinned: String?
    private(set) var loadError: Error?

    private init() {
        #if os(iOS)
        directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        #else
        hidden = Set(preferences.stringArray(forKey: hiddenKey) ?? [])
        directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?.appendingPathComponent("Vaults", isDirectory: true)
        #endif
        store = directory.map(KakaVaultStore.init(directory:))
        refresh()
    }

    /// Files and Finder can rename, move or remove documents while the app is away.
    func refresh() {
        let defaults = preferences
        guard let store = store, let directory = directory else { return }
        do {
            let files = FileManager.default
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            #if os(iOS)
            guard let support = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
                throw KakaVaultError.unavailable
            }
            let moved = try KakaVaultMigration.migrate(from: support.appendingPathComponent("Vaults", isDirectory: true),
                                                       to: directory)
            if !moved.isEmpty {
                let old = defaults.stringArray(forKey: recentKey) ?? []
                defaults.set(old.map { moved[$0] ?? $0 }, forKey: recentKey)
                if let pin = defaults.string(forKey: pinKey), let new = moved[pin] {
                    defaults.set(new, forKey: pinKey)
                }
            }
            #endif
            var found = try store.list()
            #if os(macOS)
            found += external.restore(excluding: found)
            #endif
            let saved = defaults.stringArray(forKey: recentKey) ?? []
            let oldNames = names
            names = found
            recent = saved.filter(found.contains) + found.filter { !saved.contains($0) }
            #if os(macOS)
            recent.removeAll { hidden.contains(recentID($0)) }
            #endif
            pinned = defaults.string(forKey: pinKey).flatMap { found.contains($0) ? $0 : nil }
            loadError = nil
            if oldNames != found { changes.send(.update) }
        } catch { loadError = error }
    }

    func location(_ name: String) -> String {
        #if os(macOS)
        if let url = external.url(for: name) { return url.path }
        if let directory = directory { return directory.appendingPathComponent(name + KakaVaultStore.suffix).path }
        #endif
        return name + KakaVaultStore.suffix
    }

    #if os(macOS)
    func folderLabel(for name: String) -> String {
        guard let url = external.url(for: name) else { return KakaL("本地存储", "On device") }
        return url.deletingLastPathComponent().path
    }

    private func recentID(_ name: String) -> String {
        external.bookmarkID(for: name) ?? name + KakaVaultStore.suffix
    }

    private func checkRecent(_ name: String) throws {
        try checkStorage()
        guard recent.contains(name) else { throw KakaVaultError.unavailable }
    }

    @MainActor func showInFinder(_ name: String) throws {
        try checkRecent(name)
        try external.showInFinder(name, legacyDirectory: directory)
    }

    func removeFromRecents(_ name: String) {
        guard recent.contains(name) else { return }
        hidden.insert(recentID(name))
        preferences.set(Array(hidden), forKey: hiddenKey)
        recent.removeAll { $0 == name }
        preferences.set(recent, forKey: recentKey)
        changes.send(.update)
    }

    func trashTarget(for name: String) throws -> KakaMacVaultFiles.TrashTarget {
        try checkRecent(name)
        return try external.trashTarget(for: name, legacyDirectory: directory)
    }

    @MainActor func moveToTrash(_ target: KakaMacVaultFiles.TrashTarget) throws {
        let name = target.name
        try checkRecent(name)
        KakaFillPublisher.shared.willChange(name)
        try external.moveToTrash(target)
        KakaFillPublisher.shared.removed(name)
        names.removeAll { $0 == name }
        recent.removeAll { $0 == name }
        preferences.set(recent, forKey: recentKey)
        if pinned == name {
            pinned = nil
            preferences.removeObject(forKey: pinKey)
        }
        changes.send(.trashed(name))
    }
    #endif

    func validated(_ raw: String, editing old: String? = nil) throws -> String {
        let name = try KakaVaultStore.displayName(raw)
        guard !names.contains(where: { $0 != old && $0.caseInsensitiveCompare(name) == .orderedSame }) else {
            throw KakaVaultError.duplicate
        }
        return name
    }

    private func checkStorage() throws {
        if let error = loadError { throw error }
        if store == nil { throw KakaVaultError.unavailable }
    }

    @MainActor func create(_ raw: String, archive: KakaVaultArchive) throws -> String {
        try checkStorage()
        let valid = try validated(raw)
        #if os(macOS)
        let name = try external.create(valid, excluding: names, archive: archive)
        #else
        guard let store = store else { throw KakaVaultError.unavailable }
        let name = try store.create(valid, archive: archive)
        #endif
        names.append(name)
        return name
    }

    @MainActor func rename(_ old: String, to raw: String, pin: Bool) throws {
        try checkStorage()
        let valid = try validated(raw, editing: old)
        guard names.contains(old) else { throw KakaVaultError.unavailable }
        #if os(macOS)
        let oldID = recentID(old)
        #endif
        var name = valid
        if old != valid {
            #if os(macOS)
            if external.contains(old) {
                name = try external.rename(old, to: valid, excluding: names)
            } else {
                name = try localStore().rename(old, to: valid)
            }
            #else
            name = try localStore().rename(old, to: valid)
            #endif
        }
        // A native save panel can run a nested event loop. Recheck the index.
        if let i = names.firstIndex(of: old) { names[i] = name }
        else { refresh() }
        #if os(macOS)
        if hidden.remove(oldID) != nil {
            hidden.insert(recentID(name))
            preferences.set(Array(hidden), forKey: hiddenKey)
        }
        #endif
        if pin { pinned = name } else if pinned == old { pinned = nil }
        preferences.set(pinned, forKey: pinKey)
        recent = recent.map { $0 == old ? name : $0 }
        preferences.set(recent, forKey: recentKey)
        KakaFillPublisher.shared.renamed(old, to: name)
        changes.send(.rename(old, name))
    }

    func recordOpen(_ name: String) throws {
        try checkStorage()
        guard names.contains(name) else { throw KakaVaultError.unavailable }
        #if os(macOS)
        if hidden.remove(recentID(name)) != nil { preferences.set(Array(hidden), forKey: hiddenKey) }
        #endif
        recent = [name] + recent.filter { $0 != name }
        preferences.set(recent, forKey: recentKey)
        changes.send(.update)
    }

    private func localStore() throws -> KakaVaultStore {
        guard let store = store else { throw KakaVaultError.unavailable }
        return store
    }

    func exportData(for name: String) throws -> Data {
        try checkStorage()
        guard names.contains(name) else { throw KakaVaultError.unavailable }
        #if os(macOS)
        if external.contains(name) { return try external.data(for: name) }
        #endif
        return try localStore().exportData(for: name)
    }

    @MainActor func save(_ archive: KakaVaultArchive, for name: String, replacing expected: Data) throws {
        try checkStorage()
        guard names.contains(name) else { throw KakaVaultError.unavailable }
        KakaFillPublisher.shared.willChange(name)
        #if os(macOS)
        if external.contains(name) {
            try external.save(archive, for: name, replacing: expected)
        } else {
            try localStore().save(archive, for: name, replacing: expected)
        }
        #else
        try localStore().save(archive, for: name, replacing: expected)
        #endif
        KakaFillPublisher.shared.didSave(name, bytes: archive.bytes)
    }

    func openFile(_ url: URL, matching reviewed: Data) throws -> String {
        guard url.isFileURL, url.pathExtension.lowercased() == "passlock" else {
            throw KakaVaultError.invalidFile
        }
        refresh()
        try checkStorage()
        let parent = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        if parent.path == directory?.resolvingSymlinksInPath().standardizedFileURL.path {
            let name = url.deletingPathExtension().lastPathComponent
            guard names.contains(name), url.lastPathComponent == name + KakaVaultStore.suffix else {
                throw KakaVaultError.invalidFile
            }
            guard try exportData(for: name) == reviewed else { throw KakaVaultError.conflict }
            return name
        }
        // Only install the bytes that were authenticated for the preview.
        func validate(_ data: Data) throws {
            guard data == reviewed else { throw KakaVaultError.conflict }
        }
        #if os(macOS)
        let name = try external.open(url, excluding: names, validate: validate)
        #else
        guard let store = store else { throw KakaVaultError.unavailable }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let name = try store.importVault(from: url, reusingIdenticalCopy: true, validate: validate)
        #endif
        if !names.contains(name) { names.append(name) }
        return name
    }

    static func explanation(_ error: Error) -> String {
        switch error as? KakaVaultError {
        case .duplicate:
            return KakaL("已有同名保险库，请换个名称。", "A vault with this name already exists. Choose another name.")
        case .invalidName:
            return KakaL("请缩短名称，避免以点开头或使用斜杠、冒号等特殊字符。", "Use a shorter name without a leading dot, slashes, colons or other special characters.")
        case .invalidFile:
            return KakaL("无法读取保险库。文件可能已损坏或来自更新的版本。", "This vault may be damaged or require a newer version.")
        case .authentication:
            return KakaL("无法解密。文件可能已损坏或使用了不同的密钥。", "The vault may be damaged or encrypted with a different key.")
        case .conflict:
            return KakaL("保险库已在别处更改。请重新打开后再编辑，原文件未被覆盖。", "This vault has changed. Reopen it before editing. The file was not overwritten.")
        case .tooLarge:
            return KakaL("保险库上限为 64 MB。请减少图片数量或缩小图片。", "The vault limit is 64 MB. Remove some images or use smaller files.")
        case .invalidItem:
            return KakaL("请检查标题和必填内容。", "Check the title and required fields.")
        default:
            return KakaL("无法访问保险库，请检查本机存储空间和文件权限。", "Couldn’t access the vault. Check local storage and file permissions.")
        }
    }
}
