import Foundation

/// A snapshot for one editor. Keep only the ranked usernames, never the source items.
public struct KakaUsernameSuggestions: Sendable {
    private let usernames: [String]

    public init(items: [KakaItem], excluding itemID: UUID? = nil) {
        // Case and Unicode normalization can be significant to the service accepting a login.
        var usage: [Data: (name: String, count: Int, latest: Date)] = [:]
        for item in items where item.id != itemID {
            guard item.kind == .email || item.kind.fields.contains(.username) else { continue }
            let name = item.account
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  name.rangeOfCharacter(from: .newlines) == nil else { continue }
            let key = Data(name.utf8)
            let previous = usage[key]
            usage[key] = (name, (previous?.count ?? 0) + 1, max(previous?.latest ?? item.updatedAt, item.updatedAt))
        }
        usernames = usage.values.sorted {
            if $0.count != $1.count { return $0.count > $1.count }
            if $0.latest != $1.latest { return $0.latest > $1.latest }
            return $0.name.utf8.lexicographicallyPrecedes($1.name.utf8)
        }.map(\.name)
    }

    public func matches(_ query: String, limit: Int = 5) -> [String] {
        guard limit > 0 else { return [] }
        guard !query.isEmpty else { return Array(usernames.prefix(limit)) }

        var prefixes: [String] = []
        var substrings: [String] = []
        for name in usernames {
            guard !name.utf8.elementsEqual(query.utf8),
                  let match = name.range(of: query, options: .caseInsensitive) else { continue }
            if match.lowerBound == name.startIndex {
                prefixes.append(name)
                if prefixes.count == limit { return prefixes }
            } else if substrings.count < limit {
                substrings.append(name)
            }
        }
        return prefixes + substrings.prefix(limit - prefixes.count)
    }
}
