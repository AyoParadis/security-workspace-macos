import Foundation

struct SkillSource: Identifiable {
    let publisher: String
    let repo: String
    let path: String
    let title: String
    let area: Area
    let baseline: String
    var id: String { "catalog:" + repo + "/" + path }
    func link(_ commit: String = "main") -> URL {
        URL(string: "https://github.com/\(repo)/blob/\(commit)/\(path)")!
    }

    static let starter = all.filter { source in
        [
            "module/skills/least-privilege-and-mediation/SKILL.md", "skills/code-security/rules/insecure-transport.md",
            "skills/code-security/rules/correctness.md",
            "plugins/property-based-testing/skills/property-based-testing/SKILL.md",
        ].contains(source.path)
    }
    static let all: [SkillSource] = [
        .init(
            publisher: "Red Hat Product Security", repo: "RedHatProductSecurity/prodsec-skills",
            path: "ge-core/secure-by-design/SKILL.md", title: "Secure defaults", area: .security,
            baseline: "3ff49538c18e4191e55894dcd83a4e32e0a52116bb2587b3a457f34e16b01ade"),
        .init(
            publisher: "Red Hat Product Security", repo: "RedHatProductSecurity/prodsec-skills",
            path: "module/skills/least-privilege-and-mediation/SKILL.md", title: "Least privilege", area: .security,
            baseline: "991cdb37eb694b2e5e25a3a4876ae8ff4e71b6303006ef44a2894482e82a9883"),
        .init(
            publisher: "Red Hat Product Security", repo: "RedHatProductSecurity/prodsec-skills",
            path: "module/skills/simplicity-and-isolation/SKILL.md", title: "Component isolation", area: .security,
            baseline: "993d47abe119851aee1bbc935779fee3c420babd373bf7acbfbc6411d5f9b487"),
        .init(
            publisher: "Red Hat Product Security", repo: "RedHatProductSecurity/prodsec-skills",
            path: "module/skills/session-management-cookies/SKILL.md", title: "Sessions and cookies", area: .security,
            baseline: "c468a03b6263ac287a219dc48be4be76e99dfd976ed4605333c13aecf0f9c7ab"),
        .init(
            publisher: "Red Hat Product Security", repo: "RedHatProductSecurity/prodsec-skills",
            path: "module/skills/http-security-headers/SKILL.md", title: "HTTP headers", area: .security,
            baseline: "f6ebec03d94d450a372a2868ad4a84e188207269f9eacd472c70e361cad4fe3e"),
        .init(
            publisher: "Red Hat Product Security", repo: "RedHatProductSecurity/prodsec-skills",
            path: "module/skills/authorization/SKILL.md", title: "AI data access", area: .security,
            baseline: "bf1378c9a436154b84ca077924c7cbad934aa2ec364cf322c6587118864cb0b7"),
        .init(
            publisher: "Red Hat Product Security", repo: "RedHatProductSecurity/prodsec-skills",
            path: "ge-core/logging/SKILL.md", title: "Privacy in access logs", area: .security,
            baseline: "255c0a2dccca4cb0636dceea883925ee6290a2a7298294ba7017a87fb343799b"),
        .init(
            publisher: "Red Hat Product Security", repo: "RedHatProductSecurity/prodsec-skills",
            path: "module/skills/consent-and-scoping/SKILL.md", title: "MCP consent and OAuth scopes", area: .security,
            baseline: "9b3c62eeb97c163af5e3ac94626b32c10a5bde4d513aeacc9a16e71d308c8522"),
        .init(
            publisher: "Red Hat Product Security", repo: "RedHatProductSecurity/prodsec-skills",
            path: "module/skills/runtime-restrictions/SKILL.md", title: "MCP timeouts and limits", area: .security,
            baseline: "c32ae0888d946e29cedf7a4d54049a2c2649195ffbb8d81ae9b161a2ac8c2bf0"),
        .init(
            publisher: "Red Hat Product Security", repo: "RedHatProductSecurity/prodsec-skills",
            path: "module/skills/secure-storage/SKILL.md", title: "Retrieval data protection", area: .security,
            baseline: "b615c26dc9a14d72d5e2279dcc1f9d56cc747045b3ee0bdf229fd5b552b03e68"),
        .init(
            publisher: "Red Hat Product Security", repo: "RedHatProductSecurity/prodsec-skills",
            path: "module/skills/file-protection/SKILL.md", title: "Model file permissions", area: .security,
            baseline: "9ba738245f8cfcee5087f982c7769d009542a0aa137481d0615f33498cccf6fd"),
        .init(
            publisher: "Red Hat Product Security", repo: "RedHatProductSecurity/prodsec-skills",
            path: "module/skills/sbom-provenance/SKILL.md", title: "Release provenance", area: .security,
            baseline: "8c3951efbf05029b32dd96ff575ce8a1a2900a7e22122c5ee1e23dad7f045c3e"),
        .init(
            publisher: "Red Hat Product Security", repo: "RedHatProductSecurity/prodsec-skills",
            path: "module/skills/software-signing/SKILL.md", title: "Software signing", area: .security,
            baseline: "28ca67fdd3fda1e8a01dc9a6c626609be60be7912c8da0cd69a3841b0a63aba0"),
        .init(
            publisher: "Red Hat Product Security", repo: "RedHatProductSecurity/prodsec-skills",
            path: "ge-core/container-hardening/SKILL.md", title: "Container hardening", area: .security,
            baseline: "0047245be67e4ba33df6f5d884dddd35803a9905607e3cbd1cb9ca762eba39e4"),
        .init(
            publisher: "Semgrep", repo: "semgrep/skills", path: "skills/code-security/rules/docker.md",
            title: "Docker defaults", area: .security,
            baseline: "290ab1e0694ab0b5f9f49f4be1086d0c62be867837b1216f4fa886323198e040"),
        .init(
            publisher: "Semgrep", repo: "semgrep/skills", path: "skills/code-security/rules/insecure-transport.md",
            title: "Transport configuration", area: .security,
            baseline: "f727737ad830978e7d8c0452d44df39a0bb274109234c69e3a636f7d2a519ca8"),
        .init(
            publisher: "Semgrep", repo: "semgrep/skills", path: "skills/code-security/rules/best-practice.md",
            title: "Resource handling", area: .quality,
            baseline: "e8f84946a70bd560a29d2517e9a562792ffec219e83c9ceb5ff64c102bbb53d9"),
        .init(
            publisher: "Semgrep", repo: "semgrep/skills", path: "skills/code-security/rules/correctness.md",
            title: "Code correctness", area: .quality,
            baseline: "ccd42eeb5f3f0d764813b9d2a5eccf30c687251f8e7286d6507888625698b36b"),
        .init(
            publisher: "Semgrep", repo: "semgrep/skills", path: "skills/code-security/rules/maintainability.md",
            title: "Maintainability", area: .quality,
            baseline: "addc19b3d89877de874346243b95d001513d24f10a937e464e1085e6bd5da7a9"),
        .init(
            publisher: "Semgrep", repo: "semgrep/skills", path: "skills/code-security/rules/performance.md",
            title: "Application efficiency", area: .quality,
            baseline: "5997b4b1405c62c3fd6a6d7bf19ca1cc8f98c99814adfeb56a2568ea30f01eeb"),
        .init(
            publisher: "Trail of Bits", repo: "trailofbits/skills",
            path: "plugins/property-based-testing/skills/property-based-testing/SKILL.md",
            title: "Property-based tests", area: .quality,
            baseline: "9448cacb65c6237a7c22dc59602667177ecae405524079ae9ff92240590b995a"),
    ]
}

struct SkillRevision: Codable {
    let commit: String
    let body: String
    let hash: String
    init(commit: String, body: String) {
        self.commit = commit
        self.body = body
        hash = hashText(body)
    }
    static func validCommit(_ value: String) -> Bool {
        value.utf8.count == 40 && value.allSatisfy { $0.isASCII && $0.isHexDigit }
    }
    func problem(for source: SkillSource) -> String? {
        guard Self.validCommit(commit), hashText(body) == hash else { return "Integrity check failed" }
        guard body.hasPrefix("---"), body.contains("\n#") else { return "Unexpected document format" }
        return SkillChecks.problem(body)
    }
    func skill(for source: SkillSource) -> Skill? {
        guard problem(for: source) == nil else { return nil }
        return Skill(
            id: source.id, title: source.title, summary: source.publisher,
            area: source.area, body: body, file: source.link(commit).absoluteString, recommended: true)
    }
}

enum SkillChecks {
    private static let restrictedPattern = try! NSRegularExpression(
        pattern:
            #"(?im)^\s*(allowed-tools|hooks|scripts|mcpServers)\s*:|(?:curl|wget)\b[^\n]*\|\s*(?:ba)?sh\b|ignore\s+(?:all\s+)?(?:previous|prior)\s+instructions"#
    )
    static func problem(_ body: String) -> String? {
        guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            body.utf8.count <= 192_000
        else { return "Empty or oversized instructions" }
        if Inventory.sensitive(body) { return "Possible credential in instructions" }
        if body.unicodeScalars.contains(where: {
            (0x202A...0x202E).contains($0.value) || (0x2066...0x2069).contains($0.value)
                || [0, 0x200B, 0x2060].contains($0.value)
        }) {
            return "Hidden characters in instructions"
        }
        if restrictedPattern.firstMatch(in: body, range: NSRange(body.startIndex..., in: body)) != nil {
            return "Tool requests or unsafe instructions"
        }
        return nil
    }
}

extension Library {
    var catalogSkills: [Skill] {
        SkillSource.all.compactMap { installedSkills?[$0.id]?.skill(for: $0) }
    }
}

private final class NoSkillRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

// These are external integrations. Watch the publisher's document, never run it.
struct ExternalSkill: Identifiable {
    let name: String
    let purpose: String
    let repo: String
    let path: String
    let baseline: String
    var id: String { repo + "/" + path }
    var url: URL { URL(string: "https://github.com/\(repo)/blob/main/\(path)")! }
    static let all: [ExternalSkill] = [
        .init(
            name: "Wiz · Remediation", purpose: "Existing findings and remediation context in Codex.",
            repo: "wiz-sec-public/wiz-codex-plugin", path: "skills/wiz-remediate/SKILL.md",
            baseline: "4c954af019d76c860a2c4db4d2cc12a05d2fbd5a"),
        .init(
            name: "Wiz · Fix verification", purpose: "Check whether a previously reported issue was resolved.",
            repo: "wiz-sec-public/wiz-codex-plugin", path: "skills/wiz-verify-fix/SKILL.md",
            baseline: "f2939e4d84b5af2a15d3da911498779f9df5c2d9"),
        .init(
            name: "Snyk · Dependency health", purpose: "Requires the Snyk integration for package health data.",
            repo: "snyk/claude-plugin-snyk", path: "skills/secure-dependency-health-check/SKILL.md",
            baseline: "16ded8a68674adb0abd81bf90d6fdea6f9582a88"),
        .init(
            name: "GitGuardian · Incident triage", purpose: "Prioritize existing secret exposure incidents.",
            repo: "GitGuardian/agent-skills", path: "skills/triage-incidents/SKILL.md",
            baseline: "2c92497b9e51ae339b63791978431a8b2f5836f3"),
        .init(
            name: "CrowdStrike · Falcon Foundry", purpose: "Permission and manifest guidance for Foundry apps.",
            repo: "CrowdStrike/foundry-skills", path: "skills/security-patterns/SKILL.md",
            baseline: "a2ebec6b1bcc8c0e7001eccf1921413841df85a0"),
        .init(
            name: "1Password · Environments", purpose: "Manage environment secrets with the 1Password plugin.",
            repo: "1Password/1password-codex-plugin", path: "plugins/1password/skills/1password-environments/SKILL.md",
            baseline: "6e6395d7bc064f814a2e16185e0ac0b79c240b49"),
        .init(
            name: "Palo Alto Networks · Prisma AIRS", purpose: "Vendor integration for AI application protection.",
            repo: "PaloAltoNetworks/prisma-airs-integrations", path: "Anthropic/claude-code-skill/SKILL.md",
            baseline: "81d4ef64cb7e34292f2a2e2453945550174ef317"),
        .init(
            name: "OWASP · Security guidance", purpose: "ASVS guidance for secure development.",
            repo: "OWASP/secure-agent-playbook", path: "plugins/code-security-skills/skills/security-guidance/SKILL.md",
            baseline: "e50d95134a729d3b80b6aaa61db17ee90c95e8be"),
        .init(
            name: "Cloudflare · Audit reports", purpose: "Existing reports are read locally during security reviews.",
            repo: "cloudflare/security-audit-skill", path: "skills/security-audit/SKILL.md",
            baseline: "da5b0432f42bb1fdf5beb244ec334fe1837c2e2e"),
    ]
}

enum SkillUpdates {
    private struct Tree: Decodable {
        struct Item: Decodable { let path, sha: String }
        let tree: [Item]
        let truncated: Bool
    }

    static func externalVersions() async -> [String: String] {
        let session = makeSession()
        defer { session.invalidateAndCancel() }
        return await withTaskGroup(of: [String: String].self) { group in
            for (repo, skills) in Dictionary(grouping: ExternalSkill.all, by: \.repo) {
                group.addTask {
                    let url = "https://api.github.com/repos/\(repo)/git/trees/main?recursive=1"
                    guard let text = try? await read(url, session: session, limit: 1_000_000),
                        let response = try? JSONDecoder().decode(Tree.self, from: Data(text.utf8)),
                        !response.truncated
                    else { return [:] }
                    var result = [String: String]()
                    for skill in skills {
                        if let file = response.tree.first(where: { $0.path == skill.path }),
                            SkillRevision.validCommit(file.sha)
                        {
                            result[skill.id] = file.sha
                        }
                    }
                    return result
                }
            }
            var result = [String: String]()
            for await values in group { result.merge(values) { _, latest in latest } }
            return result
        }
    }

    private static func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 25
        return URLSession(configuration: config, delegate: NoSkillRedirects(), delegateQueue: nil)
    }
    static func fetch(_ sources: [SkillSource] = SkillSource.all) async -> [String: SkillRevision] {
        let session = makeSession()
        defer { session.invalidateAndCancel() }
        return await withTaskGroup(of: [String: SkillRevision].self) { group in
            for (repo, entries) in Dictionary(grouping: sources, by: \.repo) {
                group.addTask {
                    var results = [String: SkillRevision]()
                    guard
                        let commit = try? await read(
                            "https://api.github.com/repos/\(repo)/commits/main", session: session, sha: true),
                        SkillRevision.validCommit(commit)
                    else { return results }
                    for source in entries {
                        if Task.isCancelled { break }
                        let url = "https://raw.githubusercontent.com/\(repo)/\(commit)/\(source.path)"
                        if let body = try? await read(url, session: session) {
                            results[source.id] = SkillRevision(commit: commit, body: body)
                        }
                    }
                    return results
                }
            }
            var results = [String: SkillRevision]()
            for await values in group { results.merge(values) { _, latest in latest } }
            return results
        }
    }

    private static func read(_ address: String, session: URLSession, sha: Bool = false, limit: Int = 192_000)
        async throws -> String
    {
        guard let url = URL(string: address) else { throw URLError(.badURL) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        if sha { request.setValue("application/vnd.github.sha", forHTTPHeaderField: "Accept") }
        let (bytes, response) = try await session.bytes(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.url == url else {
            throw URLError(.badServerResponse)
        }
        var data = Data()
        for try await byte in bytes {
            guard data.count < (sha ? 80 : limit) else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        guard let text = String(data: data, encoding: .utf8) else { throw URLError(.cannotDecodeContentData) }
        return sha ? text.trimmingCharacters(in: .whitespacesAndNewlines) : text
    }
}
