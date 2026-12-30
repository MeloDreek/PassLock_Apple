import Darwin
import Foundation

public enum KakaVaultError: Error, Equatable {
    case invalidName, duplicate, invalidFile, unavailable, conflict, authentication, tooLarge, invalidItem
}

/// A vault's name is its filename. This layer handles encrypted bytes only,
/// plus the previous prototype's strictly validated, empty UUID markers.
public final class KakaVaultStore {
    public static let suffix = ".passlock"
    static let marker = Data("PassLock.Empty/1\n".utf8)
    static let lock = NSLock()
    private let directory: URL
    private let files = FileManager.default

    public init(directory: URL) {
        self.directory = directory
    }

    /// A backup can be opened alongside its source without overwriting it.
    /// The system exporter adds the file extension.
    public static func backupName(for raw: String, at date: Date = Date()) throws -> String {
        var name = try displayName(raw)
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH-mm-ss"
        let stamp = format.string(from: date)
        let limit = 255 - suffix.utf8.count - stamp.utf8.count - 1
        while name.utf8.count > limit { name.removeLast() }
        return try displayName(name + " " + stamp)
    }

    public static func displayName(_ raw: String) throws -> String {
        var name = raw.precomposedStringWithCanonicalMapping.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.lowercased().hasSuffix(suffix) {
            name = String(name.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let forbidden = CharacterSet(charactersIn: "/\\:\u{202A}\u{202B}\u{202C}\u{202D}\u{202E}")
            .union(.newlines)
        guard !name.isEmpty, name.unicodeScalars.first != ".", !name.hasSuffix("."),
              !name.lowercased().hasSuffix(suffix), name.utf8.count + suffix.utf8.count <= 255,
              !name.unicodeScalars.contains(where: { $0.properties.generalCategory == .control || forbidden.contains($0) }),
              name.unicodeScalars.contains(where: { !$0.properties.isDefaultIgnorableCodePoint && !$0.properties.isWhitespace })
        else { throw KakaVaultError.invalidName }
        return name
    }

    public func list() throws -> [String] {
        try withDirectory { entries in
            entries.compactMap { entry -> String? in
                guard let name = try? Self.displayName(entry), entry == name + Self.suffix,
                      (try? Self.read(directory.appendingPathComponent(entry), headerOnly: true)) != nil else { return nil }
                return name
            }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        }
    }

    @discardableResult public func create(_ raw: String, archive: KakaVaultArchive) throws -> String {
        try install(archive.bytes, as: Self.displayName(raw))
    }

    public func save(_ archive: KakaVaultArchive, for raw: String, replacing expected: Data) throws {
        let file = try Self.displayName(raw) + Self.suffix
        try withDirectory { entries in
            guard entries.contains(file) else { throw KakaVaultError.unavailable }
            try Self.replace(directory.appendingPathComponent(file), with: archive, expected: expected)
        }
    }

    /// Reject a stale window or an external replacement instead of silently
    /// overwriting another version. A failed write never truncates the old file.
    static func replace(_ url: URL, with archive: KakaVaultArchive, expected: Data) throws {
        var coordinationError: NSError?
        var result: Result<Void, Error>?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { target in
            result = Result {
                guard archive.matchesIdentity(of: expected), try read(target) == expected else { throw KakaVaultError.conflict }
                #if os(iOS)
                // Set protection and backup attributes before committing the rename.
                let temp = target.deletingLastPathComponent().appendingPathComponent("." + UUID().uuidString + ".tmp")
                try archive.bytes.write(to: temp, options: [.withoutOverwriting, .completeFileProtection])
                defer { try? FileManager.default.removeItem(at: temp) }
                try protectLocalFile(temp)
                guard Darwin.rename(temp.path, target.path) == 0 else { throw KakaVaultError.unavailable }
                #else
                try archive.bytes.write(to: target, options: .atomic)
                #endif
            }
        }
        if let error = coordinationError { throw error }
        guard let result = result else { throw KakaVaultError.unavailable }
        try result.get()
    }

    /// Snapshot the validated regular file, not a path that could be replaced while
    /// a system save panel is on screen.
    public func exportData(for raw: String) throws -> Data {
        let file = try Self.displayName(raw) + Self.suffix
        return try withDirectory { entries in
            guard entries.contains(file) else { throw KakaVaultError.invalidFile }
            return try Self.read(directory.appendingPathComponent(file))
        }
    }

    @discardableResult public func importVault(from url: URL, reusingIdenticalCopy: Bool = false,
                                               validate: (Data) throws -> Void = { _ in }) throws -> String {
        let data = try Self.readCandidate(at: url)
        try validate(data)
        let name = try Self.displayName(url.lastPathComponent)
        // Opening a saved copy should return to the identical local vault. An
        // unrelated vault with the same name must never replace the original.
        if reusingIdenticalCopy, (try? exportData(for: name)) == data { return name }
        return try install(data, as: name)
    }

    /// No copy, bookmark or changes to Recents until the preview is confirmed.
    public static func readCandidate(at url: URL) throws -> Data {
        guard url.isFileURL, url.pathExtension.lowercased() == "passlock" else {
            throw KakaVaultError.invalidFile
        }
        return try read(url)
    }

    @discardableResult public func rename(_ old: String, to raw: String) throws -> String {
        let source = try Self.displayName(old) + Self.suffix
        let name = try Self.displayName(raw)
        return try withDirectory { entries in
            guard entries.contains(source) else { throw KakaVaultError.invalidFile }
            let url = directory.appendingPathComponent(source)
            _ = try Self.read(url)
            if source != name + Self.suffix {
                try move(url, to: name, occupied: entries.filter { $0 != source })
            }
            return name
        }
    }

    /// Serialize the case-folded name check across all windows, even on case-sensitive volumes.
    private func withDirectory<T>(_ body: ([String]) throws -> T) throws -> T {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        guard directory.isFileURL else { throw KakaVaultError.unavailable }
        do {
            try files.createDirectory(at: directory, withIntermediateDirectories: true,
                                      attributes: [.posixPermissions: 0o700])
            let info = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard info.isDirectory == true, info.isSymbolicLink == false else { throw KakaVaultError.unavailable }
            return try body(files.contentsOfDirectory(atPath: directory.path))
        } catch let error as KakaVaultError { throw error }
        catch { throw KakaVaultError.unavailable }
    }

    #if os(iOS)
    /// Apply the policy to vaults the app owns, never to the whole shared Documents folder.
    static func protectLocalFile(_ file: URL) throws {
        var url = file
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }
    #endif

    private func install(_ data: Data, as name: String) throws -> String {
        try withDirectory { entries in
            let temporary = directory.appendingPathComponent("." + UUID().uuidString + ".tmp")
            try data.write(to: temporary, options: .withoutOverwriting)
            do {
                #if os(iOS)
                try Self.protectLocalFile(temporary)
                #endif
                try move(temporary, to: name, occupied: entries)
            } catch {
                try? files.removeItem(at: temporary)
                throw error
            }
            return name
        }
    }

    private func move(_ source: URL, to name: String, occupied: [String]) throws {
        let target = name + Self.suffix
        guard !occupied.contains(where: { $0.caseInsensitiveCompare(target) == .orderedSame }) else {
            throw KakaVaultError.duplicate
        }
        let destination = directory.appendingPathComponent(target)
        // A concurrent writer can still appear after directory enumeration.
        guard renamex_np(source.path, destination.path, UInt32(RENAME_EXCL)) == 0 else {
            throw errno == EEXIST ? KakaVaultError.duplicate : KakaVaultError.unavailable
        }
    }

    static func read(_ url: URL, headerOnly: Bool = false) throws -> Data {
        // Open once without following links, and cap reads even if the file grows.
        let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else { throw KakaVaultError.invalidFile }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? file.close() }
        var status = stat()
        guard fstat(descriptor, &status) == 0, status.st_mode & S_IFMT == S_IFREG,
              status.st_size > 0, status.st_size <= KakaVaultArchive.maxBytes else {
            throw KakaVaultError.invalidFile
        }
        let size = Int(status.st_size)
        let markerSize = marker.count + 36
        let partial = headerOnly && size != markerSize
        let limit = partial ? KakaVaultArchive.headerSize : size + 1
        guard let data = try? file.read(upToCount: limit),
              data.count == (partial ? limit : size) else { throw KakaVaultError.invalidFile }
        if KakaVaultArchive.emptyID(in: data) == nil {
            try KakaVaultArchive.validateHeader(data, size: size)
        }
        return data
    }
}
