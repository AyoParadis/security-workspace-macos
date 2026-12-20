import Foundation

enum Skills {
    static let defaults: [Skill] = [
        Skill(
            id: "privacy", title: "Privacy & permissions",
            summary: "Check declared permissions and transport settings.", area: .security,
            body:
                "Review declared data collection and platform permissions against least-privilege practices. Explain safe defaults and practical hardening steps."
        ),
        Skill(
            id: "dependencies", title: "Dependency hygiene",
            summary: "Review package sources, lockfiles and advisory reports.", area: .security,
            body:
                "Review dependency hygiene, reproducible installs and remediation of existing advisory reports. Do not invent advisories."
        ),
        Skill(
            id: "secure-defaults", title: "Secure defaults",
            summary: "Review default settings, minimum permissions and safe failure behavior.", area: .security,
            body:
                "Apply OWASP ASVS and Red Hat secure design principles to the supplied configuration. Recommend minimum permissions, explicit consent, conservative defaults and safe failure behavior. Distinguish observed settings from deployment assumptions. Do not claim compliance."
        ),
        Skill(
            id: "reliability", title: "Logic & reliability",
            summary: "Look for incorrect results, missed states and broken error handling.", area: .quality,
            body:
                "Trace intended behavior. Review logic, boundary cases, concurrency, error handling and crash prevention. Require direct evidence."
        ),
        Skill(
            id: "efficiency", title: "Performance & bandwidth",
            summary: "Review repeated work, unbounded reads and unnecessary transfers.", area: .quality,
            body:
                "Check for redundant network calls, unbounded queries, excessive rendering, memory growth, inefficient algorithms and unnecessary allocations."
        ),
        Skill(
            id: "convex", title: "Convex best practices",
            summary: "Check authorization conventions, validators, indexes and subscriptions.", area: .security,
            body:
                "Review Convex conventions for identity-derived ownership, validators, internal functions, indexes, pagination, bounded reads, stable subscriptions and schema evolution. Focus on defensive code improvements."
        ),
        Skill(
            id: "taste", title: "Interface & code polish",
            summary: "Review names, layout, copy, accessibility and interaction states.", area: .taste,
            body:
                "Review naming, readability and user experience. Consider keyboard and accessibility support, hierarchy, contrast, feedback, motion, and recovery paths. Base suggestions only on the supplied code."
        ),
    ]
    static let rulesVersion = hashText("stack-v3|" + defaults.map { $0.id + ":" + $0.version }.joined(separator: "|"))
    static let bundled = defaults + specialists + [CloudflareReports.skill]
    static func discover(_ attachments: [String], project: Project? = nil) -> [Skill] {
        discover(attachments, projects: project.map { [$0] } ?? [])
    }
    private static let defaultRoots = [
        ".codex/skills", ".agents/skills", ".claude/skills", ".codex/plugins/cache/openai-curated-remote",
    ].map { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent($0) }

    static func discover(_ attachments: [String], projects: [Project], userRoots: [URL] = defaultRoots) -> [Skill] {
        var roots = userRoots
        var owners = [String: UUID]()
        for project in projects where project.kind != .file {
            roots += [".codex/skills", ".agents/skills", ".claude/skills", "skills"].map {
                let root = project.root.appendingPathComponent($0)
                owners[root.path] = project.id
                return root
            }
        }
        var files = attachments.map { URL(fileURLWithPath: $0) }
        var localOwners = [String: UUID]()
        for root in roots {
            if Task.isCancelled { return bundled }
            guard root.resolvingSymlinksInPath().path == root.path else { continue }
            guard
                let entries = FileManager.default.enumerator(
                    at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
            else { continue }
            for case let file as URL in entries {
                if entries.level > 6 || ["node_modules", ".git"].contains(file.lastPathComponent) {
                    entries.skipDescendants()
                    continue
                }
                if file.lastPathComponent == "SKILL.md" {
                    // Enumerators can return /private/tmp for a /tmp project on macOS.
                    // Normalize the system alias before checking for links below the root.
                    let file = file.standardizedFileURL
                    files.append(file)
                    if let owner = owners[root.path], !attachments.contains(file.path) {
                        localOwners[file.path] = owner
                    }
                }
            }
        }
        var seen = Set<String>()
        var items = [Skill]()
        for file in files {
            if Task.isCancelled { return bundled }
            guard file.resolvingSymlinksInPath().path == file.path,
                (try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]).isRegularFile) == true,
                let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 0, size <= 192_000,
                let body = try? String(contentsOf: file, encoding: .utf8), seen.insert(file.path).inserted
            else { continue }
            let lines = body.prefix(4096).split(separator: "\n")
            func field(_ key: String) -> String? {
                guard let line = lines.first(where: { $0.hasPrefix(key + ":") }) else { return nil }
                return String(line.dropFirst(key.count + 1)).trimmingCharacters(
                    in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\"'|>")))
            }
            let title = field("name") ?? file.deletingLastPathComponent().lastPathComponent
            let summary =
                field("description").flatMap { $0.isEmpty ? nil : $0 }
                ?? String(lines.first(where: { $0.count > 30 }) ?? "Custom review instructions")
            let meta = (title + " " + summary).lowercased()
            let area: Area =
                ["security", "permissions", "privacy", "convex-review", "authz"].contains(where: meta.contains)
                ? .security
                : ["performance", "database", "query", "code quality"].contains(where: meta.contains)
                    ? .quality
                    : ["design", "taste", "accessibility", "copywriting"].contains(where: meta.contains)
                        ? .taste : .quality
            let relevant =
                area == .security
                || ["code quality", "code review", "performance", "architecture", "user interface", "accessibility"]
                    .contains(where: meta.contains)
            items.append(
                Skill(
                    id: file.path, title: title, summary: summary, area: area, body: body, file: file.path,
                    recommended: relevant, blockedReason: SkillChecks.problem(body), projectID: localOwners[file.path],
                    requiredPackage: Skill.packageRequirement(body)))
        }
        return bundled
            + items.sorted {
                $0.recommended != $1.recommended
                    ? $0.recommended : $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
    }
}

struct SourceFile {
    let path: String
    let text: String
    let hash: String
}
struct Inventory {
    var files = [SourceFile]()
    var skipped = 0
    var privateItems = 0
    var credentialFindings = [Finding]()
    var hashes: [String: String] { Dictionary(uniqueKeysWithValues: files.map { ($0.path, $0.hash) }) }
    func validateScope(_ expected: [String: String]) throws {
        guard hashes == expected else {
            throw WorkspaceError(
                "Project files changed since you previewed them. Review the current file list and try again.")
        }
    }
    static func privatePath(_ path: String) -> Bool {
        let directories = path.lowercased().split(separator: "/").dropLast()
        return directories.contains(where: {
            ["credentials", "secrets", "keychains", "private-keys", ".ssh", ".aws", ".gnupg", ".kube"].contains($0)
        })
            || path.unicodeScalars.contains {
                CharacterSet.controlCharacters.contains($0) || $0.properties.isBidiControl
            }
    }
    var limited = false
    var hasConvex: Bool { files.contains(where: \.convexBackend) }
    static let ignored: Set<String> = [
        ".git", ".build", "dist", "target", ".next", ".venv", "__pycache__", "Pods", "DerivedData", "node_modules",
        "vendor", "coverage", "build", "_generated", "Carthage", ".gradle", ".cache", ".swiftpm", "venv", ".idea",
        ".terraform",
    ]
    static let allowed = Set(
        "swift m mm h c cpp cc hpp go rs rb java kt kts cs js mjs cjs mts cts ts tsx jsx json jsonc sarif py php html css scss vue svelte md mdx toml yml yaml xml plist entitlements sql sh zsh bash gradle dart lua ex exs fs scala hs tex txt lock graphql proto r tsconf xcconfig pbxproj"
            .split(separator: " ").map(String.init))
    static func secretFile(_ path: String) -> Bool {
        let name = (path as NSString).lastPathComponent.lowercased()
        return privatePath(path) || name.hasPrefix(".env") || name.contains("credential") || name.contains("secret")
            || name.hasPrefix("id_rsa") || name.hasPrefix("id_ed")
            || [
                ".npmrc", ".netrc", ".pypirc", "auth.json", "google-services.json", "googleservice-info.plist",
                "config.toml.bak", "tokens.json", "token.json", "cookies.txt", "cookies.json", "service-account.json",
                "local.properties", "kubeconfig", "id_dsa", "id_ecdsa",
            ].contains(name)
            || [
                "key", "p8", "jks", "ovpn", "tfstate", "keychain-db", "pem", "p12", "cer", "pfx", "mobileprovision",
                "keystore", "sqlite", "db", "kdbx",
            ].contains(
                (name as NSString).pathExtension)
    }
    private static let sensitivePattern = try! NSRegularExpression(
        pattern:
            #"(?im)-----BEGIN [^\n]*PRIVATE KEY|(?:gh[pousr]_|github_pat_|sk-(?:live-|proj-)?|AKIA|xox[baprs]-)[A-Za-z0-9_-]{12,}|(?:password|bearer|private[_-]?key|token|secret|api[_-]?key)[\s"']{0,4}[:= ]\s*["']?[A-Za-z0-9._+/=-]{8,}|://[^\s/:]+:[^\s/@]+@|eyJ[a-zA-Z0-9_-]{10,}\.eyJ"#
    )
    // Keep broad privacy exclusions separate from reportable literal credentials.
    private static let literal = try! NSRegularExpression(pattern: #"""
        (?ixm)
        -----BEGIN\x20(?:[A-Z0-9]+\x20)*PRIVATE\x20KEY-----
        |(?:gh[pousr]_|github_pat_|sk-(?:live-|proj-|ant-)?|[sr]k_live_|xox[baprs]-|npm_|glpat-|hf_|SG\.|sb_secret_)[a-z0-9_.-]{12,}
        |(?:AKIA|ASIA)[A-Z0-9]{16}|AIza[\w-]{35}
        |eyJ[\w-]{6,}\.eyJ[\w-]{6,}\.[\w-]{6,}
        |://[^\s/:@]{1,128}:[^\s/@$]{3,}@
        |\bbearer[\x20\t]+[a-z0-9._+/=-]{8,}
        |(?:password|passwd|pwd|token|secret|(?:api|access|private|signing|encryption)[_.-]?key)
          ["']?[\x20\t]*(?::[\x20\t]*(?:String|str)[?]?[\x20\t]*)?(?:=|:|</key>\s*<string>|">)[\x20\t]*@?
          (?:["'`](?!\$|\\\()[^"'\x60\r\n]{4,}["'`]|(?!process\.|os\.|env\.|System\.|[a-z_]+\()[a-z0-9_./+!@\x23=-]{8,}(?=[\s,;<]|$))
        """#)
    static func sensitive(_ text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        return sensitivePattern.firstMatch(in: text, range: range) != nil
            || literal.firstMatch(in: text, range: range) != nil
    }
    private mutating func inspectCredentials(_ text: String, path: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        let source = text as NSString
        var line = 1, offset = 0, last = 0
        var findings = [Finding]()
        let remaining = 500 - credentialFindings.count
        var truncated = false
        Self.literal.enumerateMatches(in: text, range: range) { match, _, stop in
            guard let match else { return }
            if findings.count >= remaining {
                stop.pointee = true
                truncated = true
                return
            }
            while offset < match.range.location {
                if source.character(at: offset) == 10 { line += 1 }
                offset += 1
            }
            guard last != line else { return }
            last = line
            findings.append(Finding(
                area: .security, level: .high, title: "Possible hardcoded secret", path: path, line: line,
                evidence: "This line looks like it contains a credential. The value is hidden.",
                reason: "Anyone who can read this file may be able to use the credential.",
                remedy: "Check the line locally. If the credential was shared or committed, revoke or rotate it. Remove it from the code and use a secret manager.",
                skill: "Secret detection", confidence: "Medium"))
        }
        if truncated { limited = true }
        credentialFindings += findings
        return truncated || last != 0 || Self.sensitivePattern.firstMatch(in: text, range: range) != nil
    }
    static func read(_ p: Project) throws -> Inventory {
        let fm = FileManager.default
        let root = p.root.standardizedFileURL
        guard p.url.resolvingSymlinksInPath().path == p.url.path else {
            throw WorkspaceError("This project now points to a different location. Reconnect it to continue.")
        }
        guard fm.isReadableFile(atPath: p.path) else {
            throw WorkspaceError("This project moved or access changed. Reconnect its folder in Projects.")
        }
        var result = Inventory()
        var bytes = 0
        var inspected = 0
        func add(_ input: URL) {
            let url = input.standardizedFileURL
            let path = String(url.path.dropFirst(root.path.count + 1))
            let localOnly = secretFile(path) || path.split(separator: "/").contains { $0.hasPrefix(".") }
                || ["properties", "ini", "conf", "config", "pem", "p8", "key", "env", "tf", "tfvars", "strings"].contains(url.pathExtension.lowercased())
            if privatePath(path) || sensitive(path) || (try? url.resourceValues(forKeys: [.linkCountKey]).linkCount) != 1
            {
                result.skipped += 1
                result.privateItems += 1
                return
            }
            guard url.path.hasPrefix(root.path + "/"),
                url.resolvingSymlinksInPath().path == url.path,
                let attrs = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                attrs.isRegularFile == true, let size = attrs.fileSize, size <= 500_000,
                localOnly || p.kind == .file || allowed.contains(url.pathExtension.lowercased())
                    || ["Dockerfile", "Makefile", "Gemfile", "Containerfile"].contains(url.lastPathComponent),
                let data = try? Data(contentsOf: url)
            else {
                result.skipped += 1
                return
            }
            var readable = data
            if (p.kind == .app || url.pathExtension == "plist"), data.starts(with: "bplist".utf8),
                let object = try? PropertyListSerialization.propertyList(from: data, format: nil),
                let xml = try? PropertyListSerialization.data(fromPropertyList: object, format: .xml, options: 0)
            {
                readable = xml
            }
            guard let text = String(data: readable, encoding: .utf8), !text.contains("\0") else {
                result.skipped += 1
                return
            }
            guard bytes + size <= 80_000_000, inspected < 20000 else {
                result.limited = true
                result.skipped += 1
                return
            }
            bytes += size
            inspected += 1
            if result.inspectCredentials(text, path: path) || localOnly {
                result.privateItems += 1
                result.skipped += 1
                return
            }
            result.files.append(SourceFile(path: path, text: text, hash: digest(data)))
        }
        if p.kind == .file {
            add(p.url)
        } else if p.kind == .app {
            add(root.appendingPathComponent("Contents/Info.plist"))
            result.limited = true
        } else if let entries = fm.enumerator(
            at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsPackageDescendants],
            errorHandler: { _, _ in
                result.limited = true
                return true
            })
        {
            for case let url as URL in entries {
                try Task.checkCancellation()
                let name = url.lastPathComponent
                let attributes = try? url.resourceValues(forKeys: [.isDirectoryKey, .isHiddenKey])
                let allowedHidden = name == ".github" || (attributes?.isDirectory == false
                    && (name.hasPrefix(".env") || [".npmrc", ".pypirc", ".netrc"].contains(name)))
                let hidden = (name.hasPrefix(".") || attributes?.isHidden == true) && !allowedHidden
                if hidden || url.standardizedFileURL.path == WorkspacePaths.home.path || ignored.contains(url.lastPathComponent)
                    || (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true
                {
                    entries.skipDescendants()
                    result.skipped += 1
                    continue
                }
                if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true { add(url) }
            }
        } else {
            throw WorkspaceError("Choose a readable project folder in Projects.")
        }
        result.files.sort { $0.path < $1.path }
        return result
    }
    func changed(since old: Review?) -> Set<String> {
        let all = Set(files.map(\.path))
        guard let old else { return all }
        let current = Dictionary(uniqueKeysWithValues: files.map { ($0.path, $0.hash) })
        var changed = Set(all.union(old.hashes.keys).filter { current[$0] != old.hashes[$0] })
        if changed.isEmpty { return [] }
        if changed.count > 100
            || changed.contains(where: {
                ["json", "plist", "lock", "toml", "yml", "yaml", "pbxproj", "entitlements"].contains(
                    ($0 as NSString).pathExtension) || $0.hasSuffix("Package.swift")
            })
        {
            return all
        }
        var names = Set(changed.map { (($0 as NSString).lastPathComponent as NSString).deletingPathExtension })
        while true {
            let before = changed.count
            for file in files where !changed.contains(file.path) && names.contains(where: file.text.contains) {
                changed.insert(file.path)
                names.insert(((file.path as NSString).lastPathComponent as NSString).deletingPathExtension)
            }
            if changed.count == before { break }
            if changed.count > 100 { return all }
        }
        return changed
    }
}

/// Only first-party manifests, config files and source imports count as evidence.
/// Keep paths so excluding a file from Codex also removes its recommendations.
enum Technology: String, CaseIterable {
    case convex = "Convex"
    case docker = "Docker"
    case supabase = "Supabase"
    case firebase = "Firebase"
    case next = "Next.js"
    case react = "React"
    case native = "React Native"
    case swiftUI = "SwiftUI"
    case mcp = "MCP"
    case stripe = "Stripe"
    case clerk = "Clerk"
    case expo = "Expo"
    case prisma = "Prisma"
    case django = "Django"
    case fastAPI = "FastAPI"
    case flask = "Flask"
    case laravel = "Laravel"
    case vue = "Vue"
    case svelte = "Svelte"
    case sentry = "Sentry"
    case vercel = "Vercel"
    case express = "Express"

    static func package(_ name: String) -> Self? {
        switch name {
        case "convex", "convex-swift", "ConvexMobile": .convex
        case "@supabase/supabase-js", "@supabase/ssr", "Supabase", "supabase", "supabase-swift": .supabase
        case "firebase", "firebase-admin", "FirebaseCore", "FirebaseAuth", "FirebaseFirestore", "firebase-ios-sdk":
            .firebase
        case "next": .next
        case "react", "react-dom": .react
        case "react-native": .native
        case "SwiftUI": .swiftUI
        case "@modelcontextprotocol/sdk", "MCP", "mcp", "swift-sdk-mcp": .mcp
        case "stripe", "stripe-ios", "Stripe", "stripe/stripe-php", "@stripe/stripe-js", "@stripe/react-stripe-js",
            "@stripe/stripe-react-native":
            .stripe
        case "clerk", "clerk-ios", "Clerk": .clerk
        case "expo", "expo-router": .expo
        case "prisma", "@prisma/client": .prisma
        case "django": .django
        case "fastapi": .fastAPI
        case "flask": .flask
        case "laravel/framework": .laravel
        case "vue", "nuxt": .vue
        case "svelte", "@sveltejs/kit": .svelte
        case "sentry-sdk", "sentry-cocoa", "Sentry", "sentry/sentry": .sentry
        case "vercel": .vercel
        case "express": .express
        case let value where value.hasPrefix("@clerk/"): .clerk
        case let value where value.hasPrefix("@sentry/"): .sentry
        case let value where value.hasPrefix("@vercel/"): .vercel
        default: nil
        }
    }

    static func detect(_ file: SourceFile) -> Set<Self> {
        if let manifest = DependencyManifest(file) { return Set(manifest.packages.compactMap(package)) }
        return sourceSignals(file)
    }

    static func sourceSignals(_ file: SourceFile) -> Set<Self> {
        let path = file.path as NSString
        let name = path.lastPathComponent
        if ["Dockerfile", "Containerfile", "compose.yml", "compose.yaml", "docker-compose.yml", "docker-compose.yaml"]
            .contains(name) || name.hasPrefix("Dockerfile.")
        {
            return [.docker]
        }
        if name == "firebase.json" { return [.firebase] }
        if name == "convex.json" || name == "convex.config.ts" { return [.convex] }
        if file.path.hasSuffix("supabase/config.toml") && file.path.split(separator: "/").dropLast().last == "supabase"
        {
            return [.supabase]
        }
        if ["next.config.ts", "next.config.js", "next.config.mjs"].contains(name) { return [.next] }
        var found = Set<Self>()
        if name == "vercel.json" { return [.vercel] }
        if name == "schema.prisma" { return [.prisma] }
        if path.pathExtension == "py" {
            for line in file.text.split(whereSeparator: \.isNewline) {
                let words = line.split(whereSeparator: \.isWhitespace)
                guard words.count > 1, words[0] == "import" || words[0] == "from",
                    let first = words[1].split(separator: ".").first
                else { continue }
                if let tech = package(String(first).replacingOccurrences(of: "_", with: "-")) { found.insert(tech) }
            }
        } else if path.pathExtension == "swift" {
            for line in file.text.split(separator: "\n") {
                let words = line.split(whereSeparator: \.isWhitespace)
                if words.first == "import", words.count > 1, let tech = package(String(words[1])) { found.insert(tech) }
            }
        } else if file.isScript {
            let text = file.text as NSString
            for match in imports.matches(in: file.text, range: NSRange(location: 0, length: text.length)) {
                let module = text.substring(with: match.range(at: 1))
                let parts = module.split(separator: "/", omittingEmptySubsequences: false)
                let root = parts.prefix(module.hasPrefix("@") ? 2 : 1).joined(separator: "/")
                if let tech = package(root) { found.insert(tech) }
                if file.inConvexFolder && (module == "./_generated/server" || module == "../_generated/server") {
                    found.insert(.convex)
                }
            }
        }
        return found
    }
    private static let imports = try! NSRegularExpression(
        pattern:
            #"(?m)^[ \t]*(?:(?:import|export)\s+(?:[^;'"]{0,500}?\s+from\s*)?|(?:[^\n;]{0,100}?=\s*)?(?:require|import)\s*\(\s*)['"]([^'"]+)['"]"#
    )
}

extension SourceFile {
    var isScript: Bool {
        ["ts", "tsx", "js", "jsx", "mts", "cts", "mjs", "cjs"].contains((path as NSString).pathExtension)
    }
    var inConvexFolder: Bool { path.split(separator: "/").dropLast().contains("convex") }
    var convexBackend: Bool { isScript && inConvexFolder && Technology.detect(self).contains(.convex) }
}

struct StackEvidence {
    var paths = [Technology: Set<String>]()
    var manifests = [DependencyManifest]()
    init(_ files: [SourceFile]) {
        for file in files where !file.requiresLocalReview {
            if let manifest = DependencyManifest(file) {
                manifests.append(manifest)
                for tech in manifest.packages.compactMap(Technology.package) {
                    paths[tech, default: []].insert(file.path)
                }
            } else {
                for tech in Technology.sourceSignals(file) { paths[tech, default: []].insert(file.path) }
            }
        }
    }
    func matching(excluding hidden: Set<String>) -> Set<Technology> {
        Set(paths.compactMap { tech, files in files.isSubset(of: hidden) ? nil : tech })
    }
}

extension Skill {
    static func packageRequirement(_ body: String) -> String? {
        let lines = body.prefix(4096).split(whereSeparator: \.isNewline)
        guard lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---"),
            let declaration = lines[1..<end].first(where: { $0.hasPrefix("package:") })
        else { return nil }
        return String(declaration.dropFirst(8)).trimmingCharacters(
            in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\"'")))
    }
    var technologies: [Technology] {
        if let requiredPackage { return Technology.package(requiredPackage).map { [$0] } ?? [] }
        if id == "convex" { return [.convex] }
        if id.hasPrefix("stack:") { return Technology(rawValue: String(id.dropFirst(6))).map { [$0] } ?? [] }
        return Technology.forSkill(title)
    }
    var technology: Technology? { technologies.first }
    var optionalCriterion: Bool { !builtIn || technology != nil }
}
extension Technology {
    static func forSkill(_ title: String) -> [Technology] {
        let name = title.lowercased().replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "react native", with: "reactnative")
            .replacingOccurrences(of: "next.js", with: "nextjs")
        if name == "container hardening" { return [.docker] }
        if name.contains("prisma airs") { return [] }
        let words = name.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        return Technology.allCases.filter { tech in
            let key = tech.rawValue.lowercased().filter { $0.isLetter || $0.isNumber }
            return words.contains(Substring(key))
        }
    }
}

extension Skills {
    static let specialists: [Skill] = [
        (
            .docker, Area.security,
            "Check runtime permissions, build context, pinned base images and separation of build and runtime files."
        ),
        (
            .supabase, .security,
            "Check row-level security conventions, session handling and separation of server credentials from client code."
        ),
        (
            .firebase, .security,
            "Review declared access rules, identity checks and separation of client and administrator privileges."
        ),
        (
            .next, .security,
            "Review Next.js client and server boundaries, authorization in server actions and private data caching."
        ),
        (
            .react, .quality,
            "Review effect cleanup, stale state, redundant renders and repeated network requests in React components."
        ),
        (
            .native, .quality,
            "Review React Native list rendering, app lifecycle, platform differences and work on the UI thread."
        ),
        (
            .swiftUI, .quality,
            "Review SwiftUI state ownership, view identity, task cancellation, accessibility and work on the main actor."
        ),
        (.mcp, .security, "Check MCP tool permissions, consent boundaries, input validation and time limits."),
    ].map { (tech: Technology, area: Area, body: String) in
        Skill(
            id: "stack:" + tech.rawValue, title: tech.rawValue + " best practices", summary: body, area: area,
            body: body)
    }
}

extension Skills {
    static func route(
        _ approvals: [String: String], available: [Skill], areas: Set<Area>, stack: Set<Technology>,
        projectID: UUID? = nil, packages: Set<String> = []
    )
        -> [String: String]
    {
        var result = [String: String]()
        let scope = DependencyScope(stack: stack, packages: packages)
        for skill in available {
            guard let approved = approvals[skill.id], skill.optionalCriterion, skill.blockedReason == nil,
                areas.contains(skill.area), approved == skill.version
            else { continue }
            guard scope.supports(skill, project: projectID) else { continue }
            result[skill.id] = approved
        }
        return result
    }
}
