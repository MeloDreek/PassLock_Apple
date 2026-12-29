import Foundation
import ImageIO
import KakaAutoFillKit
@testable import PassLockKit
import UniformTypeIdentifiers
import XCTest

final class KakaWebsiteIconTests: XCTestCase {
    func testDownloadsDefaultToOnAndRespectSavedChoices() throws {
        let suite = "PassLock.WebsiteIcons.Tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertTrue(KakaWebsiteIcons.isEnabled(in: defaults))
        XCTAssertNil(defaults.object(forKey: KakaWebsiteIcons.preference))
        defaults.set(false, forKey: KakaWebsiteIcons.preference)
        XCTAssertFalse(KakaWebsiteIcons.isEnabled(in: defaults))
        defaults.set(true, forKey: KakaWebsiteIcons.preference)
        XCTAssertTrue(KakaWebsiteIcons.isEnabled(in: defaults))
    }

    func testOnlyNormalizedHostnamesAreCandidates() throws {
        let host = try XCTUnwrap(KakaFillHost.normalize("https://login.example.com:8080/sign-in?secret=unused#fragment"))
        XCTAssertEqual(host, "login.example.com")
        XCTAssertTrue(KakaWebsiteIcons.canFetch(host))
        for raw in ["login", "localhost", "a.local", "127.0.0.1", "::1", "site.internal",
                    "domain.test", "example.com:8443", "https://example.com", "example.com/path",
                    "user@example.com", "example.com?q=1", "foo.example.com#user", "a.onion"] {
            XCTAssertFalse(KakaWebsiteIcons.canFetch(raw), raw)
        }
    }

    func testHomepageIconsStayOnTheOriginalSiteAndPreferLargerImages() throws {
        let base = try XCTUnwrap(URL(string: "https://login.example.com/"))
        let head = """
        <head><link rel="shortcut icon" href=/images/small.ico>
        <LINK sizes='96x96' href='images/large.png?v=2' rel=icon>
        <link href="https://login.example.com/logo.png#v" rel="apple-touch-icon">
        <link rel=icon href=//other.example.com/other.png>
        <link rel=icon href=http://login.example.com/plain.png>
        <link rel=icon href=https://user@login.example.com/secret.png>
        <link rel=icon href=https://login.example.com:1234/internal.png>
        <link rel=icon href=/images/large.png?again>
        <link rel=stylesheet href=/wrong.png></head>
        <link rel=icon href=/ignored.png>
        """
        XCTAssertEqual(KakaWebsiteIcons.declaredIcons(in: head, base: base).map(\.absoluteString), [
            "https://login.example.com/logo.png", "https://login.example.com/images/large.png",
            "https://login.example.com/images/small.ico"
        ])
    }

    func testIgnoresDocumentsAndOversizedOrNonIconImages() throws {
        XCTAssertNil(KakaWebsiteIcons.thumbnailPNG(Data("<html>Sign in</html>".utf8)))
        XCTAssertNil(KakaWebsiteIcons.thumbnailPNG(try image(1, 1)))
        XCTAssertNil(KakaWebsiteIcons.thumbnailPNG(try image(1025, 1025)))
        XCTAssertNil(KakaWebsiteIcons.thumbnailPNG(try image(200, 20)))
        let thumbnail = try XCTUnwrap(KakaWebsiteIcons.thumbnailPNG(try image(180, 180)))
        let source = try XCTUnwrap(CGImageSourceCreateWithData(thumbnail as CFData, nil))
        let output = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(output.width, 96)
        XCTAssertEqual(output.height, 96)
    }

    private func image(_ width: Int, _ height: Int) throws -> Data {
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                               bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let data = NSMutableData()
        let dest = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, try XCTUnwrap(context.makeImage()), nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return data as Data
    }
}
