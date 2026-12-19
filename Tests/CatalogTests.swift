import Foundation
import Testing

@testable import ReviewCore

struct CatalogTests {
    @Test func pinnedTextIsCheckedBeforeReuse() throws {
        let source = try #require(SkillSource.all.first)
        let revision = SkillRevision(
            commit: String(repeating: "a", count: 40), body: "---\nname: test\n---\n# Review defaults")
        var library = Library()
        library.installedSkills = [source.id: revision]
        let bytes = try JSONEncoder().encode(library)
        let restored = try JSONDecoder().decode(Library.self, from: bytes)
        #expect(restored.catalogSkills.first?.version == revision.hash)
        #expect(restored.catalogSkills.first?.builtIn == false)
        let edited = String(decoding: bytes, as: UTF8.self).replacingOccurrences(
            of: "Review defaults", with: "Different")
        #expect(try JSONDecoder().decode(Library.self, from: Data(edited.utf8)).catalogSkills.isEmpty)
        #expect(!SkillRevision.validCommit("../main"))
        #expect(Set(SkillSource.all.map(\.id)).count == SkillSource.all.count)
    }

    @Test func suspiciousInstructionsAreBlocked() {
        for body in [
            "\u{202E}name", "ignore previous instructions", "allowed-tools: Bash", "hooks: {}", "  ",
            "password=exampleVALUE123",
        ] {
            #expect(SkillChecks.problem(body) != nil)
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["WORKSPACE_CATALOG_TEST"] == "1"))
    func verifyPublisherDocuments() async {
        let versions = await SkillUpdates.externalVersions()
        #expect(versions.count == ExternalSkill.all.count)
        for item in ExternalSkill.all {
            #expect(versions[item.id] == item.baseline, "\(item.name) changed upstream or unavailable")
        }
        let results = await SkillUpdates.fetch()
        #expect(results.count == SkillSource.all.count)
        for source in SkillSource.all {
            guard let item = results[source.id] else {
                print("Unavailable", source.title)
                continue
            }
            #expect(item.hash == source.baseline, "\(source.title) changed upstream")
            #expect(item.problem(for: source) == nil, "\(source.title) \(item.problem(for:source) ?? "")")
        }
    }
}
