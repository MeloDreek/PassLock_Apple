import Foundation

public enum KakaImportStatus: Hashable, Sendable {
    case new, duplicate, conflict
}

public enum KakaImportAction: Hashable, Sendable {
    case skip, add, keepBoth, merge
}

public struct KakaImportRow: Identifiable, Sendable {
    public let incoming: KakaItem
    public let local: KakaItem?
    public let status: KakaImportStatus
    public let allowed: [KakaImportAction]

    public var id: UUID { incoming.id }
    public var defaultAction: KakaImportAction { status == .new ? .add : .skip }
}

/// One immutable comparison against the exact snapshot the user reviewed.
/// Only new records are preselected. A possible match never authorizes a merge.
public struct KakaImportPlan: Sendable {
    public let rows: [KakaImportRow]
    let source: KakaVaultDocument
    let destination: KakaVaultDocument

    public init(source: KakaVaultDocument, destination: KakaVaultDocument) {
        self.source = source
        self.destination = destination
        var byID: [UUID: KakaItem] = [:]
        var byAccount: [KakaAccountKey: [UUID]] = [:]
        var byContent: [KakaItemContent: KakaItem] = [:]
        for item in destination.items {
            byID[item.id] = item
            for key in KakaAccountKey.candidates(for: item) { byAccount[key, default: []].append(item.id) }
            byContent[KakaItemContent(item)] = item
        }

        // The same local row cannot be the target of two different incoming edits.
        // Reserve stable ID matches before considering heuristic matches.
        var reservedIDs = Set(source.items.map(\.id))
        var seenAccounts = Set<KakaAccountKey>()
        var seenContent = Set<KakaItemContent>()
        var result: [KakaImportRow] = []
        for incoming in source.items {
            let keys = KakaAccountKey.candidates(for: incoming)
            // Two matching domains on one login still identify just one candidate.
            let sameAccount = Set(keys.flatMap { byAccount[$0] ?? [] })
            let repeatedAccount = !seenAccounts.isDisjoint(with: keys)
            seenAccounts.formUnion(keys)
            let content = KakaItemContent(incoming)
            let repeatedContent = !seenContent.insert(content).inserted
            let sameID = byID[incoming.id]
            // A prior "keep both" may have preserved this content under a new ID.
            if let local = byContent[content] {
                result.append(KakaImportRow(incoming: incoming, local: local, status: .duplicate, allowed: [.skip]))
            } else if repeatedContent {
                result.append(KakaImportRow(incoming: incoming, local: nil, status: .duplicate, allowed: [.skip]))
            } else if sameID != nil || !sameAccount.isEmpty || repeatedAccount {
                let unique = sameAccount.count == 1 ? sameAccount.first.flatMap { byID[$0] } : nil
                let local = sameID ?? unique
                var allowed: [KakaImportAction] = [.skip, .keepBoth]
                if let local = local, local.kind == incoming.kind,
                   sameID != nil || (!repeatedAccount && !reservedIDs.contains(local.id)) {
                    if local.alreadyIncludes(incoming) {
                        result.append(KakaImportRow(incoming: incoming, local: local, status: .duplicate, allowed: [.skip]))
                        continue
                    }
                    reservedIDs.insert(local.id)
                    allowed.append(.merge)
                }
                result.append(KakaImportRow(incoming: incoming, local: local, status: .conflict, allowed: allowed))
            } else {
                result.append(KakaImportRow(incoming: incoming, local: nil, status: .new, allowed: [.add, .skip]))
            }
        }
        rows = result
    }
}

/// Ignore generated IDs and edit timestamps when comparing user content.
/// Swift's String equality alone would treat some distinct credentials as equal.
private struct KakaItemContent: Hashable {
    let item: KakaItem
    init(_ item: KakaItem) { self.item = item }

    static func == (lhs: Self, rhs: Self) -> Bool {
        let a = lhs.item, b = rhs.item
        return a.kind == b.kind && a.favorite == b.favorite &&
            a.title.utf8.elementsEqual(b.title.utf8) && a.note.utf8.elementsEqual(b.note.utf8) &&
            a.websites.elementsEqual(b.websites) { $0.url.utf8.elementsEqual($1.url.utf8) } &&
            a.kind.fields.allSatisfy { $0 == .website || a[$0].utf8.elementsEqual(b[$0].utf8) } &&
            a.attachments.elementsEqual(b.attachments) {
                $0.name.utf8.elementsEqual($1.name.utf8) && $0.data == $1.data
            } && a.history.elementsEqual(b.history) {
                $0.replacedAt == $1.replacedAt && $0.password.utf8.elementsEqual($1.password.utf8)
            }
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(item.kind)
        hasher.combine(item.title)
        hasher.combine(item.favorite)
        hasher.combine(item.note)
        for site in item.websites { hasher.combine(site.url) }
        for field in item.kind.fields where field != .website { hasher.combine(item[field]) }
        for photo in item.attachments { hasher.combine(photo.data) }
        for change in item.history { hasher.combine(change.replacedAt) }
    }
}

/// Candidate keys only identify possible conflicts. Do not combine unrelated
/// accounts based on a display title, an empty username or a shared password.
private struct KakaAccountKey: Hashable {
    let kind: KakaKind
    let components: [String]

    static func candidates(for item: KakaItem) -> [Self] {
        let kind = item.kind
        let components: [String]
        func value(_ field: KakaField) -> String {
            item[field].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func host(_ address: String) -> String {
            guard !address.isEmpty else { return "" }
            let url = address.contains("://") ? address : "https://" + address
            return URLComponents(string: url)?.host?.lowercased() ?? address.lowercased()
        }
        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch kind {
        case .login:
            let username = value(.username)
            guard !username.isEmpty else { return [] }
            if !item.websites.isEmpty {
                return item.websiteHosts.map { Self(kind: kind, components: ["web", $0, username]) }
            }
            components = ["app", title, username]
        case .email:
            components = [value(.email).lowercased()]
        case .server:
            components = [host(value(.host)), value(.port).isEmpty ? "-" : value(.port), value(.username)]
        case .api:
            components = [host(value(.host)), value(.username)]
        case .wifi:
            components = [item[.ssid]]
        case .identity, .card:
            components = [value(.number).replacingOccurrences(of: " ", with: "")]
        case .passport:
            components = [value(.country).lowercased(), value(.number)]
        case .membership:
            components = [value(.organization).lowercased(), value(.number)]
        case .bank:
            components = [value(.bank).lowercased(), value(.number)]
        case .license:
            components = [value(.product).lowercased(), value(.email).lowercased()]
        case .password, .note, .photos:
            components = [title]
        }
        return components.contains(where: \.isEmpty) ? [] : [Self(kind: kind, components: components)]
    }
}
