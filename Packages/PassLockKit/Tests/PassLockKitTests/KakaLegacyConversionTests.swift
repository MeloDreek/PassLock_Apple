import Foundation
import XCTest
@testable import PassLockKit

final class KakaLegacyConversionTests: XCTestCase {
    private typealias Fields = [String: Any]
    private let current = "  6 0 2 1 9 8 e\u{301}🔐  "

    private func login() -> Fields {
        let versions: [Fields] = [
            ["passwordID": "a", "password": current, "createTime": 300.25, "deviceType": "iPhone"],
            ["passwordID": "b", "password": "older", "createTime": 350, "deviceType": "Mac"],
            ["passwordID": "c", "password": current, "createTime": 120]
        ]
        let site: Fields = ["recordWebId": "site", "host": "example.test", "scheme": "https",
                            "websiteUrl": "https://example.test:8443/login", "modifyTime": 205]
        let account: Fields = ["passwords": versions, "accountName": " user ", "websiteModel": site]
        return ["recordType": "recordType_family", "recordId": "item", "userID": "owner",
                "storageType": "password", "isCollection": true, "createDate": 100, "modifyDate": 401,
                "customTitle": "Example", "notes": "備註\nملاحظة ", "passwordModel": account]
    }

    private func convert(_ record: Fields) throws -> KakaItem {
        try KakaLegacyConversion.convert(record) { _ in
            XCTFail("Unexpected image lookup")
            throw KakaVaultError.invalidItem
        }
    }

    func testLoginPreservesExactContentAndOrderAcrossSaveAndEdit() throws {
        let item = try convert(login())
        XCTAssertEqual(item.kind, .login)
        XCTAssertEqual(item.account, " user ")
        XCTAssertEqual(item.note, "備註\nملاحظة ")
        XCTAssertTrue(item.favorite)
        XCTAssertEqual(item.title, "Example")
        XCTAssertEqual(item.createdAt.timeIntervalSince1970, 100)
        XCTAssertEqual(item.updatedAt.timeIntervalSince1970, 401)
        XCTAssertEqual(item.passwords.map(\.sourceDevice), ["iPhone", "Mac", nil])
        XCTAssertEqual(item.site, "https://example.test:8443/login")
        XCTAssertEqual(item.websites.first?.updatedAt.timeIntervalSince1970, 205)
        XCTAssertEqual(item.websites.first?.createdAt, item.createdAt)
        XCTAssertTrue(try XCTUnwrap(item.websites.first).createdAtIsEstimated)
        XCTAssertEqual(item.passwords.map { Data($0.password.utf8) }, [current, "older", current].map { Data($0.utf8) })
        XCTAssertEqual(item.passwords.map { $0.createdAt.timeIntervalSince1970 }, [300.25, 350, 120])
        XCTAssertEqual(item.passwords.map { $0.replacedAt?.timeIntervalSince1970 }, [nil, 300.25, 350])
        XCTAssertEqual(Set(item.passwords.map(\.id)).count, 3)
        let vault = try KakaVaultDocument(id: UUID(), importedItems: [item])
        let key = Data(repeating: 1, count: 32)
        let archive = try KakaVaultArchive.create(id: vault.id, keyData: key).updating(vault)
        var reopened = try KakaVaultArchive.open(archive.bytes, keyData: key).document
        XCTAssertEqual(reopened, vault)
        XCTAssertEqual(reopened.autoFillEntries.first?.hosts, ["example.test"])
        var edit = try XCTUnwrap(reopened.items.first)
        edit.password = "next"
        try reopened.save(edit, at: Date(timeIntervalSince1970: 500))
        XCTAssertEqual(reopened.items.first?.history.map(\.id), item.passwords.map(\.id))
        XCTAssertEqual(reopened.items.first?.history.first?.replacedAt?.timeIntervalSince1970, 500)
    }

    func testIDsUseOwnerVaultAndRecordNotTransportOrDisplayFields() throws {
        var record = login()
        let first = try convert(record)
        record["isSyncCloud"] = true
        XCTAssertEqual(try convert(record), first)
        record["customTitle"] = "Renamed"
        record["modifyDate"] = 800
        XCTAssertEqual(try convert(record).id, first.id)
        for key in ["recordType", "userID", "recordId"] {
            var alternate = record
            alternate[key] = key == "recordType" ? "recordType_other" : "other"
            let item = try convert(alternate)
            XCTAssertNotEqual(item.id, first.id)
            XCTAssertNotEqual(item.currentPassword?.id, first.currentPassword?.id)
            XCTAssertNotEqual(item.websites.first?.id, first.websites.first?.id)
        }
        record["userID"] = nil
        let offline = try convert(record)
        record["userID"] = ""
        XCTAssertEqual(try convert(record), offline)
        XCTAssertNotEqual(offline.id, first.id)
        XCTAssertNotEqual(KakaLegacyConversion.stableID(["a", "b:c"]), KakaLegacyConversion.stableID(["a:b", "c"]))
    }

    func testHistoricalGapsUseStableEstimatesAndPreserveRepeatedValues() throws {
        var record = login()
        record.removeValue(forKey: "customTitle")
        var versions: [Fields] = [["password": "same"], ["password": "same", "createTime": 0]]
        var account: Fields = ["accountName": "u", "passwords": versions,
                               "websiteModel": ["host": "example.test", "scheme": "https"]]
        record["passwordModel"] = account
        let before = try convert(record)
        XCTAssertEqual(before.title, "u")
        XCTAssertEqual(before.site, "https://example.test")
        XCTAssertEqual(before.passwords.map(\.createdAt), [before.createdAt, before.createdAt])
        XCTAssertTrue(before.passwords.allSatisfy(\.createdAtIsEstimated))
        versions.insert(["password": "latest", "createTime": 900], at: 0)
        account["passwords"] = versions
        record["passwordModel"] = account
        let after = try convert(record)
        XCTAssertEqual(after.history.map(\.id), before.passwords.map(\.id))
        XCTAssertEqual(Set(after.passwords.map(\.id)).count, 3)
    }

    func testNotesAndOrderedPhotosValidateEveryReference() throws {
        var record: Fields = ["recordType": "recordType_company", "recordId": "photo", "storageType": "secretNotes",
                              "customTitle": "Notebook", "notes": "note", "isCollection": false, "modifyDate": 500]
        let note = try convert(record)
        XCTAssertEqual(note.kind, .note)
        XCTAssertEqual(note.note, "note")
        XCTAssertEqual(note.createdAt, note.updatedAt)
        record["storageType"] = "photoVault"
        XCTAssertThrowsError(try convert(record))
        record["assetIdArray"] = ["second", "first"]
        let image = try XCTUnwrap(Data(base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="))
        var calls: [String] = []
        let photos = try KakaLegacyConversion.convert(record) { calls.append($0); return image }
        XCTAssertEqual(photos.kind, .photos)
        XCTAssertEqual(calls, ["second", "first"])
        XCTAssertEqual(photos.attachments.map(\.data), [image, image])
        XCTAssertEqual(Set(photos.attachments.map(\.id)).count, 2)
        XCTAssertEqual(photos, try KakaLegacyConversion.convert(record) { _ in image })
        XCTAssertThrowsError(try KakaLegacyConversion.convert(record) { _ in Data([1]) })
        XCTAssertThrowsError(try KakaLegacyConversion.convert(record) { id in
            if id == "first" { throw KakaVaultError.unavailable }
            return image
        })
        XCTAssertThrowsError(try KakaLegacyConversion.convert(record) { _ in
            Data(repeating: 0, count: KakaAttachment.maxBytes + 1)
        })
        for invalid in [["same", "same"], ["../file"], ["path\\file"], [""], Array(repeating: "id", count: 13)] {
            record["assetIdArray"] = invalid
            XCTAssertThrowsError(try convert(record))
        }
    }

    func testRejectsMalformedOrUnsupportedRecordsWithoutDroppingHistory() throws {
        let malformed: Fields = ["recordType": "not-a-book", "recordId": "", "storageType": "allItem",
                                 "userID": 1, "isCollection": 1, "notes": false, "createDate": -1,
                                 "modifyDate": true, "assetIdArray": [1], "passwordModel": NSNull()]
        for (key, value) in malformed {
            var record = login()
            record[key] = value
            XCTAssertThrowsError(try convert(record), key)
        }
        var record = login()
        let versions: [Fields] = [["password": "new"], ["password": ""]]
        record["passwordModel"] = ["accountName": "u", "passwords": versions] as Fields
        XCTAssertThrowsError(try convert(record))
        record["storageType"] = "secretNotes"
        XCTAssertThrowsError(try convert(record))
    }

    func testSyntheticUIKitLocalAndCloudFixtures() throws {
        guard let path = ProcessInfo.processInfo.environment["PASSLOCK_FIXTURES"] else {
            throw XCTSkip("Private 2.7.0 compatibility fixtures are optional.")
        }
        let root = URL(fileURLWithPath: path)
        let reader = try KakaLegacyReader(keyData: Data(contentsOf: root.appendingPathComponent("Key/legacy-aes256.key")))
        func read(_ name: String) throws -> Data {
            try Data(contentsOf: root.appendingPathComponent("Fixtures").appendingPathComponent(name))
        }
        func fields(_ data: Data) throws -> Fields {
            try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? Fields)
        }
        var ids = Set<UUID>()
        var images = 0
        var cloud = 0
        for (index, book) in KakaLegacySource.books.enumerated() {
            for type in ["password", "secretNotes", "photoVault"] {
                let name = "\(book)/sample-\(index)-\(type).json"
                let local = try fields(reader.decryptJSON(read("Local/" + name)))
                func image(_ id: String) throws -> Data {
                    try reader.decryptAttachment(read("Local/\(book)/password_file/" + id))
                }
                let item = try KakaLegacyConversion.convert(local, image: image)
                XCTAssertTrue(ids.insert(item.id).inserted)
                XCTAssertEqual(item.favorite, index == 1)
                XCTAssertEqual(item.history.count, type == "password" ? 1 : 0)
                images += item.attachments.count
                if book == "recordType_family" {
                    let outer = try fields(read("Cloud/" + name))
                    let payload = try XCTUnwrap(outer["jsonDataKey"] as? String)
                    let remote = try fields(reader.decryptJSON(Data(payload.utf8)))
                    let copy = try KakaLegacyConversion.convert(remote, image: image)
                    XCTAssertTrue(copy == item)
                    cloud += 1
                }
            }
        }
        XCTAssertEqual(ids.count, 12)
        XCTAssertEqual(images, 12)
        XCTAssertEqual(cloud, 3)
    }
}
