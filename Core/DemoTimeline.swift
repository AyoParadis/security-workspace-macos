import Foundation

enum DemoChapter: String, CaseIterable, Identifiable {
    case welcome = "Security Workspace"
    case sources = "Connect a project"
    case projects = "Review multiple projects"
    case skills = "Dependency check"
    case scope = "Choose what to share"
    case updates = "Check skill updates"
    case tools = "Bring in other tools"
    case scan = "Follow the review"
    case report = "Rank the findings"
    case detail = "Inspect the evidence"
    case plan = "Choose a fix"
    case agent = "Work with an agent"
    case diff = "Review the changes"
    case verify = "Verify and recheck"
    case history = "Compare reviews"
    case settings = "Keep history private"
    case service = "Your first review"
    var id: String { rawValue }
    var caption: String {
        switch self {
        case .welcome: "Meet Luma, a sample app about to launch. Let’s see what needs fixing before customers sign up."
        case .sources:
            "Choose a local folder, a file or a repository. For a compiled app, connect the source for a fuller review."
        case .projects: "Select one project or queue several. Each one gets its own review and keeps its own history."
        case .scope:
            "Local checks run on your Mac. For a Codex review, preview the files first and keep private ones out."
        case .skills:
            "The local dependency check found Next.js and Supabase. Choose matching skills or ask Codex to prioritize them."
        case .updates: "Check the publisher’s latest version. Compare the instructions before approving an update."
        case .tools: "Import existing reports or prepare a Wiz task for your agent. Imported findings stay read-only."
        case .scan:
            "Follow each stage as files are checked. Open activity to see progress or add a skill during a Codex review."
        case .report:
            "Start with the highest risk. Filter by severity or category to separate security issues from quality and polish."
        case .detail:
            "Luma records customer email addresses in its logs. Open the finding to see where it happens and what to change."
        case .plan:
            "Fix selected findings, choose a severity, or address all eligible issues. Taste suggestions stay separate."
        case .agent:
            "Send the finding to Codex or Claude Code. Check the task and the agent’s permissions before starting."
        case .diff: "Compare the change. Luma keeps a useful sign-in event without recording the customer’s email."
        case .verify:
            "Run an approved check on a temporary copy. Recheck the changed files and keep the option to undo."
        case .history:
            "Compare the new review with the first one. Unchanged files can reuse results when the review settings match."
        case .settings:
            "Review history and undo copies stay on this Mac. Open Demo mode in Settings to replay this tour."
        case .service:
            "Close the demo and choose a project you trust. Leave Codex off to keep the review local."
        }
    }
}

enum DemoCut: String, CaseIterable {
    case launch = "Launch"
    case tutorial = "Tutorial"
    var chapters: [DemoChapter] {
        switch self {
        case .launch: [.welcome, .sources, .skills, .scan, .report, .detail, .diff, .verify, .service]
        case .tutorial: DemoChapter.allCases
        }
    }
}

struct DemoTimeline {
    private(set) var cut = DemoCut.launch
    private(set) var seconds = 7
    private(set) var index = 0
    private(set) var tick = 0
    private(set) var playing = false
    var chapter: DemoChapter { cut.chapters[index] }
    var last: Bool { index == cut.chapters.count - 1 }
    var fraction: Double { Double(tick) / Double(seconds * 10) }
    var finished: Bool { last && fraction >= 1 }
    mutating func jump(_ position: Int) {
        index = min(max(position, 0), cut.chapters.count - 1)
        tick = 0
    }
    mutating func select(_ newCut: DemoCut) {
        cut = newCut
        playing = false
        jump(0)
    }
    mutating func toggle() {
        if finished { jump(0) }
        playing.toggle()
    }
    mutating func advance() {
        guard playing else { return }
        tick += 1
        if fraction >= 1 {
            if last { playing = false } else { jump(index + 1) }
        }
    }
    mutating func setDuration(_ duration: Int) {
        let progress = fraction
        seconds = max(1, duration)
        tick = Int(progress * Double(seconds * 10))
    }
    var subtitles: String {
        func stamp(_ value: Int) -> String {
            String(format: "%02d:%02d:%02d,000", value / 3600, (value / 60) % 60, value % 60)
        }
        return cut.chapters.enumerated().map { n, scene in
            let words = scene.caption.split(separator: " ")
            let middle = words.count / 2
            let lines = [words.prefix(middle), words.suffix(from: middle)].map { $0.joined(separator: " ") }
            return "\(n+1)\n\(stamp(n*seconds)) --> \(stamp((n+1)*seconds))\n" + lines.joined(separator: "\n") + "\n"
        }.joined(separator: "\n")
    }
}

/// Only the built-in fixture is accepted. No project, persistence or agent access.
struct SampleProject {
    enum Step { case ready, found, preview, applied, verified, failed }
    static let original = "api_key" + #" = "FAKE_WEATHER_KEY_1234""#
    static let replacement = #"api_key = environ["WEATHER_KEY"]"#
    private(set) var step = Step.ready
    private(set) var finding: Finding?
    private(set) var line = original
    var source: String { "from os import environ\n\n" + line }

    mutating func advance() {
        switch step {
        case .ready, .applied:
            var inventory = Inventory()
            let flagged = inventory.inspectCredentials(source, path: "weather.py")
            finding = inventory.credentialFindings.first
            if step == .ready {
                step = finding == nil ? .failed : .found
            } else {
                step = flagged ? .failed : .verified
            }
        case .found: step = .preview
        case .preview:
            finding = nil
            line = Self.replacement
            step = .applied
        case .verified, .failed: self = SampleProject()
        }
    }
}
