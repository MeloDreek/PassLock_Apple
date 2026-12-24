import Foundation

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
        self.id = UUID()
        self.name = name
        self.data = data
    }
}

public struct KakaPasswordRevision: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let password: String
    public let replacedAt: Date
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
    public fileprivate(set) var history: [KakaPasswordRevision] = []
    private var values: [String: String] = [:]

    public init(kind: KakaKind) {
        id = UUID()
        self.kind = kind
        createdAt = Date()
        updatedAt = createdAt
    }

    public subscript(_ field: KakaField) -> String {
        get { values[field.rawValue] ?? "" }
        set { values[field.rawValue] = newValue.isEmpty ? nil : newValue }
    }
    public var password: String {
        get { self[.password] }
        set { self[.password] = newValue }
    }
    public var account: String { self[kind == .email ? .email : .username] }
    public var site: String { self[.website] }

    fileprivate func validate() throws {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              kind != .photos || !attachments.isEmpty, kind != .password || !password.isEmpty,
              values.keys.allSatisfy({ name in
                  guard let field = KakaField(rawValue: name) else { return false }
                  return kind.fields.contains(field)
              }),
              history.isEmpty || kind.hasPassword,
              !history.contains(where: { $0.password.isEmpty }),
              Set(history.map(\.id)).count == history.count,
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
    private let schema: Int

    public init(id: UUID = UUID()) {
        self.id = id
        schema = 1
    }

    /// History always comes from the committed record. UI drafts cannot rewrite it.
    public mutating func save(_ draft: KakaItem, at now: Date = Date()) throws {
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
            item.history = previous.history
            // Passwords are byte-sensitive, even when Unicode strings compare equal.
            if !previous.password.isEmpty && !previous.password.utf8.elementsEqual(item.password.utf8) {
                item.history.insert(KakaPasswordRevision(id: UUID(), password: previous.password, replacedAt: now), at: 0)
            }
            try item.validate()
            items[index] = item
        } else {
            guard draft.revision == nil else { throw KakaVaultError.conflict }
            item.createdAt = now
            item.revision = UUID()
            item.history = []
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
        guard schema == 1, Set(items.map(\.id)).count == items.count else { throw KakaVaultError.invalidFile }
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
        copy.note = note
        copy.favorite = favorite
        copy.attachments = attachments
        copy.createdAt = createdAt
        copy.updatedAt = updatedAt
        copy.history = history
        copy.revision = UUID()
        return copy
    }

    fileprivate func merging(_ incoming: Self, at now: Date) throws -> Self {
        var merged = self
        merged.title = incoming.title
        for field in kind.fields where !incoming[field].isEmpty {
            merged[field] = incoming[field]
        }
        merged.favorite = favorite || incoming.favorite
        merged.note = combinedNote(with: incoming.note)
        // Identical bytes are already retained, regardless of the picker file name.
        for photo in incoming.attachments where !merged.attachments.contains(where: { $0.data == photo.data }) {
            guard merged.attachments.count < KakaAttachment.maxCount else { throw KakaVaultError.tooLarge }
            let collision = merged.attachments.contains { $0.id == photo.id }
            merged.attachments.append(collision ? KakaAttachment(name: photo.name, data: photo.data) : photo)
        }
        let changedPassword = !password.isEmpty && !merged.password.utf8.elementsEqual(password.utf8)
        var ids = Set(history.map(\.id))
        var events = Set(history.map(KakaHistoryEvent.init))
        for entry in incoming.history where events.insert(KakaHistoryEvent(entry)).inserted {
            let collision = !ids.insert(entry.id).inserted
            merged.history.append(collision ? KakaPasswordRevision(id: UUID(), password: entry.password,
                                                                    replacedAt: entry.replacedAt) : entry)
        }
        // A newer copy of the same login may already contain the local password
        // as its most recent replacement. Keep that original replacement time.
        if changedPassword && incoming.history.first?.password.utf8.elementsEqual(password.utf8) != true {
            merged.history.insert(KakaPasswordRevision(id: UUID(), password: password, replacedAt: now), at: 0)
        }
        merged.history.sort { $0.replacedAt > $1.replacedAt }
        guard self != merged || kind.fields.contains(where: { !self[$0].utf8.elementsEqual(merged[$0].utf8) }) ||
                !title.utf8.elementsEqual(merged.title.utf8) else { return self }
        merged.revision = UUID()
        merged.updatedAt = now
        return merged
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
    let replacedAt: Date

    init(_ entry: KakaPasswordRevision) {
        bytes = Data(entry.password.utf8)
        replacedAt = entry.replacedAt
    }
}
