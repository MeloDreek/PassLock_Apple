import Foundation
import ImageIO
import KakaAutoFillKit
import UniformTypeIdentifiers

/// Only the host app fetches icons, and only for visible, saved websites.
public actor KakaWebsiteIcons {
    public static let shared = KakaWebsiteIcons()
    public static let preference = "PassLock.v3.downloadWebsiteIcons"
    public static let defaultEnabled = true

    public static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        guard defaults.object(forKey: preference) != nil else { return defaultEnabled }
        return defaults.bool(forKey: preference)
    }

    private let store = KakaFillStore()
    private var generation: UUID?
    private var eligible = Set<String>()
    private var pending: [String: Task<Data?, Never>] = [:]
    private var retryAfter: [String: Date] = [:]
    private var images: [String: Data] = [:]
    private var lastReset = Date()
    private var enabled: Bool { Self.isEnabled() }

    public func attach(to publication: UUID, hosts: Set<String>) {
        guard enabled, generation != publication else { return }
        generation = publication
        eligible = hosts
        let existing = store.thumbnails(for: publication)
        images.merge(existing) { current, _ in current }
        if existing.isEmpty { publish() }
    }

    public func disable() {
        pending.values.forEach { $0.cancel() }
        pending.removeAll()
        images.removeAll()
        retryAfter.removeAll()
        generation = nil
        eligible.removeAll()
        store.clearThumbnails()
    }

    private func publish() {
        guard enabled, let generation else { return }
        var thumbnails: [String: Data] = [:]
        var budget = 950_000
        for (host, image) in images where eligible.contains(host) {
            budget -= image.count + host.utf8.count + 64
            if budget < 0 { break }
            thumbnails[host] = image
        }
        try? store.publishThumbnails(thumbnails, for: generation)
    }

    public func thumbnail(for host: String) async -> Data? {
        guard enabled, !Task.isCancelled, Self.canFetch(host) else { return nil }
        if Date().timeIntervalSince(lastReset) > 7 * 86400 {
            images.removeAll()
            lastReset = Date()
        }
        if let image = images[host] { return image }
        if let next = retryAfter[host], next > Date() { return nil }
        if let task = pending[host] { return await task.value }
        let task = Task { await Self.fetch(host) }
        pending[host] = task
        let result = await task.value
        guard pending[host] == task else { return nil }
        pending[host] = nil
        guard enabled else { return nil }
        if let result {
            if images.count >= 160, let first = images.keys.first { images[first] = nil }
            images[host] = result
            if eligible.contains(host) { publish() }
        } else {
            retryAfter = retryAfter.filter { $0.value > Date() }
            retryAfter[host] = Date().addingTimeInterval(600)
        }
        return result
    }

    // Require a normalized DNS name. Never carry a saved path, query, port or
    // URL credentials into a request. Skip literals and local/reserved names.
    static func canFetch(_ host: String) -> Bool {
        guard KakaFillHost.normalize(host) == host, host.contains("."),
              let suffix = host.split(separator: ".").last, suffix.count >= 2,
              suffix.allSatisfy({ $0.isLetter }) || suffix.hasPrefix("xn--") else { return false }
        return !["local", "localhost", "internal", "lan", "home", "corp", "test", "example",
                 "invalid", "onion", "arpa"].contains(suffix)
    }

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 4
        config.timeoutIntervalForResource = 6
        return URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
    }()

    private static func fetch(_ host: String) async -> Data? {
        guard let base = URL(string: "https://" + host + "/") else { return nil }
        let standard = ["apple-touch-icon.png", "favicon.ico", "favicon.png"].map { base.appendingPathComponent($0) }
        do {
            for url in standard {
                if let bytes = try await read(url), let png = thumbnailPNG(bytes) { return png }
            }
            // Some sites keep every icon under a versioned or nested asset path.
            // Read only the start of the public homepage. Never execute web content.
            if let head = try await read(base, html: true) {
                let candidates = declaredIcons(in: String(decoding: head, as: UTF8.self), base: base)
                for url in candidates.lazy.filter({ !standard.contains($0) }).prefix(2) {
                    if let bytes = try await read(url), let png = thumbnailPNG(bytes) { return png }
                }
            }
        } catch { return nil }
        return nil
    }

    private static func read(_ url: URL, html: Bool = false) async throws -> Data? {
        try Task.checkCancellation()
        let (bytes, response) = try await session.bytes(from: url)
        defer { bytes.task.cancel() }
        let limit = html ? 64 * 1024 : 512 * 1024
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.url == url,
              html ? response.mimeType == "text/html" : response.expectedContentLength <= limit else { return nil }
        var data = Data()
        for try await byte in bytes {
            if data.count == limit { return html ? data : nil }
            data.append(byte)
        }
        return data
    }

    static func declaredIcons(in page: String, base: URL) -> [URL] {
        let head = String(page.prefix(upTo: page.range(of: "</head", options: .caseInsensitive)?.lowerBound ?? page.endIndex))
        guard let links = try? NSRegularExpression(pattern: #"(?i)<link\s[^>]{1,1024}>"#),
              let attributes = try? NSRegularExpression(pattern: #"(?i)\s(rel|href|sizes)\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)"#)
        else { return [] }
        let span = NSRange(head.startIndex..., in: head)
        var icons: [(URL, Int)] = []
        for tag in links.matches(in: head, range: span).prefix(96) {
            var fields: [String: String] = [:]
            for attr in attributes.matches(in: head, range: tag.range) {
                let name = (head as NSString).substring(with: attr.range(at: 1)).lowercased()
                let value = (head as NSString).substring(with: attr.range(at: 2))
                fields[name] = value.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            }
            guard let rel = fields["rel"]?.lowercased(),
                  ["apple-touch-icon", "apple-touch-icon-precomposed", "icon", "shortcut icon"].contains(rel),
                  let href = fields["href"], !href.contains("\\"),
                  let absolute = URL(string: href, relativeTo: base)?.absoluteURL,
                  var parts = URLComponents(url: absolute, resolvingAgainstBaseURL: false),
                  parts.scheme == "https", parts.host?.lowercased() == base.host,
                  parts.user == nil, parts.password == nil, parts.port == nil else { continue }
            parts.query = nil
            parts.fragment = nil
            guard let url = parts.url, ["ico", "png", "jpg", "jpeg", "webp"].contains(url.pathExtension.lowercased()),
                  !icons.contains(where: { $0.0 == url }) else { continue }
            let pixels = fields["sizes"].flatMap { Int($0.prefix(while: { $0.isNumber })) } ?? 0
            icons.append((url, rel.hasPrefix("apple") ? 256 : min(192, pixels)))
        }
        return icons.sorted { $0.1 > $1.1 }.map(\.0)
    }

    // Strip metadata, reject documents and rasterize only a small, square-ish frame.
    static func thumbnailPNG(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String?,
              [UTType.png, .ico, .jpeg, .webP, .gif].contains(where: { $0.identifier == type }) else { return nil }
        var best: (index: Int, size: Int)?
        for i in 0..<min(CGImageSourceGetCount(source), 16) {
            guard let info = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any],
                  let w = info[kCGImagePropertyPixelWidth] as? Int, let h = info[kCGImagePropertyPixelHeight] as? Int,
                  (16...1024).contains(w), (16...1024).contains(h), max(w, h) <= min(w, h) * 2 else { continue }
            if min(w, h) > (best?.size ?? 0) { best = (i, min(w, h)) }
        }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceThumbnailMaxPixelSize: 96] as CFDictionary
        let output = NSMutableData()
        guard let best, let image = CGImageSourceCreateThumbnailAtIndex(source, best.index, options),
              let dest = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? output as Data : nil
    }
}
