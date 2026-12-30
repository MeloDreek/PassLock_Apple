import Foundation
import XCTest
@testable import PassLockKit

final class KakaItemEditorTests: XCTestCase {
    func testEveryTemplateRequiresTitleAndItsCoreContent() {
        let templates: [KakaKind: [KakaField]] = [
            .login: [.username, .password], .password: [.password], .email: [.email, .password],
            .note: [], .photos: [], .wifi: [.ssid, .password], .license: [.licenseKey],
            .card: [.number], .identity: [.number], .bank: [.number], .passport: [.number],
            .membership: [.number], .server: [.host], .api: [.token]
        ]
        XCTAssertEqual(Set(templates.keys), Set(KakaKind.allCases))
        for (kind, fields) in templates {
            XCTAssertEqual(kind.requiredEditorFields, fields, kind.rawValue)
            XCTAssertTrue(fields.allSatisfy(kind.fields.contains), kind.rawValue)
            var draft = KakaItem(kind: kind)
            draft.title = kind.rawValue
            XCTAssertFalse(draft.hasRequiredEditorContent, kind.rawValue)
            for field in fields { draft[field] = "sample" }
            if kind == .note {
                draft.note = " \n\t"
                XCTAssertFalse(draft.hasRequiredEditorContent)
                draft.note = "A private note"
            }
            if kind == .photos {
                draft.attachments = [KakaAttachment(name: "sample.jpg", data: Data([1]))]
            }
            XCTAssertTrue(draft.hasRequiredEditorContent, kind.rawValue)
            for field in fields {
                var incomplete = draft
                incomplete[field] = " \n\t"
                XCTAssertFalse(incomplete.hasRequiredEditorContent, "\(kind).\(field)")
            }
            draft.title = " \n\t"
            XCTAssertFalse(draft.hasRequiredEditorContent, kind.rawValue)
        }
    }

    func testWebsiteIsOptionalForSavingButRequiredForAutoFill() throws {
        XCTAssertEqual(KakaKind.allCases.filter(\.supportsPasswordAutoFill), [.login, .email])
        for kind in [KakaKind.login, .email] {
            var document = KakaVaultDocument()
            var item = KakaItem(kind: kind)
            item.title = "Example"
            item[kind == .login ? .username : .email] = "user@example.com"
            item.password = " secret "
            XCTAssertTrue(item.hasRequiredEditorContent)
            try document.save(item)
            XCTAssertTrue(document.autoFillEntries.isEmpty)
            var edit = document.items[0]
            edit[.website] = "example.com"
            try document.save(edit)
            XCTAssertEqual(document.autoFillEntries.first?.password, " secret ")
        }
    }

    func testIncompleteLoginCanStillRoundTripButNeedsCompletionWhenEditing() throws {
        var document = KakaVaultDocument()
        var item = KakaItem(kind: .login)
        item.title = "Imported"
        item.password = "previous"
        try document.save(item)
        let data = try JSONEncoder().encode(document)
        document = try JSONDecoder().decode(KakaVaultDocument.self, from: data)
        var edit = try XCTUnwrap(document.items.first)
        XCTAssertFalse(edit.hasRequiredEditorContent)
        edit[.username] = "user"
        XCTAssertTrue(edit.hasRequiredEditorContent)
        edit.password = "current"
        try document.save(edit)
        edit = document.items[0]
        edit.password = ""
        XCTAssertFalse(edit.history.isEmpty)
        XCTAssertFalse(edit.hasRequiredEditorContent)
    }
}
