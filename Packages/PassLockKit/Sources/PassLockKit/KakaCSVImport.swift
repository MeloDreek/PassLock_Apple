import CryptoKit
import Darwin
import Foundation
import KakaAutoFillKit

/// Import errors must never include raw field values, URLs, or file paths.
public enum KakaCSVError: Error, Equatable, Sendable {
    case invalidFormat, tooLarge, empty
}

/// A transient source document for KakaImportPlan. Preserve every login until
/// the user has reviewed duplicates and conflicts against the destination.
public struct KakaCSVImport: Sendable {
    public enum Source: Sendable { case chrome, apple, edge, onePassword, bitwarden }

    public static let maxBytes = 16 * 1024 * 1024
    public static let maxRows = 10_000

    public let document: KakaVaultDocument
    public let skippedCount: Int
    /// Rows containing an authenticator secret. The login may still be usable.
    public let otpCount: Int
    private let digest: SHA256.Digest

    public static func preview(at url: URL, source: Source) throws -> Self {
        try parse(read(url), source: source)
    }

    /// Bind approval to the exact file reviewed without retaining a second plaintext copy.
    public func matchesFile(at url: URL) throws -> Bool {
        try SHA256.hash(data: Self.read(url)) == digest
    }

    private static func read(_ url: URL) throws -> Data {
        guard url.isFileURL else { throw KakaCSVError.invalidFormat }
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw KakaCSVError.invalidFormat }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        var status = stat()
        guard fstat(fd, &status) == 0, status.st_mode & S_IFMT == S_IFREG else {
            throw KakaCSVError.invalidFormat
        }
        guard status.st_size > 0 else { throw KakaCSVError.empty }
        guard status.st_size <= maxBytes else { throw KakaCSVError.tooLarge }
        let size = Int(status.st_size)
        guard let data = try? file.read(upToCount: size + 1), data.count == size else {
            throw KakaCSVError.invalidFormat
        }
        return data
    }

    public static func parse(_ data: Data, source: Source) throws -> Self {
        guard data.count <= maxBytes else { throw KakaCSVError.tooLarge }
        var csv = CSVReader(data)
        guard let header = try csv.next() else { throw KakaCSVError.empty }
        let columns = try Columns(header, source: source)
        var items = [KakaItem]()
        var skipped = 0
        var otp = 0
        let date = Date()

        while let row = try csv.next() {
            guard items.count + skipped < maxRows else { throw KakaCSVError.tooLarge }
            // Never infer missing columns. A shifted row could expose a password as a title.
            guard row.count == header.count else { throw KakaCSVError.invalidFormat }
            // Discard grouping metadata and custom fields, including hidden
            // Bitwarden fields. Never append these values to a login's notes.
            let hasOTP = columns.otp.map { !row[$0].isEmpty } ?? false
            let links = row.indices.filter { $0 != columns.otp && containsOTPLink(row[$0]) }
            if hasOTP || !links.isEmpty { otp += 1 }
            let password = row[columns.password]
            guard !password.isEmpty, columns.isActiveLogin(row, source: source),
                  let favorite = columns.flag(columns.favorite, in: row),
                  !links.contains(where: columns.isVisibleField) else {
                skipped += 1
                continue
            }
            let urls = try addresses(row[columns.url], source: source)
            let title = row[columns.title]
            let name = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? urls.lazy.compactMap(KakaFillHost.normalize).first ?? "" : title
            guard !name.isEmpty else {
                skipped += 1
                continue
            }

            // The exports don't supply creation dates. Never present the import
            // time as the age of a credential or use an account as a title.
            let websites = urls.map { site in
                var website = KakaWebsite(url: site)
                website.createdAt = date
                website.updatedAt = date
                website.createdAtIsEstimated = true
                return website
            }
            let credential = KakaPassword(password: password, createdAt: date, createdAtIsEstimated: true)
            items.append(try KakaItem(importedID: UUID(), kind: .login, title: name,
                                      note: columns.note.map { row[$0] } ?? "", favorite: favorite,
                                      createdAt: date, updatedAt: date, username: row[columns.username],
                                      websites: websites, passwords: [credential], attachments: []))
        }
        guard !items.isEmpty || skipped > 0 else { throw KakaCSVError.empty }
        return try Self(document: KakaVaultDocument(id: UUID(), importedItems: items),
                        skippedCount: skipped, otpCount: otp, digest: SHA256.hash(data: data))
    }

    private static func containsOTPLink(_ field: String) -> Bool {
        guard field.contains("://") else { return false }
        return field.range(of: "otpauth://", options: .caseInsensitive) != nil ||
            field.range(of: "otpauth-migration://", options: .caseInsensitive) != nil
    }

    /// Bitwarden flattens several login URIs into a single CSV cell. Keep
    /// commas in paths and queries unless the next part starts a new address.
    private static func addresses(_ value: String, source: Source) throws -> [String] {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        guard source == .bitwarden else { return [trimmed] }
        var urls = [String]()
        var seen = Set<Data>()
        func append(_ url: String) throws {
            let site = url.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !site.isEmpty, seen.insert(Data(site.utf8)).inserted else { return }
            guard urls.count < maxRows else { throw KakaCSVError.tooLarge }
            urls.append(site)
        }
        var start = trimmed.startIndex
        var segmentStart = start
        for index in trimmed.indices where trimmed[index] == "," || trimmed[index].isNewline {
            let next = trimmed.index(after: index)
            defer { segmentStart = next }
            if trimmed[index] == "," {
                let following = trimmed[next...].prefix { $0 != "," && !$0.isNewline }
                    .trimmingCharacters(in: .whitespaces)
                let scheme = following.prefix { $0.isASCII && ($0.isLetter || $0.isNumber || "+-.".contains($0)) }
                let absolute = !scheme.isEmpty && following.dropFirst(scheme.count).hasPrefix("://")
                // A dotted query value after a comma must not become another
                // AutoFill host. Only split bare domains in a list of hosts.
                if !absolute && !following.isEmpty {
                    // A preceding literal comma already ruled out a bare host.
                    // Avoid rescanning a long query for every subsequent comma.
                    guard segmentStart == start,
                          KakaFillHost.normalize(following)?.contains(".") == true else { continue }
                    let previous = trimmed[start..<index]
                    let authority = previous.range(of: "://")?.upperBound ?? start
                    let rest = trimmed[authority..<index].trimmingCharacters(in: .whitespaces)
                    let host = rest.hasSuffix("/") ? rest.dropLast() : rest[...]
                    guard !host.contains(where: { "/?#".contains($0) }) else { continue }
                }
            }
            try append(String(trimmed[start..<index]))
            start = next
        }
        try append(String(trimmed[start...]))
        return urls
    }

    private struct Columns {
        let title, url, username, password: Int
        let note, otp, favorite, archived, type: Int?

        init(_ fields: [String], source: Source) throws {
            let aliases: [String: String]
            // Additional columns must be explicitly supported by the selected
            // exporter. Reject ambiguous aliases before mapping credentials.
            let allowed: Set<String>
            switch source {
            case .chrome, .edge:
                aliases = source == .edge ? ["name": "title", "notes": "note"] : ["name": "title"]
                allowed = ["url", "username", "password", "note"]
            case .apple:
                aliases = ["notes": "note"]
                allowed = ["title", "url", "username", "password", "otpauth"]
            case .onePassword:
                aliases = ["notes": "note", "website": "url", "first one-time password": "otpauth",
                           "one-time password": "otpauth"]
                allowed = ["title", "url", "username", "password", "otpauth", "favorite", "archived",
                           "tags", "note", "type", "folder"]
            case .bitwarden:
                aliases = ["name": "title", "notes": "note", "login_uri": "url", "login_username": "username",
                           "login_password": "password", "login_totp": "otpauth"]
                allowed = ["folder", "collections", "favorite", "type", "fields", "reprompt"]
            }
            let header = try fields.map { raw -> String in
                let key = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if let mapped = aliases[key] { return mapped }
                guard allowed.contains(key) else { throw KakaCSVError.invalidFormat }
                return key
            }
            guard Set(header).count == header.count, source != .bitwarden || header.contains("type"),
                  let title = header.firstIndex(of: "title"),
                  let url = header.firstIndex(of: "url"),
                  let username = header.firstIndex(of: "username"),
                  let password = header.firstIndex(of: "password") else {
                throw KakaCSVError.invalidFormat
            }
            self.title = title
            self.url = url
            self.username = username
            self.password = password
            note = header.firstIndex(of: "note")
            otp = header.firstIndex(of: "otpauth")
            favorite = header.firstIndex(of: "favorite")
            archived = header.firstIndex(of: "archived")
            type = header.firstIndex(of: "type")
        }

        func isVisibleField(_ index: Int) -> Bool {
            index == title || index == url || index == username || index == password || index == note
        }

        func isActiveLogin(_ row: [String], source: Source) -> Bool {
            // Never reactivate an archived login or turn a secure note into an AutoFill suggestion.
            guard flag(archived, in: row) == false else { return false }
            guard let type else { return true }
            let kind = row[type].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return kind == "login" || (source == .onePassword && ["password", "webforms.webform"].contains(kind))
        }

        func flag(_ index: Int?, in row: [String]) -> Bool? {
            guard let index else { return false }
            switch row[index].trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "", "false", "0", "no": return false
            case "true", "1", "yes": return true
            default: return nil
            }
        }
    }
}

/// Read one UTF-8 record at a time. Byte delimiters preserve CRLF, leading
/// spaces and Unicode sequences inside credentials, including unquoted fields.
private struct CSVReader {
    private static let quote = UInt8(ascii: "\"")
    private static let comma = UInt8(ascii: ",")
    private static let cr = UInt8(ascii: "\r")
    private static let lf = UInt8(ascii: "\n")
    private let data: Data
    private var index: Data.Index

    init(_ data: Data) {
        self.data = data
        index = data.startIndex
        if data.starts(with: [0xef, 0xbb, 0xbf]) { index += 3 }
    }

    private mutating func take(_ byte: UInt8) -> Bool {
        guard index < data.endIndex, data[index] == byte else { return false }
        index += 1
        return true
    }

    mutating func next() throws -> [String]? {
        while take(Self.cr) || take(Self.lf) {}
        guard index < data.endIndex else { return nil }
        var row = [String]()
        repeat {
            guard row.count < 12 else { throw KakaCSVError.invalidFormat }
            row.append(try field())
        } while take(Self.comma)
        guard index == data.endIndex || take(Self.cr) || take(Self.lf) else { throw KakaCSVError.invalidFormat }
        return row
    }

    private mutating func field() throws -> String {
        var bytes = [UInt8]()
        let quoted = take(Self.quote)
        while index < data.endIndex {
            let byte = data[index]
            if byte == Self.quote {
                if !quoted { throw KakaCSVError.invalidFormat }
                index += 1
                if !take(Self.quote) { return try decode(bytes) }
            } else {
                if !quoted && (byte == Self.comma || byte == Self.cr || byte == Self.lf) { break }
                if byte == 0 { throw KakaCSVError.invalidFormat }
                index += 1
            }
            bytes.append(byte)
        }
        guard !quoted else { throw KakaCSVError.invalidFormat }
        return try decode(bytes)
    }

    private func decode(_ bytes: [UInt8]) throws -> String {
        guard let value = String(bytes: bytes, encoding: .utf8) else { throw KakaCSVError.invalidFormat }
        return value
    }
}
