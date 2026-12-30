import Foundation
import KakaAutoFillKit

/// Stable wire identifiers. Labels, symbols and localized suggestions live in the app.
public enum KakaKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case login, password, note, card, identity, wifi, photos, bank, passport, email, membership, license, server, api
    public var id: String { rawValue }

    public var fields: [KakaField] {
        switch self {
        case .login: return [.username, .password, .website]
        case .password: return [.password, .website]
        case .note, .photos: return []
        case .card: return [.holder, .number, .expiry, .securityCode, .bank]
        case .identity: return [.fullName, .number, .birthDate, .expiry, .phone, .email, .address]
        case .wifi: return [.ssid, .password, .security]
        case .bank: return [.bank, .holder, .number, .branch, .website]
        case .passport: return [.fullName, .number, .country, .birthDate, .expiry]
        case .email: return [.email, .password, .website, .host, .port]
        case .membership: return [.organization, .holder, .number, .expiry, .website]
        case .license: return [.product, .licenseKey, .email, .website]
        case .server: return [.host, .port, .username, .password]
        case .api: return [.organization, .host, .username, .token, .expiry]
        }
    }
    public var hasPassword: Bool { fields.contains(.password) }
    public var supportsPasswordAutoFill: Bool { self == .login || self == .email }

    /// Template fields in addition to the title. Notes and photos have dedicated controls.
    public var requiredEditorFields: [KakaField] {
        switch self {
        case .login: return [.username, .password]
        case .password: return [.password]
        case .note, .photos: return []
        case .card, .identity, .bank, .passport, .membership: return [.number]
        case .wifi: return [.ssid, .password]
        case .email: return [.email, .password]
        case .license: return [.licenseKey]
        case .server: return [.host]
        case .api: return [.token]
        }
    }
}

public enum KakaField: String, Codable, Identifiable, Sendable {
    case username, password, website, email, holder, number, expiry, securityCode, bank, branch, fullName
    case birthDate, phone, address, country, ssid, security, host, port, organization, product, licenseKey, token
    public var id: String { rawValue }
    public var isSecret: Bool {
        [.password, .number, .securityCode, .licenseKey, .token].contains(self)
    }
}

public struct KakaAttachment: Identifiable, Codable, Equatable, Sendable {
    public static let maxBytes = 8 * 1024 * 1024
    public static let maxCount = 12
    public let id: UUID
    public let name: String
    public let data: Data

    public init(name: String, data: Data) {
        self.init(id: UUID(), name: name, data: data)
    }

    init(id: UUID, name: String, data: Data) {
        self.id = id
        self.name = name
        self.data = data
    }
}

public struct KakaItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let kind: KakaKind
    public var title = ""
    public var note = ""
    public var favorite = false
    public var attachments: [KakaAttachment] = []
    public fileprivate(set) var createdAt: Date
    public fileprivate(set) var updatedAt: Date
    // A clock reading alone cannot distinguish simultaneous edits. Older files lack this field.
    fileprivate var revision: UUID?
    public var websites: [KakaWebsite] = []
    public fileprivate(set) var passwords: [KakaPassword] = []
    private var values: [String: String] = [:]

    private enum CodingKeys: String, CodingKey {
        case id, kind, title, note, favorite, attachments, createdAt, updatedAt, revision, values, websites, passwords
    }
    private enum LegacyKeys: String, CodingKey { case history }

    public init(from decoder: Decoder) throws {
        try self.init(from: decoder, schema: KakaVaultDocument.schema)
    }

    fileprivate init(from decoder: Decoder, schema: Int) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decode(UUID.self, forKey: .id)
        kind = try fields.decode(KakaKind.self, forKey: .kind)
        title = try fields.decode(String.self, forKey: .title)
        note = try fields.decode(String.self, forKey: .note)
        favorite = try fields.decode(Bool.self, forKey: .favorite)
        attachments = try fields.decode([KakaAttachment].self, forKey: .attachments)
        createdAt = try fields.decode(Date.self, forKey: .createdAt)
        updatedAt = try fields.decode(Date.self, forKey: .updatedAt)
        revision = try fields.decodeIfPresent(UUID.self, forKey: .revision)
        values = try fields.decode([String: String].self, forKey: .values)
        if schema == KakaVaultDocument.schema {
            let legacy = try decoder.container(keyedBy: LegacyKeys.self)
            guard !legacy.contains(.history), values["password"] == nil, values["website"] == nil else {
                throw KakaVaultError.invalidFile
            }
            websites = try fields.decode([KakaWebsite].self, forKey: .websites)
            passwords = try fields.decode([KakaPassword].self, forKey: .passwords)
        } else {
            guard !fields.contains(.passwords) else { throw KakaVaultError.invalidFile }
            let legacy = try KakaLegacyCredentials(from: decoder)
            (websites, passwords) = try legacy.migrate(itemID: id, createdAt: createdAt, schema: schema, values: &values)
        }
    }

    public init(kind: KakaKind) {
        id = UUID()
        self.kind = kind
        createdAt = Date()
        updatedAt = createdAt
    }

    /// Import a committed record without replaying it as a new user edit.
    init(importedID: UUID, kind: KakaKind, title: String, note: String, favorite: Bool,
         createdAt: Date, updatedAt: Date, username: String, websites: [KakaWebsite],
         passwords: [KakaPassword], attachments: [KakaAttachment]) throws {
        id = importedID
        self.kind = kind
        self.title = title
        self.note = note
        self.favorite = favorite
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.websites = websites
        self.passwords = passwords
        self.attachments = attachments
        self[.username] = username
        try validate()
    }

    public subscript(_ field: KakaField) -> String {
        get {
            switch field {
            case .website: return site
            case .password: return password
            default: return values[field.rawValue] ?? ""
            }
        }
        set {
            switch field {
            case .website:
                if websites.isEmpty {
                    if !newValue.isEmpty { websites.append(KakaWebsite(url: newValue)) }
                } else if newValue.isEmpty {
                    websites.removeFirst()
                } else {
                    websites[0].url = newValue
                }
            case .password: password = newValue
            default: values[field.rawValue] = newValue.isEmpty ? nil : newValue
            }
        }
    }

    /// Apply only to user edits. Older vaults and imports can contain incomplete records.
    public var hasRequiredEditorContent: Bool {
        func hasContent(_ value: String) -> Bool { value.contains { !$0.isWhitespace } }
        guard hasContent(title) else { return false }
        switch kind {
        case .note: return hasContent(note)
        case .photos: return !attachments.isEmpty
        default: return kind.requiredEditorFields.allSatisfy { hasContent(self[$0]) }
        }
    }

    public var account: String { self[kind == .email ? .email : .username] }
    public var site: String { websites.first?.url ?? "" }
    public var currentPassword: KakaPassword? {
        guard let first = passwords.first, first.replacedAt == nil else { return nil }
        return first
    }
    public var history: [KakaPassword] {
        currentPassword == nil ? passwords : Array(passwords.dropFirst())
    }

    /// Edit a draft without accumulating intermediate keystrokes in history.
    /// Only the document can close the committed version and start another one.
    public var password: String {
        get { currentPassword?.password ?? "" }
        set {
            guard !password.utf8.elementsEqual(newValue.utf8) else { return }
            if currentPassword != nil { passwords.removeFirst() }
            if !newValue.isEmpty {
                passwords.insert(KakaPassword(password: newValue, createdAt: Date()), at: 0)
            }
        }
    }

    /// Exact hosts only, in display order. Never infer a parent or sibling domain.
    public var websiteHosts: [String] {
        var seen = Set<String>()
        return websites.compactMap { KakaFillHost.normalize($0.url) }.filter { seen.insert($0).inserted }
    }

    fileprivate static func cleanedWebsites(_ websites: [KakaWebsite]) -> [KakaWebsite] {
        var seen = Set<Data>()
        return websites.compactMap { record in
            var copy = record
            copy.url = record.url.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !copy.url.isEmpty, seen.insert(Data(copy.url.utf8)).inserted else { return nil }
            return copy
        }
    }

    fileprivate mutating func commitCredentials(previous: Self?, at now: Date, recordPasswordChange: Bool) {
        let oldSites = Dictionary(uniqueKeysWithValues: (previous?.websites ?? []).map { ($0.id, $0) })
        websites = Self.cleanedWebsites(websites).map { $0.committed(previous: oldSites[$0.id], at: now) }

        let proposed = currentPassword
        passwords = previous?.passwords ?? []
        guard !password.utf8.elementsEqual((proposed?.password ?? "").utf8) else { return }
        if currentPassword != nil {
            // Disabling automatic history affects only the password being replaced.
            // Keep every saved revision, including those imported from an older vault.
            if recordPasswordChange { passwords[0].replacedAt = now }
            else { passwords.removeFirst() }
        }
        if let proposed {
            let id = passwords.contains { $0.id == proposed.id } ? UUID() : proposed.id
            passwords.insert(KakaPassword(id: id, password: proposed.password, createdAt: now), at: 0)
        }
    }

    fileprivate func validate() throws {
        guard websites.isEmpty || kind.fields.contains(.website),
              Self.cleanedWebsites(websites) == websites,
              Set(websites.map(\.id)).count == websites.count,
              passwords.isEmpty || kind.hasPassword,
              !passwords.contains(where: { $0.password.isEmpty }),
              passwords.dropFirst().allSatisfy({ $0.replacedAt != nil }),
              Set(passwords.map(\.id)).count == passwords.count else { throw KakaVaultError.invalidItem }
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              kind != .photos || !attachments.isEmpty, kind != .password || !password.isEmpty,
              values.keys.allSatisfy({ name in
                  guard let field = KakaField(rawValue: name) else { return false }
                  return kind.fields.contains(field)
              }),
              Set(attachments.map(\.id)).count == attachments.count else { throw KakaVaultError.invalidItem }
        guard attachments.count <= KakaAttachment.maxCount,
              attachments.allSatisfy({ !$0.data.isEmpty && $0.data.count <= KakaAttachment.maxBytes }) else {
            throw KakaVaultError.tooLarge
        }
    }
}

public struct KakaVaultDocument: Codable, Equatable, Sendable {
    public let id: UUID
    public private(set) var items: [KakaItem] = []
    // Only the encrypted payload changes. Old writers must reject the new records.
    fileprivate static let schema = 3
    private enum CodingKeys: CodingKey { case id, items, schema }

    public init(id: UUID = UUID()) {
        self.id = id
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let version = try fields.decode(Int.self, forKey: .schema)
        guard (1...Self.schema).contains(version) else { throw KakaVaultError.invalidFile }
        id = try fields.decode(UUID.self, forKey: .id)
        var records = try fields.nestedUnkeyedContainer(forKey: .items)
        while !records.isAtEnd {
            items.append(try KakaItem(from: records.superDecoder(), schema: version))
        }
        try validate()
    }

    public func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(Self.schema, forKey: .schema)
        try fields.encode(id, forKey: .id)
        try fields.encode(items, forKey: .items)
    }

    /// The provider can only access the current, website-scoped credentials in this projection.
    public var autoFillEntries: [KakaFillEntry] {
        items.compactMap { item in
            guard item.kind.supportsPasswordAutoFill,
                  !item.account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let current = item.currentPassword, !current.password.isEmpty else { return nil }
            let hosts = item.websiteHosts
            guard !hosts.isEmpty else { return nil }
            return KakaFillEntry(id: item.id, title: item.title, username: item.account,
                                 password: current.password, hosts: hosts)
        }
    }

    /// History always comes from the committed record. UI drafts cannot rewrite it.
    public mutating func save(_ draft: KakaItem, at now: Date = Date(), recordPasswordChange: Bool = true) throws {
        var item = draft
        item.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        item.updatedAt = now
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            let previous = items[index]
            guard item.kind == previous.kind, draft.revision == previous.revision,
                  draft.updatedAt == previous.updatedAt else {
                throw KakaVaultError.conflict
            }
            item.createdAt = previous.createdAt
            item.revision = UUID()
            item.commitCredentials(previous: previous, at: now, recordPasswordChange: recordPasswordChange)
            try item.validate()
            items[index] = item
        } else {
            guard draft.revision == nil else { throw KakaVaultError.conflict }
            item.createdAt = now
            item.revision = UUID()
            item.commitCredentials(previous: nil, at: now, recordPasswordChange: recordPasswordChange)
            try item.validate()
            items.append(item)
        }
    }

    public mutating func restore(_ revision: UUID, for id: UUID, at now: Date = Date()) throws {
        guard var item = items.first(where: { $0.id == id }),
              let entry = item.history.first(where: { $0.id == revision }) else { throw KakaVaultError.invalidItem }
        item.password = entry.password
        try save(item, at: now)
    }

    public mutating func remove(_ id: UUID) throws {
        guard let index = items.firstIndex(where: { $0.id == id }) else { throw KakaVaultError.invalidItem }
        items.remove(at: index)
    }

    func validate() throws {
        guard Set(items.map(\.id)).count == items.count else { throw KakaVaultError.invalidFile }
        var bytes = 0
        for item in items {
            try item.validate()
            for attachment in item.attachments {
                bytes += attachment.data.count
                guard bytes <= KakaVaultArchive.maxBytes else { throw KakaVaultError.tooLarge }
            }
        }
    }
}

extension KakaVaultDocument {
    /// Validate all choices before publishing the combined document. The
    /// archive writer separately checks the final encoded size and disk version.
    public mutating func apply(_ plan: KakaImportPlan, decisions: [UUID: KakaImportAction]) throws {
        guard self == plan.destination, Set(decisions.keys).isSubset(of: plan.rows.map(\.id)) else {
            throw KakaVaultError.conflict
        }
        try validate()
        try plan.source.validate()
        var next = self
        let indexes = Dictionary(uniqueKeysWithValues: items.indices.map { (items[$0].id, $0) })
        let now = Date()
        for row in plan.rows {
            let action = decisions[row.id] ?? row.defaultAction
            guard row.allowed.contains(action) else { throw KakaVaultError.conflict }
            switch action {
            case .skip:
                continue
            case .add, .keepBoth:
                // Preserve imported dates and password history, including on
                // copies whose original UUID is already in the destination.
                next.items.append(indexes[row.id] == nil ? row.incoming : row.incoming.copyWithNewID())
            case .merge:
                guard let local = row.local, let index = indexes[local.id],
                      next.items[index] == local, local.kind == row.incoming.kind else {
                    throw KakaVaultError.conflict
                }
                next.items[index] = try local.merging(row.incoming, at: now)
            }
        }
        try next.validate()
        self = next
    }
}

extension KakaItem {
    /// Re-importing a merged backup must also recognize a local superset,
    /// e.g. local notes and history retained alongside all incoming content.
    func alreadyIncludes(_ incoming: Self) -> Bool {
        guard kind == incoming.kind, let combined = try? merging(incoming, at: updatedAt) else { return false }
        return revision == combined.revision
    }

    fileprivate func copyWithNewID() -> Self {
        var copy = Self(kind: kind)
        copy.title = title
        copy.values = values
        copy.websites = websites
        copy.note = note
        copy.favorite = favorite
        copy.attachments = attachments
        copy.createdAt = createdAt
        copy.updatedAt = updatedAt
        copy.passwords = passwords
        copy.revision = UUID()
        return copy
    }

    fileprivate func merging(_ incoming: Self, at now: Date) throws -> Self {
        var merged = self
        merged.title = incoming.title
        for field in kind.fields where field != .website && field != .password && !incoming[field].isEmpty {
            merged[field] = incoming[field]
        }
        // A branch may edit the same row to a different address. Keep both
        // addresses after an explicit merge, with independent row identities.
        var addresses = Set(websites.map { Data($0.url.utf8) })
        var siteIDs = Set(websites.map(\.id))
        for var site in incoming.websites where addresses.insert(Data(site.url.utf8)).inserted {
            if !siteIDs.insert(site.id).inserted { site.id = UUID() }
            merged.websites.append(site)
        }
        merged.favorite = favorite || incoming.favorite
        merged.note = combinedNote(with: incoming.note)
        // Identical bytes are already retained, regardless of the picker file name.
        for photo in incoming.attachments where !merged.attachments.contains(where: { $0.data == photo.data }) {
            guard merged.attachments.count < KakaAttachment.maxCount else { throw KakaVaultError.tooLarge }
            let collision = merged.attachments.contains { $0.id == photo.id }
            merged.attachments.append(collision ? KakaAttachment(name: photo.name, data: photo.data) : photo)
        }
        merged.passwords = mergedPasswords(with: incoming, at: now)
        guard self != merged || kind.fields.contains(where: { !self[$0].utf8.elementsEqual(merged[$0].utf8) }) ||
                !title.utf8.elementsEqual(merged.title.utf8) else { return self }
        merged.revision = UUID()
        merged.updatedAt = now
        return merged
    }

    private func mergedPasswords(with incoming: Self, at now: Date) -> [KakaPassword] {
        let imported = incoming.history
        let localClosed = currentPassword.map { local in
            imported.contains { $0.id == local.id && $0.password.utf8.elementsEqual(local.password.utf8) }
        } ?? false
        // Even identical text may represent a later restore of a closed version.
        let changed = incoming.currentPassword != nil && (localClosed || !incoming.password.utf8.elementsEqual(password.utf8))
        var current = changed ? incoming.currentPassword : currentPassword
        var prior = history
        var events = Set(prior.map(KakaHistoryEvent.init))
        var ids = Set(prior.map(\.id))
        if let active = current, !ids.insert(active.id).inserted {
            // Explicitly merging an older backup can reinstate a retired password.
            current = KakaPassword(password: active.password, createdAt: now)
            if let current { ids.insert(current.id) }
        }
        func append(_ version: KakaPassword) {
            guard events.insert(KakaHistoryEvent(version)).inserted else { return }
            var entry = version
            if !ids.insert(entry.id).inserted { entry.id = UUID() }
            prior.append(entry)
        }

        for entry in imported { append(entry) }
        // A later backup may already have closed this version several edits ago.
        // Preserve the original end date instead of adding an artificial change today.
        if changed, !localClosed, var local = currentPassword,
           imported.first?.password.utf8.elementsEqual(local.password.utf8) != true {
            local.replacedAt = now
            append(local)
        }
        prior.sort { ($0.replacedAt ?? .distantPast) > ($1.replacedAt ?? .distantPast) }
        if let current { prior.insert(current, at: 0) }
        return prior
    }

    // A round trip can bring back the note from either side of a prior merge.
    // Match only whole blocks. Keep deliberate whitespace inside each note.
    private func combinedNote(with incoming: String) -> String {
        if note.isEmpty { return incoming }
        if incoming.isEmpty || note.utf8.elementsEqual(incoming.utf8) { return note }
        let separator = "\n\n"
        let localBlock = Data((separator + note + separator).utf8)
        let importedBlock = Data((separator + incoming + separator).utf8)
        if localBlock.range(of: importedBlock) != nil { return note }
        if importedBlock.range(of: localBlock) != nil { return incoming }
        return note + separator + incoming
    }
}

private struct KakaHistoryEvent: Hashable {
    let bytes: Data
    let replacedAt: Date?

    init(_ entry: KakaPassword) {
        bytes = Data(entry.password.utf8)
        replacedAt = entry.replacedAt
    }
}

extension KakaVaultDocument {
    /// Import fully formed records without treating them as newly typed drafts.
    init(id: UUID, importedItems: [KakaItem]) throws {
        self.init(id: id)
        self.items = importedItems
        try validate()
    }
}
