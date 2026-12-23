import Darwin
import Foundation

/// Moves the v3 prototype's empty vaults from Application Support to Documents.
/// Only canonical, validated PassLock.Empty/1 records participate.
public enum KakaVaultMigration {
    private struct Vault {
        let name: String
        let bytes: Data
    }

    /// Returns names without extensions for updating recent and pinned vaults.
    /// A successful move consumes the old path. Files deleted in Files stay deleted.
    @discardableResult
    public static func migrate(from legacy: URL, to documents: URL) throws -> [String: String] {
        guard legacy.isFileURL, documents.isFileURL else { throw KakaVaultError.unavailable }
        KakaVaultStore.lock.lock()
        defer { KakaVaultStore.lock.unlock() }

        let flags = O_DIRECTORY | O_NOFOLLOW | O_RDONLY | O_CLOEXEC
        let source = open(legacy.path, flags)
        guard source >= 0 else {
            if errno == ENOENT { return [:] }
            throw KakaVaultError.unavailable
        }
        defer { close(source) }
        let files = FileManager.default
        let oldNames = try files.contentsOfDirectory(atPath: legacy.path).sorted()
        let pending = vaults(in: legacy, directory: source, names: oldNames)
        guard !pending.isEmpty else { return [:] }

        try files.createDirectory(at: documents, withIntermediateDirectories: true)
        let destination = open(documents.path, flags)
        guard destination >= 0 else { throw KakaVaultError.unavailable }
        defer { close(destination) }
        var src = stat(), dst = stat()
        guard fstat(source, &src) == 0, fstat(destination, &dst) == 0,
              src.st_dev == dst.st_dev, src.st_ino != dst.st_ino else {
            throw KakaVaultError.unavailable
        }

        let entries = try files.contentsOfDirectory(atPath: documents.path).sorted()
        let existing = vaults(in: documents, directory: destination, names: entries)
        // A validated record consists solely of the format marker and its UUID.
        var byID = Dictionary(existing.map { ($0.bytes, $0.name) }, uniquingKeysWith: { a, _ in a })
        var occupied = Set(entries.map(fold))
        let reserved = Set(oldNames.map(fold))
        var migrated: [String: String] = [:]
        let suffix = KakaVaultStore.suffix
        for vault in pending {
            let filename = vault.name + suffix
            if let name = byID[vault.bytes] {
                // Keep the duplicate private and outside the set of migratable files.
                let backup = ".\(vault.name).v3"
                guard renameatx_np(source, filename, source, backup, UInt32(RENAME_EXCL)) == 0 else {
                    throw KakaVaultError.unavailable
                }
                migrated[vault.name] = name
                continue
            }
            #if os(iOS)
            try KakaVaultStore.protectLocalFile(legacy.appendingPathComponent(filename))
            #endif
            var index = 1
            while true {
                let name = candidate(vault.name, index: index)
                let target = name + suffix
                let key = fold(target)
                index += 1
                // Do not take another pending vault's original name when resolving a clash.
                guard !occupied.contains(key), name == vault.name || !reserved.contains(key) else { continue }
                // A new file can arrive through Files between enumeration and rename.
                guard renameatx_np(source, filename, destination, target, UInt32(RENAME_EXCL)) == 0 else {
                    if errno == EEXIST { continue }
                    throw KakaVaultError.unavailable
                }
                occupied.insert(key)
                byID[vault.bytes] = name
                migrated[vault.name] = name
                break
            }
        }
        return migrated
    }

    private static func vaults(in directoryURL: URL, directory: Int32, names: [String]) -> [Vault] {
        names.compactMap { filename in
            var status = stat()
            guard filename.hasSuffix(KakaVaultStore.suffix),
                  let name = try? KakaVaultStore.displayName(filename),
                  filename == name + KakaVaultStore.suffix,
                  fstatat(directory, filename, &status, AT_SYMLINK_NOFOLLOW) == 0,
                  status.st_mode & S_IFMT == S_IFREG, status.st_nlink == 1,
                  status.st_size == KakaVaultStore.marker.count + 36,
                  let bytes = try? KakaVaultStore.read(directoryURL.appendingPathComponent(filename)),
                  KakaVaultArchive.emptyID(in: bytes) != nil else {
                return nil
            }
            return Vault(name: name, bytes: bytes)
        }
    }

    private static func fold(_ name: String) -> String {
        name.folding(options: .caseInsensitive, locale: nil)
    }

    private static func candidate(_ name: String, index: Int) -> String {
        guard index > 1 else { return name }
        let counter = " \(index)"
        let limit = 255 - KakaVaultStore.suffix.utf8.count - counter.utf8.count
        var base = name
        while base.utf8.count > limit { base.removeLast() }
        return base.isEmpty ? String(index) : base + counter
    }
}
