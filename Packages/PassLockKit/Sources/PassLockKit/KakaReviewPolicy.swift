import Foundation

/// Device-local milestones. No vault, credential or account identifiers are stored.
public struct KakaReviewPolicy: Codable, Sendable {
    /// Used only for the current opportunity. Never persist the workflow or its contents.
    public enum Milestone: Sendable {
        case routine, passwordImport, authenticatorAccount
    }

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

    public func isEligible(for milestone: Milestone = .routine, version: String, at date: Date) -> Bool {
        guard !version.isEmpty, version != lastVersion, completions > 0,
              let firstCompletion, date >= firstCompletion else { return false }
        if let lastRequest, date.timeIntervalSince(lastRequest) < 125 * Self.day { return false }
        switch milestone {
        case .routine:
            return completions >= Self.requiredCompletions && date.timeIntervalSince(firstCompletion) >= Self.day
        case .passwordImport, .authenticatorAccount:
            return true
        }
    }

    /// StoreKit does not tell us whether it displayed the prompt or received a rating.
    /// Opening the manual review link also pauses automatic requests.
    public mutating func recordRequest(version: String, at date: Date) {
        lastVersion = version
        lastRequest = date
        completions = 0
    }
}
