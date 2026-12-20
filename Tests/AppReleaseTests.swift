import Foundation
import Testing

@testable import ReviewCore

struct AppReleaseTests {
    private func check(_ tag: String, draft: Bool = false, preview: Bool = false) throws -> AppRelease? {
        let data = try JSONSerialization.data(withJSONObject: [
            "tag_name": tag, "draft": draft, "prerelease": preview, "body": "Untrusted release notes",
            "html_url": "https://example.org",
        ])
        return try AppRelease.update(from: data, installed: "1.9.0")
    }

    @Test func comparesNumericVersionsAndPinsThePrompt() throws {
        let release = try #require(try check("v1.10.0"))
        #expect(
            release.url.absoluteString == "https://github.com/AyoParadis/security-workspace-macos/releases/tag/v1.10.0")
        #expect(release.prompt.contains("v1.10.0"))
        #expect(!release.prompt.contains("Untrusted"))
        #expect(try check("1.9.1") != nil)
        #expect(try check("v1.9") == nil)
        #expect(try check("1.9.0") == nil)
        #expect(try check("1.8.99") == nil)
    }

    @Test func rejectsUnpublishedAndUnexpectedTags() {
        #expect(throws: Error.self) { try check("v2.0.0", draft: true) }
        #expect(throws: Error.self) { try check("v2.0.0", preview: true) }
        for tag in ["v2.0.0-beta", "v2..1", "v2.0.0/other", "2.0.0\nother", "v2.-1.0", ""] {
            #expect(throws: Error.self) { try check(tag) }
        }
    }
}
