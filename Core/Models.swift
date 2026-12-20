import CryptoKit
import Foundation

func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
func hashText(_ text: String) -> String { digest(Data(text.utf8)) }
enum Area: String, Codable, CaseIterable, Identifiable {
    case security = "Security"
    case quality = "Code Quality"
    case taste = "Taste"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .security: "shield.lefthalf.filled"
        case .quality: "curlybraces"
        case .taste: "paintbrush.pointed"
        }
    }
    var detail: String {
        switch self {
        case .security: "Secrets in code, Git history and Mac apps, plus permissions and advisories"
        case .quality: "Logic, reliability, speed and network usage"
        case .taste: "Readability, interface design and copy"
        }
    }
}
enum Level: String, Codable, CaseIterable, Identifiable {
    case critical = "Critical"
    case high = "High"
    case moderate = "Moderate"
    case low = "Low"
    case taste = "Taste"
    var id: String { rawValue }
    var order: Int { Self.allCases.firstIndex(of: self) ?? 4 }
}
enum SourceKind: String, Codable {
    case folder = "Folder"
    case git = "Repository"
    case github = "GitHub"
    case remote = "Git"
    case file = "File"
    case app = "Application"
    var symbol: String {
        switch self {
        case .git, .github, .remote: "point.3.connected.trianglepath.dotted"
        case .file: "doc.text"
        case .app: "app.dashed"
        case .folder: "folder"
        }
    }
}
struct Project: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var path: String
    var kind: SourceKind
    var remote: String?
    var updated = Date()
    var approvals: [String: String] = [:]
    var modes: [Area] = [.security, .quality]
    var localPaths: Set<String>?
    var useAI = false
    var verifiedCommand: String?
    var commandFingerprint: String?
    var url: URL { URL(fileURLWithPath: path) }
    var root: URL { kind == .file ? url.deletingLastPathComponent() : url }
    var managed: Bool { url.path.hasPrefix(WorkspacePaths.repos.path + "/") }
}
enum WorkspacePaths {
    static let home = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Security Workspace", isDirectory: true)
    static let repos = home.appendingPathComponent("Repositories", isDirectory: true)
    static func privateDirectory(_ folder: URL) throws {
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
}
struct Skill: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var summary: String
    var area: Area
    var body: String
    var file: String?
    var recommended = false
    var blockedReason: String?
    var projectID: UUID?
    var requiredPackage: String?
    var version: String { hashText(body) }
    var builtIn: Bool { file == nil }
}
struct Finding: Identifiable, Codable, Hashable {
    var commitID: String?
    var bundleString: Bool?
    var locationLabel: String {
        if let commitID { return "\(commitID.prefix(10)) · \(path) · line \(line)" }
        if bundleString == true { return "\(path) · string \(line)" }
        return skill == CloudflareReports.skill.title ? "\(path) · entry \(line)" : "\(path) · line \(line)"
    }
    var reportOnly: Bool {
        let lower = path.lowercased()
        return skill == "Secret detection" || confidence == "Reported" || CloudflareReports.localOnly(path) || lower.hasSuffix(".sarif")
            || lower.hasSuffix("audit.json")
    }
    var id = UUID()
    var area: Area
    var level: Level
    var title: String
    var path: String
    var line: Int
    var evidence: String
    var reason: String
    var remedy: String
    var skill: String
    var confidence = "High"
    var fixed = false
    var carried = false
    var topic: String {
        let detail = (title + " " + evidence + " " + remedy).lowercased()
        if detail.contains("trailing") && (detail.contains("space") || detail.contains("whitespace")) {
            return "trailingWhitespace"
        }
        if detail.contains("count can never be negative")
            || detail.range(of: #"\.(length|count)\s*<\s*0"#, options: .regularExpression) != nil
        {
            return "negativeCount"
        }
        return title.lowercased()
    }
    var key: String { hashText([area.rawValue, path, String(line), topic + (commitID ?? "")].joined(separator: "\n")) }
    func matches(_ other: Finding) -> Bool {
        guard commitID == other.commitID, area == other.area, path == other.path, line == other.line else { return false }
        if topic == other.topic { return true }
        if topic == "trailingWhitespace" || other.topic == "trailingWhitespace" { return false }
        let a = evidence.filter { !$0.isWhitespace }
        let b = other.evidence.filter { !$0.isWhitespace }
        guard min(a.count, b.count) >= 8 else { return false }
        return a.contains(b) || b.contains(a)
    }
}
enum RunStatus: String, Codable {
    case queued, running, completed, partial, cancelled, failed, interrupted
    var hasResults: Bool { self == .completed || self == .partial }
    var active: Bool { self == .running || self == .queued }
    var title: String { self == .partial ? "Partial review" : rawValue.capitalized }
}
struct Entry: Identifiable, Codable {
    var id = UUID()
    var time = Date()
    var text: String
}
struct Review: Identifiable, Codable {
    var id = UUID()
    var project: UUID
    var name: String
    var modes: [Area]
    var ai: Bool
    var full: Bool
    var status = RunStatus.queued
    var started = Date()
    var updated = Date()
    var stage = 0
    var hashes: [String: String] = [:]
    var localPaths: Set<String>?
    func canSend(_ path: String) -> Bool {
        ai && !SourceFile.excludedFromSource(path) && localPaths?.contains(path) != true
    }
    var secretSummary: String?
    var reportSummary: String?
    var skipped = 0
    var checked = 0
    var reused = 0
    var completedSkills = 0
    var rulesVersion: String?
    var selected: [String: String] = [:]
    var detectedStack: [String]?
    var eligiblePackageSkills: [String: String]?
    func matches(_ skill: Skill) -> Bool {
        if let owner = skill.projectID, owner != project { return false }
        if skill.requiredPackage != nil { return eligiblePackageSkills?[skill.id] == skill.version }
        return skill.technologies.allSatisfy { detectedStack?.contains($0.rawValue) == true }
    }
    var events: [Entry] = []
    var findings: [Finding] = []
    var previous: [String] = []
    var baseline: Bool = false
    var acceptsSkills: Bool { ai && status.active && stage < 2 }
    var fileProgress: String {
        if status == .queued { return "Waiting to start" }
        if hashes.isEmpty && (secretSummary != nil || findings.contains(where: { $0.skill == "Secret detection" })) { return "Local secret check only" }
        if hashes.isEmpty { return status.active ? "Preparing files…" : "No files checked" }
        return "\(checked) of \(hashes.count) \(hashes.count == 1 ? "file" : "files")"
    }
    var openCount: Int { findings.count { !$0.fixed } }
    var outstanding: [Finding] { findings.filter { !$0.fixed }.sorted { $0.level.order < $1.level.order } }
    var newCount: Int {
        let old = Set(previous)
        return outstanding.filter { !old.contains($0.key) }.count
    }
    var resolved: Int { Set(previous).subtracting(outstanding.map(\.key)).count }
    var totals: [Level: Int] {
        findings.reduce(into: [:]) { counts, finding in
            if !finding.fixed { counts[finding.level, default: 0] += 1 }
        }
    }
    var label: String { events.last?.text ?? "Waiting for a review slot" }
    static let steps = ["Prepare", "Review", "Consolidate", "Plan fixes", "Finish"]
    mutating func record(_ line: String) {
        updated = Date()
        events.append(Entry(text: line))
    }
    mutating func includeCredentials(from inventory: Inventory) {
        guard modes.contains(.security), !inventory.credentialFindings.isEmpty else { return }
        merge(inventory.credentialFindings)
        record("Local secret check found \(inventory.credentialFindings.count) possible credentials. Values are hidden. These files were excluded from other checks.")
    }
    mutating func merge(_ items: [Finding]) {
        guard !items.isEmpty else { return }
        var indices = Dictionary(grouping: findings.indices, by: { findings[$0].path })
        for item in items {
            if let i = indices[item.path]?.first(where: { findings[$0].matches(item) }) {
                if item.level.order < findings[i].level.order {
                    let originalID = findings[i].id
                    findings[i] = item
                    findings[i].id = originalID
                }
                continue
            }
            indices[item.path, default: []].append(findings.count)
            findings.append(item)
        }
    }
}
struct Change: Codable, Identifiable {
    var id = UUID()
    var path: String
    var before: Data
    var after: Data
    var issues: [UUID]
}
struct Batch: Codable, Identifiable {
    enum State: String, Codable { case proposed, applying, applied, reverted, conflict }
    var id = UUID()
    var project: UUID
    var run: UUID
    var date = Date()
    var changes: [Change]
    var state = State.proposed
    var note: String
}
struct WorkspaceError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
struct Library: Codable {
    // Reviews are stored newest first, including interrupted attempts.
    var latestReviews: [Review] {
        var seen = Set<UUID>()
        return reviews.filter { seen.insert($0.project).inserted }
    }
    var projects: [Project] = []
    var reviews: [Review] = []
    var installedSkills: [String: SkillRevision]?
    var attachments: [String] = []
    var batches: [Batch] = []
}
