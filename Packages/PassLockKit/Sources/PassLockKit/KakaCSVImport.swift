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
    public enum Source: Sendable { case chrome, apple }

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
            let hasOTP = columns.otp.map { !row[$0].isEmpty } ?? false
            // Omit the dedicated OTP column. If a provisioning link appears
            // elsewhere, skip that row instead of rewriting the user's fields.
            let misplacedOTP = row.indices.contains { $0 != columns.otp && containsOTPLink(row[$0]) }
            if hasOTP || misplacedOTP { otp += 1 }

            let password = row[columns.password]
            let site = row[columns.url].trimmingCharacters(in: .whitespacesAndNewlines)
            let title = row[columns.title]
            let name = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? KakaFillHost.normalize(site) ?? "" : title
            guard !misplacedOTP, !password.isEmpty, !name.isEmpty else {
                skipped += 1
                continue
            }

            // Neither export supplies creation dates. Never present the import
            // time as the age of a credential or use an account as a title.
            var websites = [KakaWebsite]()
            if !site.isEmpty {
                var website = KakaWebsite(url: site)
                website.createdAt = date
                website.updatedAt = date
                website.createdAtIsEstimated = true
                websites.append(website)
            }
            let credential = KakaPassword(password: password, createdAt: date, createdAtIsEstimated: true)
            items.append(try KakaItem(importedID: UUID(), kind: .login, title: name,
                                      note: columns.note.map { row[$0] } ?? "", favorite: false,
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

    private struct Columns {
        let title, url, username, password: Int
        let note, otp: Int?

        init(_ fields: [String], source: Source) throws {
            let header = fields.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            let titleField = source == .chrome ? "name" : "title"
            let noteField = source == .chrome ? "note" : "notes"
            var allowed: Set<String> = [titleField, noteField, "url", "username", "password"]
            if source == .apple { allowed.insert("otpauth") }
            guard Set(header).count == header.count, header.allSatisfy(allowed.contains),
                  let title = header.firstIndex(of: titleField),
                  let url = header.firstIndex(of: "url"),
                  let username = header.firstIndex(of: "username"),
                  let password = header.firstIndex(of: "password") else {
                throw KakaCSVError.invalidFormat
            }
            self.title = title
            self.url = url
            self.username = username
            self.password = password
            note = header.firstIndex(of: noteField)
            otp = header.firstIndex(of: "otpauth")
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
            guard row.count < 6 else { throw KakaCSVError.invalidFormat }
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
