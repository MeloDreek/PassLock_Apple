import Foundation

/// Local checks on current passwords. Only item identifiers survive the scan.
public struct KakaPasswordCheck: Sendable {
    public enum Filter: String, CaseIterable, Sendable {
        case weak, reused, unflagged, both
    }

    public let checked: Set<UUID>
    public let flagged: Set<UUID>
    private let matches: [Filter: Set<UUID>]

    public init(_ items: [KakaItem]) {
        var checked = Set<UUID>()
        var weak = Set<UUID>()
        var reused = Set<UUID>()
        var firstUse: [Data: UUID] = [:]
        for item in items {
            let password = item.password
            guard !password.isEmpty else { continue }
            checked.insert(item.id)
            if password.count < 12 || Set(password).count < 4 {
                weak.insert(item.id)
            }
            // Preserve exact UTF-8 equality, including different Unicode encodings.
            let bytes = Data(password.utf8)
            if let first = firstUse[bytes] {
                reused.insert(first)
                reused.insert(item.id)
            } else {
                firstUse[bytes] = item.id
            }
        }
        let issues = weak.union(reused)
        self.checked = checked
        flagged = issues
        matches = [.weak: weak, .reused: reused, .unflagged: checked.subtracting(issues),
                   .both: weak.intersection(reused)]
    }

    /// Pie sectors partition the vault. Filters still include every matching item.
    public func sectorCount(_ filter: Filter) -> Int {
        switch filter {
        case .weak, .reused: return self[filter].count - self[.both].count
        case .both, .unflagged: return self[filter].count
        }
    }

    public subscript(_ filter: Filter) -> Set<UUID> { matches[filter] ?? [] }
}
