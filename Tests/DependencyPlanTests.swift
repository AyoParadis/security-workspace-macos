import Foundation
import Testing

@testable import ReviewCore

struct DependencyPlanTests {
    private func source(_ path: String, _ text: String) -> SourceFile {
        SourceFile(path: path, text: text, hash: hashText(text))
    }

    @Test func manifestEvidenceAndGaps() throws {
        let id = UUID()
        let files = [
            source("functions/requirements.txt", "fastapi==0.115\nsupabase>=2\n# stripe\n"),
            source(
                "Package.swift",
                """
                // .package(url:"https://example.com/stripe-ios.git", from:"1.0.0")
                .package(url:"https://example.com/convex-swift.git", from:"1.0.0")
                """),
            source("composer.json", #"{"require":{"php":"^8","laravel/framework":"^11"}}"#),
            source("web/package.json", #"{"dependencies":{"next":"14","@supabase/ssr":"2","unknown-lib":"1"}}"#),
            source("web/package-lock.json", #"{"dependencies":{"react":"18"}}"#),
            source("other/package.json", "{"),
            source("Dockerfile", "FROM scratch"),
        ]
        let profiles = [id: StackEvidence(files)]
        let plan = SkillPlan(evidence: profiles, hidden: [:], skills: Skills.bundled)
        #expect(plan.detected == [.fastAPI, .supabase, .convex, .laravel, .next, .docker])
        #expect(plan.packages.count == 7)
        #expect(plan.incomplete == 1)
        #expect(plan.gaps == [.fastAPI, .laravel])
        #expect(
            Set(plan.matches.map(\.title)) == [
                "Next.js best practices", "Convex best practices", "Docker best practices", "Supabase best practices",
            ])
        #expect(Set(plan.catalog.map(\.title)) == ["Container hardening", "Docker defaults"])
        let filtered = SkillPlan(
            evidence: profiles, hidden: [id: ["Package.swift", "Dockerfile", "web/package.json"]],
            skills: Skills.bundled)
        #expect(filtered.priorityChoices == [.supabase])
        #expect(filtered.catalog.isEmpty)
        #expect(!filtered.packages.contains("unknown-lib"))
    }

    @Test func previewUsesFilteredFilesAndReportsUnreadableProjects() throws {
        let helpers = CoreTests()
        let first = try helpers.fixture()
        let missing = Project(name: "Gone", path: first.path + "/missing", kind: .folder)
        defer { try? FileManager.default.removeItem(at: first.root) }
        try helpers.write(first, "package.json", #"{"dependencies":{"next":"14","react":"19"}}"#)
        try helpers.write(first, ".env", "import {x} from 'convex/react'")
        try helpers.write(
            first, "private.ts", "import {x} from 'firebase/auth'\n" + String(repeating: " ", count: 91000))
        let preview = try ReviewPreview.read([first, missing])
        #expect(preview.failed == ["Gone"])
        #expect(preview.files.map(\.path) == ["package.json"])
        #expect(preview.local == 1)
        #expect(preview.evidence[first.id]?.matching(excluding: []) == [.next, .react])
        try Inventory.read(first).validateScope(try #require(preview.hashes[first.id]))
        try helpers.write(first, "package.json", "{}")
        #expect(throws: WorkspaceError.self) {
            try Inventory.read(first).validateScope(preview.hashes[first.id] ?? [:])
        }
    }

    @Test func projectSkillCannotCrossBatchBoundary() throws {
        let a = UUID()
        let b = UUID()
        let local = Skill(
            id: "project-only", title: "stripe-best-practices", summary: "", area: .quality, body: "Check retries.",
            file: "local", projectID: a)
        let profile = StackEvidence([source("package.json", #"{"dependencies":{"stripe":"1"}}"#)])
        let other = SkillPlan(evidence: [b: profile], hidden: [:], skills: [local])
        #expect(other.matches.isEmpty)
        let batch = SkillPlan(evidence: [a: profile, b: profile], hidden: [:], skills: [local])
        #expect(batch.matches == [local])
        let approval = [local.id: local.version]
        #expect(
            Skills.route(approval, available: [local], areas: [.quality], stack: [.stripe], projectID: a) == approval)
        #expect(Skills.route(approval, available: [local], areas: [.quality], stack: [.stripe], projectID: b).isEmpty)
        #expect(Skills.route(approval, available: [local], areas: [.quality], stack: [], projectID: a).isEmpty)
    }

    @Test func combinedSkillNeedsBothTechnologiesInOneProject() throws {
        let web = source("web/package.json", #"{"dependencies":{"next":"15"}}"#)
        let identity = source("api/package.json", #"{"dependencies":{"@clerk/backend":"1"}}"#)
        let skill = Skill(
            id: "local", title: "clerk-nextjs-patterns", summary: "", area: .security, body: "Review configuration.",
            file: "local")
        let split = SkillPlan(
            evidence: [UUID(): StackEvidence([web]), UUID(): StackEvidence([identity])], hidden: [:], skills: [skill])
        #expect(split.matches.isEmpty)
        let combined = SkillPlan(evidence: [UUID(): StackEvidence([web, identity])], hidden: [:], skills: [skill])
        #expect(combined.matches == [skill])
        #expect(combined.gaps.isEmpty)
        #expect(Technology.forSkill("react-native-best-practices") == [.native])
    }

    @Test func modelCannotAddUnsupportedChoices() throws {
        let result = try Codex.validatePriorities(
            ["SwiftUI", "React", "React", "custom", "Next.js"], choices: [.next, .react])
        #expect(result == [.react, .next])
        #expect(throws: WorkspaceError.self) { try Codex.validatePriorities(["Invented"], choices: [.react, .expo]) }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["WORKSPACE_PRIORITY_TEST"] == "1"))
    func controlledPriorityRoundTrip() async throws {
        let inputs: [Technology] = [.react, .supabase, .docker]
        let result = try await Codex.prioritized(inputs)
        #expect(!result.isEmpty && Set(result).isSubset(of: Set(inputs)))
    }
}

extension DependencyPlanTests {
    @Test func automaticReviewAccessOnlyIncludesProjectsWithEligibleSelections() {
        let a = UUID()
        let b = UUID()
        let selections = [a: ["skill": "version"], b: [:]]
        #expect(ReviewAccess.local.projects(for: selections).isEmpty)
        #expect(ReviewAccess.selectedSkills.projects(for: selections) == [a])
        #expect(ReviewAccess.selectedSkills.projects(for: [a: [:], b: [:]]).isEmpty)
        #expect(ReviewAccess.all.projects(for: selections) == [a, b])
    }

    @Test func discoverProjectSkillInTemporaryFolder() throws {
        let directory = URL(fileURLWithPath: "/tmp").appendingPathComponent(UUID().uuidString)
        try WorkspacePaths.privateDirectory(directory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let project = try Sources.local(directory)
        let helpers = CoreTests()
        try helpers.write(project, "package.json", #"{"dependencies":{"@example/widget":"2"}}"#)
        let root = directory.appendingPathComponent("skills/widget")
        try WorkspacePaths.privateDirectory(root)
        let file = root.appendingPathComponent("SKILL.md")
        try "---\nname: Widget performance\npackage: '@example/widget'\n---\nCheck rendering."
            .write(to: file, atomically: true, encoding: .utf8)
        let link = directory.appendingPathComponent("skills/linked")
        try WorkspacePaths.privateDirectory(link)
        try FileManager.default.createSymbolicLink(
            at: link.appendingPathComponent("SKILL.md"), withDestinationURL: file)
        let skills = Skills.discover([], projects: [project], userRoots: [])
        let preview = try ReviewPreview.read([project])
        let plan = SkillPlan(evidence: preview.evidence, hidden: [:], skills: skills)
        #expect(preview.files.map(\.path) == ["package.json"])
        let review = Review(project: project.id, name: "Sample", modes: [.quality], ai: true, full: true)
        let groups = ReviewGroups(files: try Inventory.read(project).files, review: review)
        #expect(groups.chunks.flatMap { $0.map(\.path) } == ["package.json"])
        #expect(plan.matches.map(\.title) == ["Widget performance"])
        #expect(plan.matches.first?.projectID == project.id)
        #expect(plan.matches.first?.requiredPackage == "@example/widget")
    }

    @Test func exactPackageMatchRespectsPrivacyAndProjectScope() throws {
        let id = UUID()
        let manifest = source("web/package.json", #"{"dependencies":{"@example/widget":"2.0.0"}}"#)
        let profile = StackEvidence([manifest])
        let body = "---\nname: Widget quality\npackage: '@example/widget'\n---\nReview widget rendering."
        let requirement = try #require(Skill.packageRequirement(body))
        #expect(requirement == "@example/widget")
        #expect(Skill.packageRequirement("No front matter\npackage: widget") == nil)
        let skill = Skill(
            id: "file", title: "Widget quality", summary: "", area: .quality, body: body, file: "local",
            requiredPackage: requirement)
        let plan = SkillPlan(evidence: [id: profile], hidden: [:], skills: [skill])
        #expect(plan.matches == [skill])
        #expect(plan.priorityChoices.isEmpty)
        let hidden = SkillPlan(evidence: [id: profile], hidden: [id: [manifest.path]], skills: [skill])
        #expect(hidden.matches.isEmpty)
        let approved = [skill.id: skill.version]
        #expect(
            Skills.route(approved, available: [skill], areas: [.quality], stack: [], packages: plan.packages)
                == approved)
        #expect(
            Skills.route(approved, available: [skill], areas: [.quality], stack: [], packages: hidden.packages).isEmpty)
    }
}
