import Foundation

/// Device-local milestones. No vault, credential or account identifiers are stored.
public struct KakaReviewPolicy: Codable, Sendable {
    private static let day: TimeInterval = 86_400
    private static let requiredCompletions = 4
    private var firstCompletion: Date?
    private var completions = 0
    private var lastRequest: Date?
    private var lastVersion: String?

    public init() {}

    public mutating func recordCompletion(at date: Date) {
        if firstCompletion == nil { firstCompletion = date }
        completions = min(completions + 1, Self.requiredCompletions)
    }

    public func isEligible(version: String, at date: Date) -> Bool {
        guard !version.isEmpty, version != lastVersion, completions >= Self.requiredCompletions,
              let firstCompletion, date.timeIntervalSince(firstCompletion) >= Self.day else { return false }
        if let lastRequest, date.timeIntervalSince(lastRequest) < 125 * Self.day { return false }
        return true
    }

    /// StoreKit does not tell us whether it displayed the prompt or received a rating.
    /// Opening the manual review link also pauses automatic requests.
    public mutating func recordRequest(version: String, at date: Date) {
        lastVersion = version
        lastRequest = date
        completions = 0
    }
}
