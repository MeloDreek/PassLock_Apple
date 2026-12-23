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
