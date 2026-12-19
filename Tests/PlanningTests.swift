import Foundation
import Testing

@testable import ReviewCore

struct PlanningTests {
    private func review() -> Review {
        Review(project: UUID(), name: "Example", modes: Area.allCases, ai: true, full: true)
    }

    @Test func groupingUsesUTF8BytesAndHonorsLocalFiles() {
        var run = review()
        run.localPaths = ["private.js"]
        let exact = String(repeating: "é", count: 45_000)
        func file(_ path: String, _ text: String = "x") -> SourceFile {
            SourceFile(path: path, text: text, hash: "test")
        }
        let files = [
            file("first.js"), file("exact.js", exact), file("large.js", exact + "x"),
            file("private.js"), file("findings.json"), file("last.js"),
        ]
        #expect(!files[1].requiresLocalReview)
        #expect(files[2].requiresLocalReview)
        let groups = ReviewGroups(files: files, review: run)
        #expect(groups.localCount == 2)
        #expect(groups.oversizedCount == 1)
        #expect(groups.chunks.map { $0.map(\.path) } == [["first.js"], ["exact.js"], ["last.js"]])
        let small = (0..<37).map { file("\($0).js") }
        #expect(ReviewGroups(files: small, review: run).chunks.map(\.count) == [18, 18, 1])
    }

    @Test func selectionKeepsImportedFindingsReadOnlyAndTasteOptional() throws {
        var run = review()
        let file = SourceFile(path: "list.js", text: "return items.length < 0;    \n", hash: "test")
        let findings = Checks.local(file, modes: Area.allCases)
        var imported = try #require(findings.first)
        imported.id = UUID()
        imported.confidence = "Reported"
        let taste = try #require(findings.first { $0.area == .taste })
        let shown = findings + [imported]
        let defaults = FixSelection(review: run, shown: shown, selected: [])
        #expect(defaults.targets.map(\.level) == [.moderate])
        #expect(defaults.byLevel[.moderate]?.count == 1)
        run.localPaths = [file.path]
        let local = FixSelection(review: run, shown: shown, selected: [])
        #expect(local.requiresAgent)
        #expect(local.byLevel[.moderate] == nil)
        #expect(local.byLevel[.taste] == [taste])
        let picked = FixSelection(review: run, shown: shown, selected: [taste.id, imported.id])
        #expect(picked.targets == [taste])
        #expect(!picked.requiresAgent)
        #expect(picked.byLevel.isEmpty)
    }

    @Test func skillsCloseWhenConsolidationStarts() {
        var run = review()
        #expect(run.acceptsSkills)
        run.status = .running
        run.stage = 2
        #expect(!run.acceptsSkills)
        run.stage = 0
        run.status = .cancelled
        #expect(!run.acceptsSkills)
    }

    @Test func githubRepositoryUsesOriginalWireKeys() throws {
        let json = #"{"full_name":"studio/app","archived":false,"default_branch":"stable","private":true}"#
        let repository = try JSONDecoder().decode(Repository.self, from: Data(json.utf8))
        #expect(repository.id == "studio/app")
        #expect(repository.defaultBranch == "stable")
        #expect(repository.isPrivate)
    }

    @Test func oldLibraryDropsSyncMetadataAndKeepsLocalSkills() throws {
        var library = Library()
        library.installedSkills = [
            "sample": SkillRevision(commit: String(repeating: "a", count: 40), body: "Check formatting.")
        ]
        library.attachments = ["sample/SKILL.md"]
        var old = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(library)) as? [String: Any])
        old["owner"] = "previous-account"
        old["deletedProjects"] = [UUID().uuidString, "old-date"]
        let restored = try JSONDecoder().decode(Library.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(restored.installedSkills?["sample"]?.body == "Check formatting.")
        #expect(restored.attachments == library.attachments)
        let saved = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(restored)) as? [String: Any])
        #expect(saved["owner"] == nil)
        #expect(saved["deletedProjects"] == nil)
    }

    @Test func overviewRanksOpenFindingsWithoutRevivingStaleResults() throws {
        var library = Library()
        let projects = ["Style", "Quality", "Stopped", "Pending"].map {
            Project(name: $0, path: "/tmp/" + $0, kind: .folder)
        }
        library.projects = projects
        let file = SourceFile(path: "a.js", text: "return items.length < 0;    \n", hash: "test")
        for (index, project) in projects.prefix(3).enumerated() {
            var run = Review(project: project.id, name: project.name, modes: Area.allCases, ai: false, full: true)
            run.status = index == 1 ? .partial : .completed
            run.findings = Checks.local(file, modes: Area.allCases)
            if index == 0 {
                let first = try #require(run.findings.indices.first)
                run.findings[first].fixed = true
            }
            library.reviews.append(run)
        }
        var failed = review()
        failed.project = projects[2].id
        failed.status = .failed
        library.reviews.insert(failed, at: 0)
        let summary = OverviewSummary(library: library)
        #expect(summary.recommended?.project == projects[1].id)
        #expect(summary.projects.map(\.name) == ["Quality", "Style", "Stopped", "Pending"])
        #expect(summary.stopped.map(\.id) == [failed.id])
        #expect(summary.remaining == [projects[3].id])
        #expect(summary.findings.count == 3)
    }
}
