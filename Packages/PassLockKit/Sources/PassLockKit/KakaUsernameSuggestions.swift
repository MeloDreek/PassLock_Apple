import Foundation

/// A snapshot for one editor. Keep only the ranked usernames, never the source items.
public struct KakaUsernameSuggestions: Sendable {
    private let usernames: [String]

    public init(items: [KakaItem], excluding itemID: UUID? = nil, emailOnly: Bool = false) {
        // Case and Unicode normalization can be significant to the service accepting a login.
        var usage: [Data: (name: String, count: Int, latest: Date)] = [:]
        for item in items where item.id != itemID {
            let name: String
            if item.kind == .email || (emailOnly && item.kind.fields.contains(.email)) {
                name = item[.email]
            } else if item.kind.fields.contains(.username) {
                name = item[.username]
            } else {
                continue
            }
            if emailOnly {
                guard Self.looksLikeEmail(name) else { continue }
            } else {
                guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      name.rangeOfCharacter(from: .newlines) == nil else { continue }
            }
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

    // A suggestion filter only. Users can still type and save any address exactly as entered.
    private static func looksLikeEmail(_ value: String) -> Bool {
        guard value.utf8.count <= 254 else { return false }
        let parts = value.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, (1...64).contains(parts[0].utf8.count),
              parts[0].first != ".", parts[0].last != ".", !parts[0].contains(".."),
              parts[0].allSatisfy({ $0.isLetter || $0.isNumber || ".!#$%&'*+-/=?^_`{|}~".contains($0) })
        else { return false }

        let labels = parts[1].split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count > 1, let suffix = labels.last, suffix.utf8.count >= 2,
              suffix.allSatisfy(\.isLetter) || suffix.lowercased().hasPrefix("xn--") else { return false }
        return labels.allSatisfy { label in
            (1...63).contains(label.utf8.count) && label.first != "-" && label.last != "-" &&
                label.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
        }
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
