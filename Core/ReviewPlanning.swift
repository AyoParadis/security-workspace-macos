import Foundation

/// Shared limits for the source preview, automated reviews and proposed edits.
enum ReviewLimits {
    static let sourceBytes = 90_000
    static let filesPerGroup = 18
}

extension SourceFile {
    static func excludedFromSource(_ path: String) -> Bool {
        // Project skills have a separate, version-specific approval path.
        CloudflareReports.localOnly(path) || (path.hasPrefix("skills/") && path.hasSuffix("/SKILL.md"))
    }
    var requiresLocalReview: Bool {
        Self.excludedFromSource(path) || text.utf8.count > ReviewLimits.sourceBytes
    }
}

struct ReviewGroups {
    private(set) var chunks = [[SourceFile]]()
    private(set) var localCount = 0
    private(set) var oversizedCount = 0

    init(files: [SourceFile], review: Review) {
        var group = [SourceFile]()
        var bytes = 0
        for file in files {
            guard review.canSend(file.path) else {
                localCount += 1
                continue
            }
            let size = file.text.utf8.count
            guard size <= ReviewLimits.sourceBytes else {
                oversizedCount += 1
                continue
            }
            if group.count == ReviewLimits.filesPerGroup || bytes + size > ReviewLimits.sourceBytes {
                chunks.append(group)
                group = []
                bytes = 0
            }
            group.append(file)
            bytes += size
        }
        if !group.isEmpty { chunks.append(group) }
    }
}

extension Finding {
    var supportsLocalFix: Bool { area == .taste && topic == "trailingWhitespace" && !reportOnly }
}

/// The plan, selection button and severity menu must use the same eligibility rules.
struct FixSelection {
    let editable: [Finding]
    let picked: [Finding]
    let targets: [Finding]
    let byLevel: [Level: [Finding]]
    let requiresAgent: Bool
    let onlyTaste: Bool

    init(review: Review, shown: [Finding], selected: Set<UUID>) {
        let editable = shown.filter { !$0.reportOnly }
        let picked = editable.filter { selected.contains($0.id) }
        let issues = editable.filter { $0.level != .taste }
        let defaults = issues.isEmpty ? editable : issues
        let targets = picked.isEmpty ? defaults : picked
        func automatic(_ finding: Finding) -> Bool {
            review.canSend(finding.path) || finding.supportsLocalFix
        }
        self.editable = editable
        self.picked = picked
        self.targets = targets
        onlyTaste = issues.isEmpty && !editable.isEmpty
        requiresAgent = !targets.allSatisfy(automatic)
        byLevel = picked.isEmpty ? Dictionary(grouping: editable.filter(automatic), by: \.level) : [:]
    }
}

/// Compute project order and the recommended review once, outside sort comparisons.
struct OverviewSummary {
    let latest: [Review]
    let stopped: [Review]
    let remaining: Set<UUID>
    let projects: [Project]
    let findings: [Finding]
    let recommended: Review?

    init(library: Library) {
        let current = library.latestReviews
        let reviewed = current.filter { $0.status.hasResults }
        latest = reviewed
        stopped = current.filter { !$0.status.active && !$0.status.hasResults }
        remaining = Set(library.projects.map(\.id)).subtracting(current.map(\.project))
        var ranks = [UUID: Int]()
        var open = [Finding]()
        for review in reviewed {
            for finding in review.findings where !finding.fixed {
                open.append(finding)
                ranks[review.project] = min(ranks[review.project] ?? .max, finding.level.order)
            }
        }
        findings = open
        func rank(_ project: UUID) -> Int { ranks[project] ?? .max }
        projects = library.projects.sorted { rank($0.id) < rank($1.id) }
        recommended = reviewed.filter { ranks[$0.project] != nil }.min { rank($0.project) < rank($1.project) }
    }
}
