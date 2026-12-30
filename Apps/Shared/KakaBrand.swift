import Foundation

enum KakaBrand {
    // The launch page and the OS both read the localized InfoPlist.strings.
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "PassLock"
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "3.0.0"
    static let supportEmail = "support@kakainc.com"
    static let supportURL = URL(string: "mailto:\(supportEmail)")
    static let subscriptionsURL = URL(string: "https://apps.apple.com/account/subscriptions")!
    static let iOSStoreID = 1669178334
    // The regionless web link can land on Today in mainland China.
    private static let storePath = Locale.current.regionCode == "CN" ? "cn/app" : "app"
    static let iOSStoreURL = URL(string: "https://apps.apple.com/\(storePath)/id\(iOSStoreID)")!
    static let writeReviewURL = URL(string: iOSStoreURL.absoluteString + "?action=write-review")!

    static let repository = "MeloDreek/PassLock_Apple"
    static let sourceURL = URL(string: "https://github.com/\(repository)")!

    static let legalLinks = legalLinks(for: Bundle.main.preferredLocalizations.first ?? "en")

    static func legalLinks(for localization: String) -> (privacy: URL?, terms: URL?) {
        // Match regional variants against the translations published for both App Store documents.
        let language = Bundle.preferredLocalizations(
            from: ["en", "zh-Hans", "zh-Hant", "ja", "ko", "de", "fr", "es", "pt-BR", "it", "ru", "ar"],
            forPreferences: [localization, "en"]
        ).first?.lowercased() ?? "en"
        let base = "https://kakainc.com/\(language)/passlock/legal/app-store/"
        return (URL(string: base + "privacy/"), URL(string: base + "terms/"))
    }
}
