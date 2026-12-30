import SwiftUI

/// Local discovery only. A service suggests a label, never an enrollment key,
/// a destination URL, or overrides for the parameters inside a QR code.
struct KakaAuthenticatorService: Identifiable {
    let id: String
    let name: String
    let domain: String
    private let aliases: String

    private init(_ id: String, _ name: String, _ domain: String, _ aliases: String = "") {
        self.id = id
        self.name = name
        self.domain = domain
        self.aliases = aliases
    }

    func matches(_ term: String) -> Bool {
        name.localizedCaseInsensitiveContains(term) ||
            domain.localizedCaseInsensitiveContains(term) ||
            aliases.localizedCaseInsensitiveContains(term)
    }

    static let popular: [Self] = [
        .init("google", "Google", "google.com", "gmail.com youtube 谷歌 谷歌邮箱"),
        .init("microsoft", "Microsoft", "microsoft.com", "outlook.com hotmail live.com xbox office 365 微软"),
        .init("github", "GitHub", "github.com", "git hub"),
        .init("instagram", "Instagram", "instagram.com", "meta insta"),
        .init("facebook", "Facebook", "facebook.com", "meta 脸书 臉書"),
        .init("chatgpt", "ChatGPT", "chatgpt.com", "openai.com chat gpt"),
        .init("discord", "Discord", "discord.com", "discordapp"),
        .init("amazon", "Amazon", "amazon.com", "亚马逊"),
        .init("x", "X", "x.com", "twitter.com 推特"),
        .init("paypal", "PayPal", "paypal.com", "贝宝 貝寶"),
        .init("dropbox", "Dropbox", "dropbox.com", "drop box"),
        .init("slack", "Slack", "slack.com")
    ]

    static let more: [Self] = [
        .init("1password", "1Password", "1password.com"),
        .init("500px", "500px", "500px.com"),
        .init("activision", "Activision", "activision.com"),
        .init("airtable", "Airtable", "airtable.com"),
        .init("alibabacloud", "Alibaba Cloud", "aliyun.com", "阿里云 阿里雲"),
        .init("anydesk", "AnyDesk", "anydesk.com"),
        .init("asana", "Asana", "asana.com"),
        .init("asus", "ASUS", "asus.com"),
        .init("atlassian", "Atlassian", "atlassian.com", "jira confluence"),
        .init("autodesk", "Autodesk", "autodesk.com"),
        .init("aws", "AWS", "aws.amazon.com", "amazon web services 亚马逊云"),
        .init("backblaze", "Backblaze", "backblaze.com"),
        .init("basecamp", "Basecamp", "basecamp.com"),
        .init("binance", "Binance", "binance.com"),
        .init("bitbucket", "Bitbucket", "bitbucket.org", "atlassian"),
        .init("bitwarden", "Bitwarden", "bitwarden.com"),
        .init("box", "Box", "box.com"),
        .init("buffer", "Buffer", "buffer.com"),
        .init("buymeacoffee", "Buy Me a Coffee", "buymeacoffee.com"),
        .init("calendly", "Calendly", "calendly.com"),
        .init("canva", "Canva", "canva.com", "可画"),
        .init("clickup", "ClickUp", "clickup.com"),
        .init("cloudflare", "Cloudflare", "cloudflare.com"),
        .init("codeberg", "Codeberg", "codeberg.org"),
        .init("coinbase", "Coinbase", "coinbase.com"),
        .init("coursera", "Coursera", "coursera.org"),
        .init("dashlane", "Dashlane", "dashlane.com"),
        .init("datadog", "Datadog", "datadoghq.com"),
        .init("deepl", "DeepL", "deepl.com"),
        .init("digitalocean", "DigitalOcean", "digitalocean.com"),
        .init("discogs", "Discogs", "discogs.com"),
        .init("docker", "Docker", "docker.com"),
        .init("docusign", "Docusign", "docusign.com"),
        .init("ea", "EA", "ea.com", "electronic arts"),
        .init("ebay", "eBay", "ebay.com", "易趣"),
        .init("elastic", "Elastic", "elastic.co"),
        .init("epicgames", "Epic Games", "epicgames.com", "fortnite"),
        .init("etsy", "Etsy", "etsy.com"),
        .init("evernote", "Evernote", "evernote.com"),
        .init("expo", "Expo", "expo.dev"),
        .init("faceit", "FACEIT", "faceit.com"),
        .init("fandom", "Fandom", "fandom.com"),
        .init("fastly", "Fastly", "fastly.com"),
        .init("figma", "Figma", "figma.com"),
        .init("filen", "Filen", "filen.io"),
        .init("gitlab", "GitLab", "gitlab.com"),
        .init("gmx", "GMX", "gmx.com"),
        .init("godaddy", "GoDaddy", "godaddy.com"),
        .init("gog", "GOG", "gog.com"),
        .init("grammarly", "Grammarly", "grammarly.com"),
        .init("heroku", "Heroku", "heroku.com"),
        .init("hetzner", "Hetzner", "hetzner.com"),
        .init("homeassistant", "Home Assistant", "home-assistant.io", "home assistant"),
        .init("hootsuite", "Hootsuite", "hootsuite.com"),
        .init("hostinger", "Hostinger", "hostinger.com"),
        .init("huaweicloud", "Huawei Cloud", "huaweicloud.com", "华为云 華為雲"),
        .init("hubspot", "HubSpot", "hubspot.com"),
        .init("huggingface", "Hugging Face", "huggingface.co"),
        .init("humblebundle", "Humble Bundle", "humblebundle.com"),
        .init("ibmcloud", "IBM Cloud", "cloud.ibm.com"),
        .init("intercom", "Intercom", "intercom.com"),
        .init("intuit", "Intuit", "intuit.com"),
        .init("itchio", "itch.io", "itch.io"),
        .init("jetbrains", "JetBrains", "jetbrains.com"),
        .init("keeper", "Keeper", "keepersecurity.com"),
        .init("kick", "Kick", "kick.com"),
        .init("kickstarter", "Kickstarter", "kickstarter.com"),
        .init("kofi", "Ko-fi", "ko-fi.com"),
        .init("lastpass", "LastPass", "lastpass.com"),
        .init("leetcode", "LeetCode", "leetcode.com"),
        .init("letterboxd", "Letterboxd", "letterboxd.com"),
        .init("lichess", "Lichess", "lichess.org"),
        .init("linkedin", "LinkedIn", "linkedin.com", "领英 領英"),
        .init("linktree", "Linktree", "linktr.ee"),
        .init("linode", "Linode", "linode.com"),
        .init("mailchimp", "Mailchimp", "mailchimp.com"),
        .init("mastodon", "Mastodon", "joinmastodon.org"),
        .init("mega", "MEGA", "mega.io"),
        .init("mongodb", "MongoDB", "mongodb.com"),
        .init("mozilla", "Mozilla", "firefox.com", "firefox"),
        .init("namecheap", "Namecheap", "namecheap.com"),
        .init("netlify", "Netlify", "netlify.com"),
        .init("newegg", "Newegg", "newegg.com"),
        .init("nexusmods", "Nexus Mods", "nexusmods.com"),
        .init("ngrok", "ngrok", "ngrok.com"),
        .init("nintendo", "Nintendo", "nintendo.com", "任天堂"),
        .init("nordaccount", "Nord Account", "nordaccount.com", "nordvpn"),
        .init("notion", "Notion", "notion.so", "notion.com"),
        .init("nuget", "NuGet", "nuget.org"),
        .init("nvidia", "NVIDIA", "nvidia.com", "英伟达 輝達"),
        .init("obsidian", "Obsidian", "obsidian.md"),
        .init("okx", "OKX", "okx.com"),
        .init("paddle", "Paddle", "paddle.com"),
        .init("patreon", "Patreon", "patreon.com"),
        .init("pixiv", "pixiv", "pixiv.net"),
        .init("playstation", "PlayStation", "playstation.com", "sony psn 索尼"),
        .init("plex", "Plex", "plex.tv"),
        .init("postman", "Postman", "postman.com"),
        .init("proton", "Proton", "proton.me", "protonmail"),
        .init("pypi", "PyPI", "pypi.org"),
        .init("qnap", "QNAP", "qnap.com"),
        .init("railway", "Railway", "railway.app"),
        .init("razer", "Razer", "razer.com"),
        .init("reddit", "Reddit", "reddit.com"),
        .init("render", "Render", "render.com"),
        .init("revenuecat", "RevenueCat", "revenuecat.com"),
        .init("roblox", "Roblox", "roblox.com"),
        .init("rockstargames", "Rockstar Games", "rockstargames.com", "rockstar games"),
        .init("rubygems", "RubyGems", "rubygems.org"),
        .init("salesforce", "Salesforce", "salesforce.com", "sales force"),
        .init("samsung", "Samsung", "samsung.com", "三星"),
        .init("sentry", "Sentry", "sentry.io"),
        .init("shopify", "Shopify", "shopify.com"),
        .init("sketch", "Sketch", "sketch.com"),
        .init("snapchat", "Snapchat", "snapchat.com"),
        .init("soundcloud", "SoundCloud", "soundcloud.com"),
        .init("square", "Square", "squareup.com"),
        .init("squarespace", "Squarespace", "squarespace.com"),
        .init("stripe", "Stripe", "stripe.com"),
        .init("substack", "Substack", "substack.com"),
        .init("supabase", "Supabase", "supabase.com"),
        .init("surfshark", "Surfshark", "surfshark.com"),
        .init("synology", "Synology", "synology.com", "群晖 群暉"),
        .init("teamviewer", "TeamViewer", "teamviewer.com"),
        .init("tesla", "Tesla", "tesla.com", "特斯拉"),
        .init("ticktick", "TickTick", "ticktick.com"),
        .init("tiktok", "TikTok", "tiktok.com", "tik tok"),
        .init("todoist", "Todoist", "todoist.com"),
        .init("tradingview", "TradingView", "tradingview.com"),
        .init("trello", "Trello", "trello.com"),
        .init("tresorit", "Tresorit", "tresorit.com"),
        .init("tumblr", "Tumblr", "tumblr.com"),
        .init("tuta", "Tuta", "tuta.com"),
        .init("twilio", "Twilio", "twilio.com"),
        .init("twitch", "Twitch", "twitch.tv", "twitch.tv"),
        .init("uber", "Uber", "uber.com"),
        .init("ubiquiti", "Ubiquiti", "ui.com"),
        .init("ubisoft", "Ubisoft", "ubisoft.com", "育碧"),
        .init("unity", "Unity", "unity.com"),
        .init("upwork", "Upwork", "upwork.com"),
        .init("vimeo", "Vimeo", "vimeo.com"),
        .init("vk", "VK", "vk.com"),
        .init("vultr", "Vultr", "vultr.com"),
        .init("webflow", "Webflow", "webflow.com"),
        .init("wetransfer", "WeTransfer", "wetransfer.com"),
        .init("wikipedia", "Wikipedia", "wikipedia.org"),
        .init("wise", "Wise", "wise.com"),
        .init("wix", "Wix", "wix.com"),
        .init("wordpresscom", "WordPress.com", "wordpress.com", "wordpress"),
        .init("xero", "Xero", "xero.com"),
        .init("yahoo", "Yahoo", "yahoo.com", "yahoo mail 雅虎"),
        .init("zapier", "Zapier", "zapier.com"),
        .init("zendesk", "Zendesk", "zendesk.com"),
        .init("zoho", "Zoho", "zoho.com"),
        .init("zoom", "Zoom", "zoom.us")
    ]
}

extension KakaAuthenticatorService {
    // Presentation only. Never use a logo match to decide whether to fill a password.
    private static let marks: [String: String] = {
        var marks = Dictionary(uniqueKeysWithValues: (popular + more).map { ($0.domain, $0.id) })
        for domain in ["apple.com", "icloud.com", "account.apple.com", "appleid.apple.com", "idmsa.apple.com"] {
            marks[domain] = "apple"
        }
        for domain in ["accounts.google.com", "gmail.com", "mail.google.com"] {
            marks[domain] = "google"
        }
        for domain in ["login.live.com", "login.microsoftonline.com", "account.microsoft.com", "outlook.com"] {
            marks[domain] = "microsoft"
        }
        marks["openai.com"] = "chatgpt"
        marks["auth.openai.com"] = "chatgpt"
        marks["twitter.com"] = "x"
        return marks
    }()

    static func logoID(for host: String) -> String? {
        marks[host] ?? (host.hasPrefix("www.") ? marks[String(host.dropFirst(4))] : nil)
    }

    // Directory search includes partial and shared terms such as “meta”.
    // Only exact issuer labels or known hosts can identify an account's logo.
    private static let issuerMarks: [String: String] = {
        var labels = [
            "amazon web services": "aws", "gmail": "google", "google accounts": "google",
            "microsoft account": "microsoft", "openai": "chatgpt", "protonmail": "proton",
            "twitter": "x", "notion.com": "notion"
        ]
        for service in popular + more {
            labels[service.name.lowercased()] = service.id
            labels[service.id] = service.id
        }
        return labels
    }()

    static func logoID(forIssuer issuer: String) -> String? {
        let label = issuer.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").lowercased()
        return issuerMarks[label] ?? logoID(for: label)
    }
}

struct KakaServiceLogo: View {
    let id: String
    let size: CGFloat

    init(service: KakaAuthenticatorService, size: CGFloat) {
        self.init(id: service.id, size: size)
    }

    init(id: String, size: CGFloat) {
        self.id = id
        self.size = size
    }

    private var logo: Image { Image("Authenticator-" + id) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        ZStack {
            if id == "apple" {
                Color.white
                Image(systemName: "applelogo").resizable().scaledToFit()
                    .foregroundColor(.black).padding(size * 0.18)
            } else if id == "instagram" {
                RadialGradient(colors: [.yellow, .orange, .pink, .purple],
                               center: .bottomLeading, startRadius: 0, endRadius: size * 1.1)
                logo.renderingMode(.template).resizable().scaledToFit()
                    .foregroundColor(.white).padding(size * 0.13)
            } else {
                Color.white
                logo.renderingMode(.original).resizable().scaledToFit().padding(size * 0.16)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape).overlay(shape.strokeBorder(.black.opacity(0.08), lineWidth: 0.6))
        .accessibilityHidden(true)
    }
}

struct KakaWebsiteLogo<Fallback: View>: View {
    let host: String
    let thumbnail: Data?
    let size: CGFloat
    var fullBleed = false
    @ViewBuilder let fallback: () -> Fallback

    var body: some View {
        if let id = KakaAuthenticatorService.logoID(for: host) {
            if fullBleed {
                KakaVaultBrand(id: id)
                    .frame(width: size, height: size)
                    .accessibilityHidden(true)
            } else {
                KakaServiceLogo(id: id, size: size)
            }
        } else if let thumbnail, let image = Self.decode(thumbnail) {
            let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            if fullBleed {
                image.resizable().scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(shape)
                    .accessibilityHidden(true)
            } else {
                image.resizable().scaledToFit().padding(size * 0.09)
                    .frame(width: size, height: size)
                    .background(.white).clipShape(shape)
                    .overlay(shape.strokeBorder(.black.opacity(0.08), lineWidth: 0.6))
                    .accessibilityHidden(true)
            }
        } else {
            fallback()
        }
    }

    private static func decode(_ data: Data) -> Image? {
        #if os(macOS)
        NSImage(data: data).map { Image(nsImage: $0) }
        #else
        UIImage(data: data).map { Image(uiImage: $0) }
        #endif
    }
}

/// Unpadded vector artwork. Keep the entire mark visible for non-square brands.
private struct KakaVaultBrand: View {
    let id: String
    @Environment(\.colorScheme) private var scheme

    // These single-color assets have dark ink and no intrinsic background.
    private static let darkMarks: Set<String> = [
        "500px", "activision", "amazon", "asus", "autodesk", "aws", "basecamp", "buffer",
        "buymeacoffee", "chatgpt", "dashlane", "deepl", "discogs", "ea", "epicgames", "expo",
        "filen", "github", "jetbrains", "keeper", "kick", "letterboxd", "lichess", "linktree",
        "mailchimp", "mozilla", "ngrok", "okx", "patreon", "paddle", "railway", "razer",
        "render", "roblox", "snapchat", "square", "squarespace", "teamviewer", "tradingview",
        "uber", "ubisoft", "unity", "wikipedia", "wise", "wordpresscom", "x", "zendesk"
    ]

    var body: some View {
        if id == "apple" {
            Image(systemName: "applelogo").resizable().scaledToFit().foregroundStyle(.primary)
        } else {
            let template = scheme == .dark && Self.darkMarks.contains(id)
            Image("Authenticator-" + id)
                .renderingMode(template ? .template : .original)
                .resizable().scaledToFit().foregroundStyle(.primary)
        }
    }
}
