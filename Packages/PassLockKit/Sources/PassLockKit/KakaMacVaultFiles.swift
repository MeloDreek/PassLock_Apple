#if os(macOS)
import AppKit
import Darwin
import CryptoKit
import Foundation
import UniformTypeIdentifiers

/// The shared library owns one catalog. Its keys are the names shown in PassLock.
/// Each external vault grants access to that file alone, even after a relaunch.
public final class KakaMacVaultFiles {
    private struct Entry {
        let url: URL
        let bookmark: URL
    }

    private var entries: [String: Entry] = [:]
    private let directory: URL?

    /// A confirmation is for this exact file, even if another window changes the catalog.
    public struct TrashTarget: Equatable {
        public let name: String
        public let url: URL
        fileprivate let bookmark: URL?
        fileprivate let device: dev_t
        fileprivate let inode: ino_t
        fileprivate let vaultID: Data

        fileprivate init(name: String, url: URL, bookmark: URL?) throws {
            var info = stat()
            guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
                throw KakaVaultError.unavailable
            }
            self.name = name
            self.url = url
            self.bookmark = bookmark
            device = info.st_dev
            inode = info.st_ino
            vaultID = Data(SHA256.hash(data: try KakaVaultStore.read(url)))
        }
    }

    public init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?.appendingPathComponent("PassLock/VaultBookmarks", isDirectory: true)
    }

    public func contains(_ name: String) -> Bool { entries[name] != nil }

    /// Display only. A path by itself does not grant sandbox access.
    public func url(for name: String) -> URL? { entries[name]?.url }

    /// An external rename preserves the bookmark, but a different file with the
    /// same display name shouldn't inherit the old file's visibility in Recents.
    public func bookmarkID(for name: String) -> String? { entries[name]?.bookmark.lastPathComponent }

    /// A missing drive, a stale bookmark or a damaged file shouldn't hide other
    /// recent items. Keep unavailable bookmarks on disk for the next launch.
    public func restore(excluding names: [String]) -> [String] {
        entries.removeAll()
        guard let directory = directory,
              let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        else { return [] }
        for file in files where file.pathExtension == "bookmark" {
            do {
                try withBookmark(file) { url in
                    let name = try self.name(for: url, excluding: names)
                    _ = try KakaVaultStore.read(url, headerOnly: true)
                    entries[name] = Entry(url: url, bookmark: file)
                }
            } catch { continue }
        }
        return entries.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    public func data(for name: String) throws -> Data {
        try withDocument(name, legacyDirectory: nil) { url, _ in try KakaVaultStore.read(url) }
    }

    public func save(_ archive: KakaVaultArchive, for name: String, replacing expected: Data) throws {
        KakaVaultStore.lock.lock()
        defer { KakaVaultStore.lock.unlock() }
        try withDocument(name, legacyDirectory: nil) { url, bookmark in
            try KakaVaultStore.replace(url, with: archive, expected: expected)
            // Renew the grant after atomic replacement changes the inode.
            // A stale bookmark can be renewed next time. The file is committed.
            if let bookmark = bookmark { try? saveBookmark(url, at: bookmark) }
        }
    }

    public func verify(_ name: String) throws {
        guard let entry = entries[name] else { throw KakaVaultError.unavailable }
        try withBookmark(entry.bookmark) { url in
            guard try Self.fileName(url) == name else { throw KakaVaultError.unavailable }
            _ = try KakaVaultStore.read(url)
            entries[name] = Entry(url: url, bookmark: entry.bookmark)
        }
    }

    /// Keep the sandbox grant alive for the entire Finder or Trash operation.
    /// Legacy vaults never need a bookmark and can only be addressed by name.
    private func withDocument<T>(_ name: String, legacyDirectory: URL?, _ perform: (URL, URL?) throws -> T) throws -> T {
        if let entry = entries[name] {
            return try withBookmark(entry.bookmark) { url in
                guard try Self.fileName(url) == name, url.standardizedFileURL == entry.url.standardizedFileURL else {
                    throw KakaVaultError.unavailable
                }
                return try perform(url, entry.bookmark)
            }
        }
        guard let directory = legacyDirectory, try KakaVaultStore.displayName(name) == name else {
            throw KakaVaultError.unavailable
        }
        return try perform(directory.appendingPathComponent(name + KakaVaultStore.suffix), nil)
    }

    @MainActor public func showInFinder(_ name: String, legacyDirectory: URL?) throws {
        try withDocument(name, legacyDirectory: legacyDirectory) { url, _ in
            _ = try KakaVaultStore.read(url)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    public func trashTarget(for name: String, legacyDirectory: URL?) throws -> TrashTarget {
        try withDocument(name, legacyDirectory: legacyDirectory) { url, bookmark in
            try TrashTarget(name: name, url: url, bookmark: bookmark)
        }
    }

    public func moveToTrash(_ target: TrashTarget) throws {
        try moveToTrash(target) { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    }

    func moveToTrash(_ target: TrashTarget, move: (URL) throws -> Void) throws {
        let legacy = target.bookmark == nil ? target.url.deletingLastPathComponent() : nil
        try withDocument(target.name, legacyDirectory: legacy) { url, bookmark in
            var coordinationError: NSError?
            var result: Result<Void, Error>?
            NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: &coordinationError) { path in
                result = Result {
                    let current = try TrashTarget(name: target.name, url: path, bookmark: bookmark)
                    guard current == target else { throw KakaVaultError.unavailable }
                    try move(path)
                }
            }
            guard let result = result else {
                if let error = coordinationError { throw error }
                throw KakaVaultError.unavailable
            }
            try result.get()
        }
        if let bookmark = target.bookmark {
            entries.removeValue(forKey: target.name)
            try? FileManager.default.removeItem(at: bookmark)
        }
    }

    /// Open the original Finder document in place, including files from .fileImporter.
    public func open(_ url: URL, excluding names: [String],
                     validate: (Data) throws -> Void = { _ in }) throws -> String {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        try validate(KakaVaultStore.read(url))
        if let existing = entries.first(where: { $0.value.url.standardizedFileURL == url.standardizedFileURL }) {
            try saveBookmark(url, at: existing.value.bookmark)
            return existing.key
        }
        let name = try self.name(for: url, excluding: names)
        let bookmark = try newBookmark()
        try saveBookmark(url, at: bookmark)
        entries[name] = Entry(url: url, bookmark: bookmark)
        return name
    }

    @MainActor public func create(_ name: String, excluding names: [String], archive: KakaVaultArchive) throws -> String {
        let url = try chooseLocation(for: name, near: nil)
        defer { url.stopAccessingSecurityScopedResource() }
        return try create(at: url, excluding: names, archive: archive)
    }

    @MainActor public func rename(_ old: String, to name: String, excluding names: [String]) throws -> String {
        guard let source = entries[old] else { throw KakaVaultError.unavailable }
        let url = try chooseLocation(for: name, near: source.url)
        defer { url.stopAccessingSecurityScopedResource() }
        return try rename(old, to: url, excluding: names)
    }

    @MainActor private func chooseLocation(for raw: String, near source: URL?) throws -> URL {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(exportedAs: "com.kakainc.passlock.vault", conformingTo: .data)]
        panel.allowsOtherFileTypes = false
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        if let source = source { panel.directoryURL = source.deletingLastPathComponent() }
        panel.nameFieldStringValue = try KakaVaultStore.displayName(raw) + KakaVaultStore.suffix
        guard panel.runModal() == .OK, let url = panel.url else { throw CocoaError(.userCancelled) }
        return url
    }

    func create(at url: URL, excluding names: [String], archive: KakaVaultArchive) throws -> String {
        let name = try self.name(for: url, excluding: names)
        let data = archive.bytes
        let bookmark = try newBookmark()
        try install(data, at: url) {
            try saveBookmark(url, at: bookmark)
        }
        entries[name] = Entry(url: url, bookmark: bookmark)
        return name
    }

    func rename(_ old: String, to destination: URL, excluding names: [String]) throws -> String {
        guard let entry = entries[old] else { throw KakaVaultError.unavailable }
        let name = try self.name(for: destination, excluding: names, editing: old)
        try withBookmark(entry.bookmark) { source in
            guard try Self.fileName(source) == old else { throw KakaVaultError.unavailable }
            let original = try KakaVaultStore.read(source)
            if source.standardizedFileURL == destination.standardizedFileURL { return }
            // Each path has a separate sandbox grant. Verify the new document and
            // persist its bookmark before retiring the original, also across volumes.
            let newFile = try newBookmark()
            try install(original, at: destination) {
                try saveBookmark(destination, at: newFile)
                do {
                    guard try KakaVaultStore.read(source) == original else { throw KakaVaultError.invalidFile }
                    try FileManager.default.removeItem(at: source)
                } catch {
                    try? FileManager.default.removeItem(at: newFile)
                    throw error
                }
            }
            try? FileManager.default.removeItem(at: entry.bookmark)
            entries.removeValue(forKey: old)
            entries[name] = Entry(url: destination, bookmark: newFile)
        }
        return name
    }

    /// Never honor a "Replace" confirmation for an existing vault. O_EXCL
    /// also covers a race between closing the panel and creating the file.
    private func install(_ bytes: Data, at url: URL, commit: () throws -> Void) throws {
        let fd = Darwin.open(url.path, O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw errno == EEXIST ? KakaVaultError.duplicate : .unavailable }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        do {
            try handle.write(contentsOf: bytes)
            try handle.synchronize()
            guard try KakaVaultStore.read(url) == bytes else { throw KakaVaultError.invalidFile }
            try commit()
        } catch {
            // If another process replaced the path, leave its file untouched.
            var ours = stat(), current = stat()
            if fstat(fd, &ours) == 0, lstat(url.path, &current) == 0,
               ours.st_dev == current.st_dev, ours.st_ino == current.st_ino {
                _ = unlink(url.path)
            }
            throw error
        }
    }

    private static func fileName(_ url: URL) throws -> String {
        guard url.isFileURL, url.pathExtension.lowercased() == "passlock" else { throw KakaVaultError.invalidFile }
        let name = try KakaVaultStore.displayName(url.lastPathComponent)
        guard name == url.deletingPathExtension().lastPathComponent else { throw KakaVaultError.invalidName }
        return name
    }

    private func name(for url: URL, excluding names: [String], editing old: String? = nil) throws -> String {
        let name = try Self.fileName(url)
        let duplicate = { (candidate: String) in
            candidate != old && candidate.caseInsensitiveCompare(name) == .orderedSame
        }
        guard !names.contains(where: duplicate), !entries.keys.contains(where: duplicate) else {
            throw KakaVaultError.duplicate
        }
        return name
    }

    private func newBookmark() throws -> URL {
        guard let directory = directory else { throw KakaVaultError.unavailable }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        return directory.appendingPathComponent(UUID().uuidString).appendingPathExtension("bookmark")
    }

    private func saveBookmark(_ url: URL, at file: URL) throws {
        let data = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        try data.write(to: file, options: .atomic)
    }

    private func withBookmark<T>(_ file: URL, perform: (URL) throws -> T) throws -> T {
        var stale = false
        let url = try URL(resolvingBookmarkData: Data(contentsOf: file),
                          options: [.withSecurityScope, .withoutUI, .withoutMounting],
                          relativeTo: nil, bookmarkDataIsStale: &stale)
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if stale { try saveBookmark(url, at: file) }
        return try perform(url)
    }
}
#endif
