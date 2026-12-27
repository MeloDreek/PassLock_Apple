import Foundation

/// Only the public product ID and the two-letter storefront region go to Lookup.
struct KakaStoreListing: Decodable {
    let trackId: Int
    let trackName: String
    let trackViewUrl: URL
    let artistName: String?
    let version: String
    let formattedPrice: String?
    let description: String?
    private let artworkUrl512: String?
    private let artworkUrl100: String?
    private let artworkUrl60: String?
    private let screenshotUrls: [String]?
    private let ipadScreenshotUrls: [String]?

    var icon: URL? {
        [artworkUrl512, artworkUrl100, artworkUrl60].compactMap { $0 }.compactMap(Self.imageURL).first
    }
    var phone: [URL] { (screenshotUrls ?? []).compactMap(Self.imageURL) }
    var tablet: [URL] { (ipadScreenshotUrls ?? []).compactMap(Self.imageURL) }

    private static func imageURL(_ value: String) -> URL? {
        guard let url = URL(string: value), url.scheme == "https",
              url.host?.hasSuffix(".mzstatic.com") == true else { return nil }
        return url
    }

    private struct KakaResponse: Decodable {
        let results: [KakaStoreListing]
    }

    static func load(region: String?, session: URLSession = .shared) async throws -> Self {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")!
        components.queryItems = [URLQueryItem(name: "id", value: String(KakaBrand.iOSStoreID))]
        if let region, region.count == 2 {
            components.queryItems?.append(URLQueryItem(name: "country", value: region.lowercased()))
        }
        guard let url = components.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpShouldHandleCookies = false
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let responseBody = try JSONDecoder().decode(KakaResponse.self, from: data)
        guard let app = responseBody.results.first(where: { $0.trackId == KakaBrand.iOSStoreID }),
              app.trackViewUrl.scheme == "https", app.trackViewUrl.host == "apps.apple.com",
              app.trackViewUrl.lastPathComponent == "id\(app.trackId)",
              !app.trackName.isEmpty else { throw URLError(.resourceUnavailable) }
        return app
    }
}
