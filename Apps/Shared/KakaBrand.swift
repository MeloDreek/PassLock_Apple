import Foundation

enum KakaBrand {
    // The launch page and the OS both read the localized InfoPlist.strings.
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "PassLock"
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "3.0.0"
    static let supportEmail = "support@kakainc.com"
    static let supportURL = URL(string: "mailto:\(supportEmail)")
    static let subscriptionsURL = URL(string: "https://apps.apple.com/account/subscriptions")!
    static let iOSStoreID = 1669178334
    static let iOSStoreURL = URL(string: "https://apps.apple.com/app/id\(iOSStoreID)")!
    static let writeReviewURL = URL(string: "https://apps.apple.com/app/id\(iOSStoreID)?action=write-review")!

    static let repository = "MeloDreek/PassLock_Apple"
    static let sourceURL = URL(string: "https://github.com/\(repository)")!

    /// Keep the original policy and service terms from PassLock 2 until the 3.0 documents are published.
    static let legalLinks: (privacy: URL?, terms: URL?) = {
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        if language.hasPrefix("zh-Hans") {
            return (URL(string: "https://www.yuque.com/mmws/cn/il4zk2nm4qdi9iub"),
                    URL(string: "https://www.yuque.com/mmws/cn/gw79celgk3m210c3"))
        }
        if language.hasPrefix("zh-Hant") || language == "zh-HK" {
            return (URL(string: "https://passlock.notion.site/3987f78d7ec04f5684ce14ebcc02c825?pvs=4"),
                    URL(string: "https://passlock.notion.site/75b9ab7eced44a8db58608ada8fbea1b?pvs=4"))
        }
        return (URL(string: "https://passlock.notion.site/Privacy-Policy-b0432d522e7145839ce17efa0b75cf3c?pvs=4"),
                URL(string: "https://passlock.notion.site/Terms-of-Service-ccd0ca69a9b347a8ab8055bc8471e97a?pvs=4"))
    }()
}
