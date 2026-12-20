import Foundation
import Testing

@testable import ReviewCore

struct CoreTests {
    @Test func newestAttemptDeterminesDashboardState() {
        var library = Library()
        var clean = Review(project: UUID(), name: "One", modes: [.quality], ai: false, full: true)
        clean.status = .completed
        var other = Review(project: UUID(), name: "Two", modes: [.quality], ai: false, full: true)
        other.status = .partial
        var retry = Review(project: clean.project, name: "One", modes: [.quality], ai: false, full: true)
        for state in [RunStatus.failed, .cancelled, .interrupted, .running, .queued] {
            retry.status = state
            library.reviews = [retry, other, clean]
            #expect(library.latestReviews.map(\.id) == [retry.id, other.id])
            #expect(!retry.fileProgress.contains("0 of 0"))
        }
    }

    func fixture() throws -> Project {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            .resolvingSymlinksInPath()
        try WorkspacePaths.privateDirectory(path)
        return try Sources.local(path)
    }
    func write(_ p: Project, _ path: String, _ text: String) throws {
        try Data(text.utf8).write(to: p.root.appendingPathComponent(path))
    }
    @Test func sourceSelectionAndChanges() throws {
        let p = try fixture()
        defer { try? FileManager.default.removeItem(at: p.root) }
        try write(p, "items.js", "export const x = 1")
        try write(p, "check.mjs", "import {x} from './items.js'")
        try write(p, "other.swift", "let b = 3")
        try write(p, "secrets.json", "never transmit")
        try write(p, ".env", "never transmit")
        try write(p, "data.ts", "const password = 'fakeExampleOnly012345'")
        try FileManager.default.createSymbolicLink(
            at: p.root.appendingPathComponent("link.swift"),
            withDestinationURL: p.root.appendingPathComponent("other.swift"))
        let scan = try Inventory.read(p)
        #expect(scan.files.map(\.path) == ["check.mjs", "items.js", "other.swift"])
        var r = Review(project: p.id, name: p.name, modes: p.modes, ai: false, full: true)
        r.hashes = Dictionary(uniqueKeysWithValues: scan.files.map { ($0.path, $0.hash) })
        #expect(scan.changed(since: r).isEmpty)
        try write(p, "items.js", "export const x = 2")
        #expect(try Inventory.read(p).changed(since: r) == ["items.js", "check.mjs"])
        #expect(throws: WorkspaceError.self) { try Remediation.location("../elsewhere", in: p) }
        #expect(throws: WorkspaceError.self) { try Remediation.location("link.swift", in: p) }
    }
    @Test func rollbackAndConflict() async throws {
        let p = try fixture()
        defer { try? FileManager.default.removeItem(at: p.root) }
        let text = "const a = 1;    \n"
        try write(p, "a.js", text)
        let file = try #require(Inventory.read(p).files.first)
        let found = Checks.local(file, modes: [.taste])
        #expect(found.count == 1)
        var r = Review(project: p.id, name: p.name, modes: [.taste], ai: false, full: true)
        r.hashes[file.path] = file.hash
        let batch = try await Remediation.draft(p, r, found)
        try await Remediation.verify(batch, project: p)
        try Remediation.write(batch, to: p, undo: false)
        #expect(try String(contentsOf: p.root.appendingPathComponent("a.js"), encoding: .utf8) == "const a = 1;\n")
        try Remediation.write(batch, to: p, undo: true)
        #expect(try Data(contentsOf: p.root.appendingPathComponent("a.js")) == Data(text.utf8))
        try write(p, "a.js", "user change")
        #expect(throws: WorkspaceError.self) { try Remediation.write(batch, to: p, undo: false) }
        #expect(try Data(contentsOf: p.root.appendingPathComponent("a.js")) == Data("user change".utf8))
    }
    @Test func categoriesAndPriority() {
        let f = SourceFile(path: "a.ts", text: "const x = xs.length < 0;    \n", hash: "x")
        let results = Checks.local(f, modes: Area.allCases)
        #expect(results.map(\.level) == [.moderate, .taste])
        #expect(Checks.local(f, modes: [.security]).isEmpty)
        let report = SourceFile(
            path: "audit.json", text: #"{"vulnerabilities":{"example":{"severity":"high"}}}"#, hash: "y")
        #expect(Checks.local(report, modes: [.security]).first?.level == .high)
        var r = Review(project: UUID(), name: "Tests", modes: [.quality], ai: false, full: true)
        r.merge(results)
        r.merge(results)
        #expect(r.outstanding.count == 2)
        #expect(r.totals[.taste] == 1)
    }
    @Test func overlappingFindings() throws {
        let file = SourceFile(path: "list.js", text: "return items.length < 0;    \n", hash: "x")
        let local = Checks.local(file, modes: Area.allCases)
        var r = Review(project: UUID(), name: "Tests", modes: Area.allCases, ai: true, full: true)
        r.merge(local)
        var reported = try #require(local.first)
        reported.title = "Empty arrays are incorrectly reported as non-empty"
        reported.evidence = file.text
        reported.level = .high
        var style = try #require(local.last)
        style.title = "Remove trailing whitespace"
        r.merge([reported, style])
        #expect(r.findings.count == 2)
        #expect(r.totals[.high] == 1)
        #expect(r.totals[.taste] == 1)
    }
    @Test func repositoryLinks() throws {
        #expect(try Sources.repositoryLink("git@github.com:team/sample.git") == "https://github.com/team/sample")
        #expect(
            try Sources.repositoryLink("https://github.com/team/sample/tree/main") == "https://github.com/team/sample")
        #expect(throws: WorkspaceError.self) { try Sources.repositoryLink("https://example.com") }
        #expect(throws: WorkspaceError.self) { try Sources.repositoryLink("https://secret@github.com/team/sample") }
    }
    @Test func privacyAndScope() throws {
        let p = try fixture()
        defer { try? FileManager.default.removeItem(at: p.root) }
        try WorkspacePaths.privateDirectory(p.root.appendingPathComponent("Secrets"))
        try write(p, "Secrets/config.json", "{}")
        try write(p, "device.p8", "private")
        try write(p, "tokens.json", "{}")
        try write(p, "data.ts", "public")
        try write(p, "module.py", "test")
        try FileManager.default.linkItem(
            at: p.root.appendingPathComponent("module.py"), to: p.root.appendingPathComponent("shared.py"))
        let scan = try Inventory.read(p)
        #expect(scan.files.map(\.path) == ["data.ts"])
        #expect(scan.privateItems >= 4)
        try scan.validateScope(scan.hashes)
        try write(p, "data.ts", "modified")
        #expect(throws: WorkspaceError.self) { try Inventory.read(p).validateScope(scan.hashes) }
        try write(p, "data.ts", "public")
        try write(p, "added.ts", "new")
        #expect(throws: WorkspaceError.self) { try Inventory.read(p).validateScope(scan.hashes) }
        #expect(throws: WorkspaceError.self) { try Sources.local(WorkspacePaths.home) }
    }
    @Test func privacyChoicesSurviveReload() throws {
        var review = Review(project: UUID(), name: "Sample", modes: [.quality], ai: true, full: false)
        review.localPaths = ["private.js"]
        let copy = try JSONDecoder().decode(Review.self, from: JSONEncoder().encode(review))
        #expect(!copy.canSend("private.js"))
        #expect(copy.canSend("public.js"))
        review.ai = false
        #expect(!review.canSend("public.js"))
    }
    @Test func changedProjectLocation() throws {
        let p = try fixture()
        let other = try fixture()
        defer {
            try? FileManager.default.removeItem(at: p.root)
            try? FileManager.default.removeItem(at: other.root)
        }
        try FileManager.default.removeItem(at: p.root)
        try FileManager.default.createSymbolicLink(at: p.root, withDestinationURL: other.root)
        #expect(throws: WorkspaceError.self) { try Inventory.read(p) }
    }
    @Test func commandApproval() async throws {
        var p = try fixture()
        defer { try? FileManager.default.removeItem(at: p.root) }
        try write(
            p, "test.mjs", "import fs from 'node:fs'; if(fs.readFileSync('list.js','utf8')!=='fixed')process.exit(1)")
        try write(p, "list.js", "original")
        let batch = Batch(
            project: p.id, run: UUID(),
            changes: [Change(path: "list.js", before: Data("original".utf8), after: Data("fixed".utf8), issues: [])],
            note: "")
        await #expect(throws: WorkspaceError.self) { try await Remediation.verify(batch, project: p) }
        p.verifiedCommand = "node test.mjs"
        p.commandFingerprint = Remediation.fingerprint("node test.mjs", inventory: try Inventory.read(p))
        try await Remediation.verify(batch, project: p)
        let prior = try Data(contentsOf: p.root.appendingPathComponent("test.mjs"))
        let changedCheck = Batch(
            project: p.id, run: batch.run,
            changes: [Change(path: "test.mjs", before: prior, after: Data("process.exit(0)".utf8), issues: [])],
            note: "")
        await #expect(throws: WorkspaceError.self) { try await Remediation.verify(changedCheck, project: p) }
        try write(p, "test.mjs", "process.exit(0)")
        await #expect(throws: WorkspaceError.self) { try await Remediation.verify(batch, project: p) }
        try prior.write(to: p.root.appendingPathComponent("test.mjs"))
        try write(p, "helper.js", "module.exports = true")
        await #expect(throws: WorkspaceError.self) { try await Remediation.verify(batch, project: p) }
        try FileManager.default.removeItem(at: p.root.appendingPathComponent("helper.js"))
        try write(p, "package.json", "{}")
        await #expect(throws: WorkspaceError.self) { try await Remediation.verify(batch, project: p) }
    }
    @Test func appMetadataIsReadOnly() throws {
        let p = try fixture()
        defer { try? FileManager.default.removeItem(at: p.root) }
        let app = p.root.appendingPathComponent("Example.app")
        let contents = app.appendingPathComponent("Contents")
        try WorkspacePaths.privateDirectory(contents)
        let data = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleName": "Example"], format: .binary, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
        try write(p, "Example.app/Contents/extra.js", "const hidden = true;")
        let project = try Sources.local(app)
        let scan = try Inventory.read(project)
        #expect(scan.limited)
        #expect(scan.files.map(\.path) == ["Contents/Info.plist"])
        #expect(scan.files.first?.text.contains("CFBundleName") == true)
        #expect(Sources.editBlocker(project) != nil)
    }
    @Test func branchChecksIncludeNestedFiles() throws {
        let p = try fixture()
        defer { try? FileManager.default.removeItem(at: p.root) }
        try WorkspacePaths.privateDirectory(p.root.appendingPathComponent(".git"))
        try write(p, "hello.py", "print('hello')")
        let file = try Sources.local(p.root.appendingPathComponent("hello.py"))
        try write(p, ".git/HEAD", "ref: refs/heads/example\n")
        #expect(Sources.editBlocker(file) != nil)
        try write(p, ".git/HEAD", "ref: refs/heads/main\n")
        #expect(Sources.editBlocker(file) == nil)
    }
    @Test(.enabled(if: ProcessInfo.processInfo.environment["WORKSPACE_AI_TEST"] == "1"))
    func controlledCodexRoundTrip() async throws {
        var p = try fixture()
        defer { try? FileManager.default.removeItem(at: p.root) }
        try write(p, "list.js", "function empty(items) { return items.length < 0; }\nmodule.exports = empty;")
        try write(p, "test.js", "const empty=require('./list.js');if(!empty([])||empty([1]))process.exit(1)")
        let inv = try Inventory.read(p)
        let reliability = try #require(Skills.defaults.first { $0.id == "reliability" })
        var criteria = [reliability]
        if ProcessInfo.processInfo.environment["WORKSPACE_CATALOG_TEST"] == "1" {
            let sources = SkillSource.starter.filter { $0.area == .quality }
            let revisions = await SkillUpdates.fetch(sources)
            for source in sources {
                let revision = try #require(revisions[source.id])
                try #require(revision.hash == source.baseline)
                criteria.append(try #require(revision.skill(for: source)))
            }
        }
        let found = try await Codex.review(inv.files, skills: criteria)
        #expect(!found.isEmpty)
        var r = Review(project: p.id, name: p.name, modes: [.quality], ai: true, full: true)
        r.hashes = Dictionary(uniqueKeysWithValues: inv.files.map { ($0.path, $0.hash) })
        let b = try await Remediation.draft(p, r, found)
        p.verifiedCommand = "node test.js"
        p.commandFingerprint = Remediation.fingerprint("node test.js", inventory: inv)
        try await Remediation.verify(b, project: p)
        try Remediation.write(b, to: p, undo: false)
        _ = try await Tools.call("node", ["test.js"], in: p.root)
        try Remediation.write(b, to: p, undo: true)
        #expect(try Inventory.read(p).files.map(\.hash) == inv.files.map(\.hash))
    }
}

struct CloudflareReportTests {
    @Test func deepReport() {
        let file = SourceFile(
            path: "audit/findings.json",
            text: #"""
                [
                  {"title":"First","fingerprint":"f1","verdict":"confirmed","severity":{"overall_severity":"medium"}},
                  {"title":"First","fingerprint":"f1","verdict":"confirmed","severity":{"overall_severity":"medium"}},
                  {"title":"Second","fingerprint":"f2","verdict":"needs_validation"},
                  {"title":"Third","fingerprint":"f3","verdict":"rejected"},
                  {"verdict":"confirmed"}
                ]
                """#, hash: "sample")
        let result = CloudflareReports.read([file])
        #expect(result.findings.map(\.title) == ["First"])
        #expect(result.findings.first?.level == .moderate)
        #expect(result.findings.first?.confidence == "Reported")
        #expect(result.pending == 1)
        #expect(result.rejected == 1)
        #expect(result.invalid == 1)
    }
    @Test func finalReport() {
        let file = SourceFile(
            path: "final.json",
            text: #"""
                {"scope":{},"steps":{},"refuted":[{}],"findings":[
                  {"title":"First","id":"a","severity":"high","check":{"verdict":"confirmed"}},
                  {"title":"Second","id":"b","severity":"high"}
                ]}
                """#, hash: "sample")
        let result = CloudflareReports.read([file])
        #expect(result.findings.map(\.level) == [.high])
        #expect(result.pending == 1)
        #expect(result.rejected == 1)
        #expect(result.invalid == 0)
        #expect(CloudflareReports.read([SourceFile(path: "final.json", text: "{", hash: "")]).invalid == 1)
    }
    @Test func localImport() {
        let r = Review(project: UUID(), name: "Tests", modes: [.security], ai: true, full: false)
        #expect(!r.canSend("Example/Findings.json"))
        #expect(!r.canSend("final.json"))
        #expect(!r.canSend("report/FINAL-REPORT.md"))
        #expect(r.canSend("main.swift"))
        #expect(CloudflareReports.skill.area == .security)
    }
}

struct StackSelectionTests {
    private func source(_ path: String, _ text: String) -> SourceFile {
        SourceFile(path: path, text: text, hash: hashText(text))
    }
    @Test func evidenceFromManifestAndSource() {
        let manifest = source(
            "web/package.json",
            #"{"dependencies":{"convex":"1","next":"15","react":"19","@supabase/ssr":"1"},"devDependencies":{"@modelcontextprotocol/sdk":"1"}}"#
        )
        let swift = source("App.swift", "import SwiftUI\nimport ConvexMobile")
        let docker = source("api/Dockerfile", "FROM scratch")
        let files = [manifest, swift, docker]
        let evidence = StackEvidence(files)
        #expect(evidence.matching(excluding: []) == [.react, .next, .convex, .supabase, .swiftUI, .docker, .mcp])
        #expect(evidence.matching(excluding: [manifest.path]) == [.swiftUI, .convex, .docker])
        #expect(evidence.matching(excluding: Set(files.map(\.path))).isEmpty)
        #expect(Technology.detect(source("app.ts", "import { getAuth } from 'firebase/auth'")) == [.firebase])
        #expect(Technology.detect(source("app.ts", "const api = require('convex/react')")) == [.convex])
    }

    @Test func noStackFromDocumentationOrFolderName() {
        let files = [
            source("docs/convex/readme.md", "import { api } from 'convex/react'"),
            source("convex/example.ts", "// import { x } from 'convex/server'\nconst name = 'react'"),
            source("package.json", #"{"name":"convex","description":"uses react"}"#),
            source("package-lock.json", #"{"dependencies":{"firebase":"1"}}"#),
            source("lib.ts", "import x from 'convex-other'"),
        ]
        #expect(StackEvidence(files).paths.isEmpty)
        #expect(!Inventory(files: files).hasConvex)
        let backend = source("packages/api/convex/query.ts", "import { query } from './_generated/server'")
        #expect(backend.convexBackend)
        #expect(Technology.detect(backend) == [.convex])
    }

    @Test func approvalStaysWithMatchingStack() throws {
        let available = Skills.defaults + Skills.specialists
        let convex = try #require(available.first { $0.id == "convex" })
        let docker = try #require(available.first { $0.technology == .docker })
        let approved = [docker.id: docker.version, convex.id: convex.version]
        func select(_ stack: Set<Technology>, _ areas: Set<Area> = [.security]) -> [String: String] {
            Skills.route(approved, available: available, areas: areas, stack: stack)
        }
        #expect(select([.docker]) == [docker.id: docker.version])
        #expect(select([.convex]) == [convex.id: convex.version])
        #expect(select([.swiftUI]).isEmpty)
        #expect(select([.convex], [.quality]).isEmpty)
        #expect(Skills.route([:], available: available, areas: [.security], stack: [.convex]).isEmpty)
        #expect(Skills.route([convex.id: "old"], available: available, areas: [.security], stack: [.convex]).isEmpty)
        var blocked = convex
        blocked.blockedReason = "Unavailable"
        #expect(Skills.route(approved, available: [blocked], areas: [.security], stack: [.convex]).isEmpty)
    }
}

extension CoreTests {
    @Test func githubAndAppCredentialsStayLocal() throws {
        var p = try fixture()
        defer { try? FileManager.default.removeItem(at: p.root) }
        p.kind = .github
        for directory in [".github/workflows", ".git", "node_modules"] {
            try WorkspacePaths.privateDirectory(p.root.appendingPathComponent(directory))
        }
        let fake = String(repeating: "fakeOnly9", count: 4)
        let token = "gh" + "p_" + fake
        try write(p, ".github/workflows/build.yml", "env:\n  AUTH: \(token)")
        try write(p, ".env.production", "DB_PASSWORD=\(fake)")
        try write(p, "Secrets.swift", "// sample\nlet apiKey: String = \"\(fake)\"\nlet password = \"\(fake)!\"")
        try write(p, "Info.plist", "<key>API_KEY</key>\n<string>\(fake)</string>")
        try write(p, "app.ts", "const value = 'sk-" + "proj-" + fake + "'")
        try write(p, ".git/test.js", token)
        try write(p, "node_modules/test.js", token)
        let inventory = try Inventory.read(p)
        #expect(inventory.files.isEmpty)
        #expect(inventory.hashes.isEmpty)
        let findings = inventory.credentialFindings
        #expect(findings.map { "\($0.path):\($0.line)" }.sorted() == [
            ".env.production:1", ".github/workflows/build.yml:2", "Info.plist:1",
            "Secrets.swift:2", "Secrets.swift:3", "app.ts:1"
        ])
        #expect(findings.allSatisfy { $0.reportOnly && $0.level == .high })
        let preview = try ReviewPreview.read([p])
        #expect(preview.failed.isEmpty && preview.files.isEmpty)
        var review = Review(project: p.id, name: p.name, modes: [.security], ai: true, full: true)
        review.includeCredentials(from: inventory)
        #expect(review.openCount == 6)
        #expect(ReviewGroups(files: inventory.files, review: review).chunks.isEmpty)
        let json = try JSONEncoder().encode(review)
        #expect(!String(decoding: json, as: UTF8.self).contains(fake))
        try write(p, "app.ts", "const key = process.env.KEY")
        #expect(try !Inventory.read(p).credentialFindings.contains { $0.path == "app.ts" })
    }

    @Test func secretReferencesAreNotHardcodedValues() throws {
        let p = try fixture()
        defer { try? FileManager.default.removeItem(at: p.root) }
        try write(p, "config.yml", "token: ${{ secrets.GITHUB_TOKEN }}\nAPI_KEY: ${API_KEY}")
        try write(p, "config.js", "const apiKey = process.env.API_KEY")
        try write(p, "config.pem", "-----BEGIN " + "PRIVATE KEY-----")
        #expect(try Inventory.read(p).credentialFindings.map(\.path) == ["config.pem"])
    }
}

extension CoreTests {
    @Test func removedSecretInGitHistory() async throws {
        let p = try fixture()
        defer { try? FileManager.default.removeItem(at: p.root) }
        @discardableResult func git(_ args: String...) async throws -> String {
            let data = try await Tools.call("git", ["-c", "user.name=Fixture", "-c", "user.email=test@example.invalid",
                "-c", "core.hooksPath=/dev/null"] + args, in: p.root)
            return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        try await git("init", "-b", "main")
        let marker = String(repeating: "synthetic", count: 4)
        try write(p, "old config.txt", "example\nAPI_KEY=" + marker + "\n")
        try await git("add", "old config.txt")
        try await git("commit", "-m", "fixture")
        let sha = try await git("rev-parse", "HEAD")
        try await git("rm", "old config.txt")
        try await git("commit", "-m", "delete fixture")
        let project = try Sources.local(p.root)
        #expect(try ReviewPreview.read([project]).failed.isEmpty)
        let result = try SecretReview.scan(project)
        #expect(!result.partial && result.inspected == 2)
        #expect(result.findings.count == 1)
        let finding = try #require(result.findings.first)
        #expect(finding.path == "old config.txt" && finding.line == 2 && finding.commitID == sha)
        #expect(finding.reportOnly)
        #expect(!String(decoding: try JSONEncoder().encode(finding), as: UTF8.self).contains(marker))
    }

    @Test func compiledAppSecretsStayLocal() throws {
        let p = try fixture()
        defer { try? FileManager.default.removeItem(at: p.root) }
        let app = p.root.appendingPathComponent("Example.app")
        let dir = app.appendingPathComponent("Contents/MacOS")
        try WorkspacePaths.privateDirectory(dir)
        let marker = String(repeating: "fakeOnly", count: 5)
        var bytes = Data([0xcf, 0xfa, 0xed, 0xfe, 0])
        bytes.append(Data(repeating: 0, count: 524271))
        bytes.append(Data(("gh" + "p_" + marker).utf8))
        bytes.append(0)
        try bytes.write(to: dir.appendingPathComponent("Example"))
        try write(p, "outside.txt", "password=" + marker)
        try FileManager.default.createSymbolicLink(at: dir.appendingPathComponent("link"),
            withDestinationURL: p.root.appendingPathComponent("outside.txt"))
        let project = try Sources.local(app)
        #expect(try Inventory.read(project).files.isEmpty)
        let result = try SecretReview.scan(project)
        #expect(result.findings.count == 1)
        let finding = try #require(result.findings.first)
        #expect(finding.bundleString == true && finding.path == "Contents/MacOS/Example" && finding.reportOnly)
        #expect(!String(decoding: try JSONEncoder().encode(finding), as: UTF8.self).contains(marker))
    }
}
