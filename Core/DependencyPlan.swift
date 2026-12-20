import Foundation

/// Direct declarations only. Never resolve a package, run a build or read a registry.
struct DependencyManifest {
    let path: String
    let packages: Set<String>
    let incomplete: Bool

    init?(_ file: SourceFile) {
        path = file.path
        let name = (file.path as NSString).lastPathComponent
        var names = Set<String>()
        var invalid = false
        switch name {
        case "package.json":
            if let json = try? JSONSerialization.jsonObject(with: Data(file.text.utf8)) as? [String: Any] {
                for key in ["dependencies", "devDependencies", "optionalDependencies", "peerDependencies"] {
                    guard let section = json[key] else { continue }
                    guard let deps = section as? [String: Any] else {
                        invalid = true
                        continue
                    }
                    for (package, version) in deps {
                        if version is String { names.insert(package) } else { invalid = true }
                    }
                }
            } else {
                invalid = true
            }
        case "requirements.txt", "requirements-dev.txt":
            for line in file.text.split(whereSeparator: \.isNewline) {
                let spec = line.trimmingCharacters(in: .whitespaces)
                if spec.isEmpty || spec.hasPrefix("#") { continue }
                if spec.hasPrefix("-") || spec.contains("://") {
                    invalid = true
                    continue
                }
                let package = spec.prefix { $0.isLetter || $0.isNumber || "-_.".contains($0) }
                if !package.isEmpty { names.insert(package.lowercased().replacingOccurrences(of: "_", with: "-")) }
            }
        case "Package.swift":
            let source = file.text.split(separator: "\n").filter {
                !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//")
            }.joined(separator: "\n")
            for match in Self.swiftPackages.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                let value = (source as NSString).substring(with: match.range(at: 1))
                if let last = value.split(separator: "/").last {
                    let component = String(last).lowercased()
                    names.insert(component.hasSuffix(".git") ? String(component.dropLast(4)) : component)
                }
            }
            if source.contains(".package(") && names.isEmpty { invalid = true }
        case "composer.json":
            if let json = try? JSONSerialization.jsonObject(with: Data(file.text.utf8)) as? [String: Any] {
                for key in ["require", "require-dev"] {
                    if let deps = json[key] as? [String: Any] { names.formUnion(deps.keys.filter { $0.contains("/") }) }
                }
            } else {
                invalid = true
            }
        default: return nil
        }
        packages = names.filter { name in
            !name.isEmpty && name.utf8.count <= 214
                && name.utf8.allSatisfy {
                    (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0)
                        || [45, 46, 47, 64, 95].contains($0)
                }
        }
        incomplete = invalid || packages.count != names.count
    }

    private static let swiftPackages = try! NSRegularExpression(
        pattern: #"\.package\s*\(\s*(?:name\s*:\s*"[^"]+"\s*,\s*)?(?:url|path)\s*:\s*"([^"]+)""#)
}

/// One snapshot powers the first screen, file exclusions and review authorization.
/// Never keep source bodies in the sheet after the local inventory completes.
struct ReviewPreview {
    struct File: Identifiable {
        let project: UUID
        let path: String
        let display: String
        var id: String { project.uuidString + "/" + path }
    }
    var evidence = [UUID: StackEvidence]()
    var hashes = [UUID: [String: String]]()
    var files = [File]()
    var skipped = 0
    var local = 0
    var limited = [String]()
    var failed = [String]()

    static func read(_ projects: [Project]) throws -> ReviewPreview {
        var result = ReviewPreview()
        for (i, project) in projects.enumerated() {
            try Task.checkCancellation()
            do {
                let inventory = try Inventory.read(project)
                guard !inventory.files.isEmpty || !inventory.credentialFindings.isEmpty || SecretReview.supported(project) else {
                    result.failed.append(project.name)
                    continue
                }
                result.hashes[project.id] = inventory.hashes
                result.evidence[project.id] = StackEvidence(inventory.files)
                if inventory.limited { result.limited.append(project.name) }
                result.skipped += inventory.skipped
                for file in inventory.files {
                    if file.requiresLocalReview {
                        result.local += 1
                        continue
                    }
                    let prefix = projects.count == 1 ? "" : "\(i+1). \(project.name)/"
                    result.files.append(File(project: project.id, path: file.path, display: prefix + file.path))
                }
            } catch {
                try Task.checkCancellation()
                result.failed.append(project.name)
            }
        }
        return result
    }
}

struct DependencyScope {
    let stack: Set<Technology>
    let packages: Set<String>
    func supports(_ skill: Skill, project: UUID?) -> Bool {
        if let owner = skill.projectID, owner != project { return false }
        if let package = skill.requiredPackage { return packages.contains(package) }
        return stack.isSuperset(of: skill.technologies)
    }
}
extension StackEvidence {
    func scope(excluding hidden: Set<String>) -> DependencyScope {
        DependencyScope(
            stack: matching(excluding: hidden),
            packages: Set(manifests.filter { !hidden.contains($0.path) }.flatMap(\.packages)))
    }
}
/// Enabling Codex by picking a specialist only opts in matching projects.
enum ReviewAccess {
    case local, selectedSkills, all
    func projects(for selections: [UUID: [String: String]]) -> Set<UUID> {
        switch self {
        case .local: return []
        case .selectedSkills: return Set(selections.compactMap { id, skills in skills.isEmpty ? nil : id })
        case .all: return Set(selections.keys)
        }
    }
}

struct SkillPlan {
    let scopes: [UUID: DependencyScope]
    let matches: [Skill]
    let catalog: [SkillSource]
    let gaps: [Technology]
    let detected: Set<Technology>
    let packages: Set<String>
    let incomplete: Int

    init(evidence: [UUID: StackEvidence], hidden: [UUID: Set<String>], skills: [Skill]) {
        let contexts = Dictionary(
            uniqueKeysWithValues: evidence.map { id, profile in (id, profile.scope(excluding: hidden[id] ?? [])) })
        scopes = contexts
        let technologies = Set(contexts.values.flatMap(\.stack))
        detected = technologies
        let manifests = evidence.flatMap { id, profile in
            profile.manifests.filter { hidden[id]?.contains($0.path) != true }
        }
        packages = Set(contexts.values.flatMap(\.packages))
        incomplete = manifests.filter(\.incomplete).count
        let available = skills.filter { skill in
            guard skill.technology != nil || skill.requiredPackage != nil else { return false }
            return contexts.contains { id, context in context.supports(skill, project: id) }
        }
        matches = available.sorted { lhs, rhs in
            if (lhs.blockedReason == nil) != (rhs.blockedReason == nil) { return lhs.blockedReason == nil }
            if lhs.builtIn != rhs.builtIn { return lhs.builtIn }
            if lhs.recommended != rhs.recommended { return lhs.recommended }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
        let installed = Set(available.map(\.id))
        catalog = SkillSource.all.filter { source in
            let required = Technology.forSkill(source.title)
            return !required.isEmpty && !installed.contains(source.id)
                && contexts.values.contains { $0.stack.isSuperset(of: required) }
        }
        gaps = technologies.filter { tech in
            contexts.contains { id, scope in
                scope.stack.contains(tech)
                    && !available.contains {
                        $0.blockedReason == nil && $0.technologies.contains(tech) && scope.supports($0, project: id)
                    }
            }
        }.sorted { $0.rawValue < $1.rawValue }
    }
    // Only the app's fixed vocabulary is eligible for this optional request.
    // No project labels, package names, source text or third-party instructions.
    var priorityChoices: [Technology] {
        let usable = Set(matches.filter { $0.blockedReason == nil }.compactMap(\.technology))
        return Technology.allCases.filter(usable.contains)
    }
}

extension Codex {
    static func prioritized(_ choices: [Technology]) async throws -> [Technology] {
        guard choices.count > 1 else { return choices }
        let prompt = """
            Rank up to three of these technologies for a defensive code-quality and configuration review.
            Prioritize privacy, permission defaults, reliability and efficient data handling.
            Use only the exact names provided. Do not use tools. Do not infer findings.
            \(choices.map(\.rawValue).joined(separator:", "))
            """
        let rows = try await response(prompt: prompt, array: "priorities", fields: ["technology": "string"])
        return try validatePriorities(rows.compactMap { $0["technology"] as? String }, choices: choices)
    }
    static func validatePriorities(_ names: [String], choices: [Technology]) throws -> [Technology] {
        var result = [Technology]()
        for name in names {
            if let tech = Technology(rawValue: name), choices.contains(tech), !result.contains(tech) {
                result.append(tech)
            }
        }
        guard !result.isEmpty else { throw WorkspaceError("No matching suggestions. Use the local matches or retry.") }
        return Array(result.prefix(3))
    }
}
