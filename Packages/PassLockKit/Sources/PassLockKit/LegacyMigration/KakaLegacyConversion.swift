import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Converts authenticated UIKit items. The source adapter first verifies the
/// owner, record ID and vault against the source container or cloud record.
enum KakaLegacyConversion {
    private struct Record: Decodable {
        enum Kind: String, Decodable { case password, secretNotes, photoVault }
        let recordType: String
        let recordId: String
        let userID: String?
        let storageType: Kind
        let customTitle: String?
        let notes: String?
        let isCollection: Bool
        let createDate: Double?
        let modifyDate: Double?
        let passwordModel: Login?
        let assetIdArray: [String]?
    }

    private struct Login: Decodable {
        let accountName: String?
        let passwords: [Version]
        let websiteModel: Site?
    }

    private struct Version: Decodable {
        let passwordID: String?
        let password: String
        let createTime: Double?
        let deviceType: String?
    }

    private struct Site: Decodable {
        let recordWebId: String?
        let websiteUrl: String?
        let host: String?
        let scheme: String?
        let modifyTime: Double?
    }

    static func convert(_ fields: [String: Any], image: (String) throws -> Data) throws -> KakaItem {
        guard let data = try? JSONSerialization.data(withJSONObject: fields),
              let record = try? JSONDecoder().decode(Record.self, from: data),
              KakaLegacySource.books.contains(record.recordType),
              validID(record.recordId) else { throw KakaVaultError.invalidItem }

        let owner = record.userID ?? ""
        guard owner.isEmpty || validID(owner) else { throw KakaLegacyError.invalidIdentity }
        let id = stableID([owner, record.recordType, "item", record.recordId])
        let login = record.passwordModel
        let kind: KakaKind
        switch record.storageType {
        case .password:
            guard let login, !login.passwords.isEmpty else {
                throw KakaVaultError.invalidItem
            }
            kind = .login
        case .secretNotes:
            guard login == nil, let note = record.notes, !note.isEmpty else { throw KakaVaultError.invalidItem }
            kind = .note
        case .photoVault:
            guard login == nil else { throw KakaVaultError.invalidItem }
            kind = .photos
        }

        // UIKit used the account name for older logins with no custom title.
        let title = record.customTitle ?? login?.accountName ?? ""
        let versions = login?.passwords ?? []
        let modified = try date(record.modifyDate)
        let versionDates = try versions.map { try date($0.createTime) }
        guard let created = try date(record.createDate) ?? versionDates.compactMap({ $0 }).min() ?? modified else {
            throw KakaVaultError.invalidItem
        }
        let passwords = try passwordHistory(versions, dates: versionDates, itemID: id, created: created)
        let websites = try websites(login?.websiteModel, itemID: id, created: created)
        let ids = record.assetIdArray ?? []
        guard ids.count <= KakaAttachment.maxCount else { throw KakaVaultError.tooLarge }
        guard ids.allSatisfy(validID), Set(ids).count == ids.count else { throw KakaVaultError.invalidItem }
        let attachments = try ids.map { fileID in
            try Task.checkCancellation()
            let bytes = try image(fileID)
            return try attachment(bytes, itemID: id, fileID: fileID)
        }
        return try KakaItem(importedID: id, kind: kind, title: title, note: record.notes ?? "",
                            favorite: record.isCollection, createdAt: created, updatedAt: modified ?? created,
                            username: login?.accountName ?? "", websites: websites, passwords: passwords,
                            attachments: attachments)
    }

    private static func passwordHistory(_ versions: [Version], dates: [Date?],
                                        itemID: UUID, created: Date) throws -> [KakaPassword] {
        // The first entry is current even if clocks on two devices disagreed.
        // Count repeated or missing IDs from the oldest end so new versions
        // prepended later do not change the IDs of earlier passwords.
        var occurrences: [String: Int] = [:]
        var result: [KakaPassword] = []
        for index in versions.indices.reversed() {
            let source = versions[index]
            guard !source.password.isEmpty else { throw KakaVaultError.invalidItem }
            let sourceID = source.passwordID ?? ""
            let slot = occurrences[sourceID, default: 0]
            occurrences[sourceID] = slot + 1
            let id = stableID([itemID.uuidString, "password", sourceID, String(slot)])
            let end = index == 0 ? nil : dates[index - 1] ?? created
            result.append(KakaPassword(id: id, password: source.password, createdAt: dates[index] ?? created,
                                       createdAtIsEstimated: dates[index] == nil, replacedAt: end,
                                       sourceDevice: source.deviceType))
        }
        return result.reversed()
    }

    private static func websites(_ site: Site?, itemID: UUID, created: Date) throws -> [KakaWebsite] {
        guard let site else { return [] }
        var url = site.websiteUrl?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if url.isEmpty, let host = site.host?.trimmingCharacters(in: .whitespacesAndNewlines), !host.isEmpty {
            let scheme = site.scheme?.lowercased() ?? ""
            url = scheme.isEmpty ? host : scheme + "://" + host
        }
        guard !url.isEmpty else { return [] }
        var website = KakaWebsite(url: url)
        website.id = stableID([itemID.uuidString, "website", site.recordWebId ?? ""])
        website.createdAt = created
        website.createdAtIsEstimated = true
        website.updatedAt = try date(site.modifyTime) ?? created
        return [website]
    }

    private static func attachment(_ data: Data, itemID: UUID, fileID: String) throws -> KakaAttachment {
        guard data.count <= KakaAttachment.maxBytes else { throw KakaVaultError.tooLarge }
        // Match the editor's image limits. Check a bounded thumbnail and keep
        // the original bytes, including orientation and any additional frames.
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options),
              CGImageSourceGetCount(source) > 0,
              let identifier = CGImageSourceGetType(source), let type = UTType(identifier as String),
              type.conforms(to: .image),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int,
              (1...32768).contains(width), (1...32768).contains(height), width * height <= 64_000_000,
              CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 80,
                  kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) != nil else { throw KakaVaultError.invalidItem }
        let name = type.preferredFilenameExtension.map { fileID + "." + $0 } ?? fileID
        return KakaAttachment(id: stableID([itemID.uuidString, "image", fileID]), name: name, data: data)
    }

    private static func date(_ seconds: Double?) throws -> Date? {
        guard let seconds, seconds != 0 else { return nil }
        guard seconds.isFinite, seconds > 0, seconds < 253_402_300_800 else { throw KakaVaultError.invalidItem }
        return Date(timeIntervalSince1970: seconds)
    }

    private static func validID(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !value.hasPrefix(".") &&
            !value.contains("/") && !value.contains("\\") && value.rangeOfCharacter(from: .controlCharacters) == nil
    }

    /// UUIDv8 from source identifiers only. Length prefixes prevent ambiguous
    /// boundaries and exclude credential text, timestamps and storage location.
    static func stableID(_ parts: [String]) -> UUID {
        var namespace = Data("PassLock/UIKit/2.7/".utf8)
        for part in parts {
            namespace.append(contentsOf: String(part.utf8.count).utf8)
            namespace.append(0x3A)
            namespace.append(contentsOf: part.utf8)
        }
        var bytes = Array(SHA256.hash(data: namespace).prefix(16))
        bytes[6] = (bytes[6] & 0x0f) | 0x80
        bytes[8] = (bytes[8] & 0x3f) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
