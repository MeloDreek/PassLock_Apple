import Darwin
import Foundation

public enum KakaVaultError: Error, Equatable {
    case invalidName, duplicate, invalidFile, unavailable
}

/// Empty vaults only. The name lives in the filename. The versioned marker and
/// UUID are deliberately distinct from legacy backups and future encrypted data.
public final class KakaVaultStore {
    private static let suffix = ".passlock"
    private static let marker = Data("PassLock.Empty/1\n".utf8)
    private static let lock = NSLock()
    private let directory: URL
    private let files = FileManager.default

    public init(directory: URL) {
        self.directory = directory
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
                      (try? Self.read(directory.appendingPathComponent(entry))) != nil else { return nil }
                return name
            }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        }
    }

    @discardableResult public func create(_ raw: String) throws -> String {
        try install(Self.marker + Data(UUID().uuidString.utf8), as: Self.displayName(raw))
    }

    @discardableResult public func importVault(from url: URL) throws -> String {
        guard url.isFileURL, url.pathExtension.lowercased() == "passlock" else {
            throw KakaVaultError.invalidFile
        }
        return try install(Self.read(url), as: Self.displayName(url.lastPathComponent))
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

    private func install(_ data: Data, as name: String) throws -> String {
        try withDirectory { entries in
            let temporary = directory.appendingPathComponent("." + UUID().uuidString + ".tmp")
            try data.write(to: temporary, options: .withoutOverwriting)
            do {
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

    private static func read(_ url: URL) throws -> Data {
        // Open once without following links, and cap reads even if the file grows.
        let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else { throw KakaVaultError.invalidFile }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? file.close() }
        var status = stat()
        let size = marker.count + 36
        guard fstat(descriptor, &status) == 0, status.st_mode & S_IFMT == S_IFREG, status.st_size == size,
              let data = try? file.read(upToCount: size + 1), data.count == size, data.starts(with: marker),
              let id = String(data: data.dropFirst(marker.count), encoding: .utf8),
              UUID(uuidString: id)?.uuidString == id else { throw KakaVaultError.invalidFile }
        return data
    }
}
