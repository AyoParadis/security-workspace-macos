import SwiftUI
import UniformTypeIdentifiers

extension DemoChapter {
    fileprivate var page: Destination {
        switch self {
        case .welcome, .service, .settings: .overview
        case .sources, .projects, .scope: .projects
        case .skills, .updates, .tools: .skills
        case .agent: .agent
        default: .reviews
        }
    }
    fileprivate var symbol: String {
        switch self {
        case .welcome, .verify: "checkmark"
        case .service: "sparkles"
        case .sources, .projects: "folder.fill"
        case .scope, .settings: "lock.fill"
        case .skills, .updates, .tools: "square.stack.3d.up.fill"
        case .scan: "waveform.path.ecg"
        case .detail, .report: "flag.fill"
        case .plan, .diff: "wrench.fill"
        case .agent: "terminal"
        case .history: "clock"
        }
    }
}

// This view has no Store, project URLs, shell or agent session. Only an explicit
// export can leave the presentation.
struct DemoMode: View {
    let exit: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @FocusState private var playerFocused: Bool
    @State private var tour = DemoTimeline()
    @State private var clean = false
    @State private var captions = true
    @State private var exportFailed = false
    @State private var exported = false
    @State private var take = 0
    private var scene: DemoChapter { tour.chapter }
    var body: some View {
        GeometryReader { geo in
            let small = geo.size.height < 700 || geo.size.width < 1020
            VStack(spacing: 0) {
                header.frame(height: 64)
                ZStack {
                    DemoScene(scene: scene, progress: tour.fraction, compact: small)
                        .id("\(scene.id)-\(take)")
                        .transition(reduced ? .identity : .opacity.combined(with: .offset(y: 10)))
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    .animation(reduced ? nil : .smooth(duration: 0.32), value: scene)
                Group {
                    if captions {
                        Text(scene.caption).font(.system(size: small ? 16 : 19, weight: .medium))
                            .multilineTextAlignment(.center).lineSpacing(3).frame(maxWidth: 810)
                            .id(scene).transition(.opacity)
                    }
                }.frame(height: small ? 72 : 88).padding(.horizontal, 36)
                    .animation(reduced ? nil : .easeInOut(duration: 0.2), value: scene)
                controls.frame(height: 74).opacity(clean ? 0 : 1).allowsHitTesting(!clean).accessibilityHidden(clean)
            }
            .background { Aurora(hero: true, page: scene.page).ignoresSafeArea() }
        }.ignoresSafeArea(.container, edges: .top)
            .focusable().focusEffectDisabled().focused($playerFocused)
            .onAppear { playerFocused = true }
            .onChange(of: clean) { playerFocused = true }
            .onKeyPress(.space) {
                tour.toggle()
                return .handled
            }
            .onKeyPress(.leftArrow) {
                move(-1)
                return .handled
            }
            .onKeyPress(.rightArrow) {
                move(1)
                return .handled
            }
            .onKeyPress("h") {
                clean.toggle()
                return .handled
            }
            .onKeyPress(.escape) {
                if clean { clean = false } else { exit() }
                return .handled
            }
            .task(id: tour.playing) {
                guard tour.playing else { return }
                let clock = ContinuousClock()
                var next = clock.now
                while !Task.isCancelled && tour.playing {
                    next += .milliseconds(100)
                    do { try await clock.sleep(until: next) } catch { return }
                    guard !Task.isCancelled else { return }
                    tour.advance()
                }
            }
            .animation(reduced ? nil : .easeOut(duration: 0.18), value: clean)
            .alert("Couldn’t save subtitles", isPresented: $exportFailed) {
                Button("Choose another location") { export() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Choose a writable folder and try again.")
            }
    }
    private var header: some View {
        HStack(spacing: 12) {
            Label("Demo", systemImage: "play.rectangle.fill").font(.headline)
                .padding(.horizontal, 12).padding(.vertical, 6).background(.white.opacity(0.12), in: Capsule())
            Text("Sample project").foregroundStyle(.secondary)
            Spacer()
            if !clean {
                Picker(
                    "Cut",
                    selection: Binding(
                        get: { tour.cut },
                        set: {
                            tour.select($0)
                            exported = false
                            take += 1
                        })
                ) {
                    ForEach(DemoCut.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.segmented).frame(width: 200)
                Spacer()
                Button("Exit demo", systemImage: "xmark", action: exit).buttonStyle(.glass)
            } else {
                Button("Show controls", systemImage: "slider.horizontal.3") { clean = false }
                    .labelStyle(.iconOnly).buttonStyle(.plain).opacity(0.45).help("Show controls (H)")
            }
        }.padding(.leading, 96).padding(.trailing, 24).background(
            Color.clear.contentShape(Rectangle()).gesture(WindowDragGesture()))
    }
    private var controls: some View {
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(tour.cut.chapters.indices, id: \.self) { i in
                    Button {
                        tour.jump(i)
                    } label: {
                        Capsule().fill(.white.opacity(0.16)).frame(height: 4)
                            .overlay {
                                GeometryReader { geo in
                                    Capsule().fill(.white).frame(
                                        width: geo.size.width
                                            * (i < tour.index ? 1 : i == tour.index ? max(0.09, tour.fraction) : 0))
                                }
                            }.frame(height: 12).contentShape(Rectangle())
                    }.buttonStyle(.plain).help(tour.cut.chapters[i].rawValue).accessibilityLabel(
                        tour.cut.chapters[i].rawValue)
                }
            }
            HStack(spacing: 14) {
                Menu("\(tour.index+1) of \(tour.cut.chapters.count) · Chapters") {
                    ForEach(tour.cut.chapters.indices, id: \.self) { i in
                        Button("\(i+1). \(tour.cut.chapters[i].rawValue)") { tour.jump(i) }
                    }
                }.fixedSize()
                Button("Restart", systemImage: "arrow.counterclockwise") { restart() }.labelStyle(.iconOnly).help(
                    "Restart this cut")
                Spacer()
                Button("Back", systemImage: "backward.end.fill") { move(-1) }.labelStyle(.iconOnly).disabled(
                    tour.index == 0
                ).help("Previous chapter (←)")
                Button(
                    tour.playing ? "Pause" : tour.finished ? "Replay" : "Play",
                    systemImage: tour.playing ? "pause.fill" : "play.fill"
                ) {
                    if tour.finished { restart() }
                    tour.toggle()
                }.buttonStyle(.glassProminent).controlSize(.large).help("Play or pause (Space)")
                Button("Next", systemImage: "forward.end.fill") { move(1) }.labelStyle(.iconOnly).disabled(tour.last)
                    .help("Next chapter (→)")
                Spacer()
                Text(exported ? "Subtitles saved" : "\(tour.seconds * tour.cut.chapters.count) sec").monospacedDigit()
                    .foregroundStyle(.secondary)
                Menu {
                    Picker(
                        "Seconds per chapter",
                        selection: Binding(
                            get: { tour.seconds },
                            set: {
                                tour.setDuration($0)
                                exported = false
                            })
                    ) {
                        ForEach([5, 7, 10, 15], id: \.self) { Text("\($0) seconds").tag($0) }
                    }
                    Toggle("Show captions", isOn: $captions)
                    Button("Save subtitles (.srt)…") { export() }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }.fixedSize().help("Timing, captions and subtitles")
                Button("Hide controls", systemImage: "rectangle.inset.filled") { clean = true }.help(
                    "Hide controls (H). Press H to restore.")
            }.buttonStyle(.glass)
        }.padding(.horizontal, 28).padding(.bottom, 14)
    }
    private func move(_ delta: Int) {
        if tour.cut.chapters.indices.contains(tour.index + delta) { tour.jump(tour.index + delta) }
    }
    private func restart() {
        tour.select(tour.cut)
        take += 1
    }
    private func export() {
        if tour.playing { tour.toggle() }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Security Workspace - \(tour.cut.rawValue).srt"
        panel.allowedContentTypes = [UTType(filenameExtension: "srt") ?? .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try tour.subtitles.write(to: url, atomically: true, encoding: .utf8)
            exported = true
        } catch { exportFailed = true }
    }
}

private struct DemoScene: View {
    let scene: DemoChapter
    let progress: Double
    let compact: Bool
    @State private var manualChoice: Int?
    @State private var manualToggle: Bool?
    private var choice: Int {
        if let manualChoice { return manualChoice }
        switch scene {
        case .sources: return phase < 2 ? 0 : phase < 4 ? 1 : 2
        case .scope, .updates, .agent: return phase < 2 ? 0 : 1
        case .report: return phase < 2 ? 0 : phase < 3 ? 2 : 1
        case .plan: return phase == 2 ? 2 : phase > 2 ? 1 : 0
        default: return 0
        }
    }
    private var alternate: Bool {
        get { manualToggle ?? ([.skills, .projects, .scan].contains(scene) && phase >= 2) }
        nonmutating set { manualToggle = newValue }
    }
    private var scanProgress: Double { min(1, progress * 1.25) }
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var accent: Color { scene.page.lighting.highlight }
    private var phase: Int { min(4, Int(progress * 5)) }
    private static let findings: [Finding] = [
        Finding(
            area: .security, level: .high, title: "Customer email in logs", path: "auth/events.ts", line: 18,
            evidence: "log.info(email)", reason: "Email addresses can outlive the account in log archives.",
            remedy: "Log the event without the address.", skill: "Privacy & permissions"),
        Finding(
            area: .quality, level: .moderate, title: "Repeated profile request", path: "account/profile.ts", line: 32,
            evidence: "loadProfile()", reason: "Two requests fetch the same profile.",
            remedy: "Reuse the first response.", skill: "Performance & bandwidth"),
        Finding(
            area: .taste, level: .taste, title: "Unclear button label", path: "account/form.tsx", line: 41,
            evidence: "OK", reason: "The label hides what will happen.", remedy: "Rename OK to Save changes.",
            skill: "Interface & code polish"),
    ]
    var body: some View {
        HStack(spacing: compact ? 14 : 32) {
            VStack(spacing: 0) {
                PrismShield(
                    size: compact ? 256 : 330, scanning: scene == .scan && scanProgress < 1,
                    progress: scene == .scan ? scanProgress : nil, symbol: scene.symbol
                )
                .hueRotation(
                    .degrees(
                        scene.page == .projects ? -48 : scene.page == .reviews ? 125 : scene.page == .skills ? 52 : 0))
                Text(
                    scene == .scan
                        ? "\(Int(scanProgress*248)) / 248 files"
                        : scene == .service ? "Security Workspace" : "Luma · Sample project"
                )
                .font(.headline).monospacedDigit().foregroundStyle(.primary.opacity(0.84))
            }.frame(width: compact ? 267 : 346)
            VStack(alignment: .leading, spacing: compact ? 15 : 21) {
                Text(scene == .service ? "APP SECURITY REVIEW" : scene.page.rawValue.uppercased()).font(.caption.bold())
                    .tracking(1.7).foregroundStyle(accent)
                Text(scene.rawValue).font(.system(size: compact ? 32 : 40, weight: .medium)).tracking(-1).lineLimit(1)
                    .minimumScaleFactor(0.73)
                content.font(.system(size: compact ? 15 : 17))
            }.frame(maxWidth: 545, alignment: .leading)
        }.padding(.horizontal, compact ? 30 : 46).frame(maxWidth: 1050)
            .animation(reduced ? nil : .smooth(duration: 0.24), value: choice)
            .animation(reduced ? nil : .smooth(duration: 0.24), value: alternate)
    }
    private func row(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 12) {
            SymbolBadge(symbol: symbol, size: 36, tint: accent)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).fontWeight(.semibold)
                Text(detail).font(.system(size: compact ? 13 : 15)).foregroundStyle(.primary.opacity(0.75)).fixedSize(
                    horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
    private func options(_ titles: [String]) -> some View {
        Picker("Preview", selection: Binding(get: { choice }, set: { manualChoice = $0 })) {
            ForEach(titles.indices, id: \.self) { i in Text(titles[i]).tag(i) }
        }.labelsHidden().pickerStyle(.segmented).controlSize(.large)
    }
    @ViewBuilder private var content: some View {
        switch scene {
        case .welcome:
            row("lock.shield", "Security", "What happens to customer data?")
            row("speedometer", "Code quality", "Where does the app waste bandwidth?")
            row("wand.and.stars", "Taste", "Which small details confuse users?")
        case .sources:
            options(["This Mac", "GitHub", "Git URL"])
            row(
                ["folder", "point.3.connected.trianglepath.dotted", "link"][choice],
                ["Luma", "studio/luma", "https://example.com/studio/luma.git"][choice],
                [
                    "Drop a folder, file or app into the workspace.",
                    "Choose repositories from your signed-in GitHub CLI.", "Connect a repository you can read.",
                ][choice]
            ).panel()
            row("doc.text.magnifyingglass", "248 readable files", "Compiled apps provide metadata only.")
        case .projects:
            row("folder", "Luma web", "Next.js · Supabase")
            row("iphone", "Luma mobile", "SwiftUI · Local folder")
            Toggle("Queue both projects", isOn: Binding(get: { alternate }, set: { alternate = $0 })).toggleStyle(
                .switch)
            Text(alternate ? "Two independent reviews" : "Review Luma web").foregroundStyle(accent)
        case .scope:
            options(["Local checks", "Include Codex"])
            row("checkmark.shield", "Local checks", "248 files on this Mac")
            row("lock.fill", "Private files", "Credentials and sensitive content are filtered out.")
            if choice == 1 {
                row("eye", "Preview eligible files", "Review the list before sending. Filters can miss secrets.")
            }
        case .skills:
            options(["Luma web", "Luma mobile"])
            row("shield", "Security and Code Quality", "General checks run by default. Taste is optional.")
            row(
                "puzzlepiece.extension", choice == 0 ? "Next.js and Supabase" : "SwiftUI",
                "Matched from sample imports and dependencies")
            Toggle("Include matching skills", isOn: Binding(get: { alternate }, set: { alternate = $0 })).toggleStyle(
                .switch)
            Text("Prioritize with Codex or attach a SKILL.md file.").font(.callout)
        case .updates:
            row("square.stack.3d.up", "My skills · Catalog", "Inspect instructions and select a starter set.")
            row("arrow.triangle.2.circlepath", "Check sources", "Compare the installed and proposed versions.")
            options(["Installed", "Proposed"])
            Text(
                choice == 0
                    ? "Review how long logs are kept." : "Review log retention and who can read archived events."
            ).panel(14)
        case .tools:
            row("doc.text", "Cloudflare reports", "Import an existing report for review.")
            row("checklist", "Wiz & tools", "Prepare remediation or verification in Agent.")
            row("shippingbox", "Package scanners", "Check which optional tools are available locally.")
        default: results
        }
    }
    @ViewBuilder private var results: some View {
        switch scene {
        case .scan:
            HStack(spacing: 5) {
                ForEach(Review.steps.indices, id: \.self) { i in
                    VStack {
                        Capsule().fill(i <= phase ? accent : .white.opacity(0.14)).frame(height: 6)
                        Text(Review.steps[i]).font(.caption).lineLimit(1).minimumScaleFactor(0.75)
                    }
                }
            }
            row(
                "waveform.path.ecg", Review.steps[phase],
                [
                    "Reading the file list", "Checking permissions and code quality", "Grouping related findings",
                    "Preparing suggested fixes", "Three findings ready",
                ][phase])
            row("list.bullet", "Activity", "Watch file counts and skill progress.")
            Button(alternate ? "Skill added" : "Add skill · Transport configuration") { alternate = true }.disabled(
                alternate
            ).buttonStyle(.glass)
        case .report:
            options(["All", "Security", "Quality", "Taste"])
            let shown = Self.findings.filter { choice == 0 || $0.area == Area.allCases[choice - 1] }
            SeverityBar(findings: shown)
            ForEach(shown) { f in
                HStack {
                    Circle().fill(f.level.tint).frame(width: 10, height: 10)
                    Text(f.title)
                    Spacer()
                    Text(f.level.rawValue).font(.callout).foregroundStyle(.secondary)
                }
            }
        case .detail:
            let f = Self.findings[0]
            row("flag.fill", f.title, "High · Security · High confidence")
            Text("\(f.path)  ·  Line \(f.line)\n\n\(f.evidence)").font(.body.monospaced()).panel(16)
            Text(f.reason)
            Text(f.remedy).foregroundStyle(accent)
        case .plan:
            options(["Fix all issues", "High only", "Taste"])
            ForEach(
                Self.findings.filter {
                    choice == 0 ? $0.area != .taste : choice == 1 ? $0.level == .high : $0.area == .taste
                }
            ) { f in
                row(f.area.symbol, f.remedy, f.path)
            }
            Text("You can also select individual findings.").font(.callout)
        case .agent:
            options(AgentTool.allCases.map(\.rawValue))
            row("terminal", AgentTool.allCases[choice].rawValue, "Luma · Sample session")
            Text("Remove the email from the sign-in log. Keep the event name and run the privacy test.").panel()
            Text("Interactive agents have separate permissions.").font(.callout)
        case .diff:
            Text("auth/events.ts").font(.body.monospaced().bold())
            VStack(alignment: .leading, spacing: 14) {
                Text("−  log.info(email)").foregroundStyle(.pink)
                Text("+  log.info(\"sign_in\")").foregroundStyle(.mint)
            }.font(.system(size: 16, design: .monospaced)).frame(maxWidth: .infinity, alignment: .leading).panel()
            row("doc.badge.gearshape", "Proposed change", "Ready for verification on a temporary copy.")
        case .verify:
            row("checkmark.circle", "Approved check passed", "The sign-in event contains no email address.")
            row(
                "arrow.clockwise", alternate ? "Original restored" : "One file updated",
                alternate ? "The log finding is open again." : "The sample recheck cleared the high priority finding.")
            Button(alternate ? "Reapply sample change" : "Undo sample change") { alternate.toggle() }.buttonStyle(
                .glass)
        case .history:
            row("clock", "First review", "248 files · 3 findings")
            row("arrow.clockwise", "Incremental review", "1 changed file · 247 unchanged · 2 findings remain")
            SeverityBar(findings: Array(Self.findings.dropFirst()))
            Text("Choose Recheck every file for a full review.").font(.callout)
        case .settings:
            row("paintpalette", "Appearance", "Aurora, System, Light or Dark")
            row("play.rectangle.fill", "Demo mode", "Open the launch demo or tutorial from Settings.")
            row("internaldrive", "On this Mac", "Projects, review history and undo copies stay local.")
        case .service:
            Text("Your first review").font(.title2.weight(.medium))
            Text("Close the demo and choose a project you trust. Leave Codex off to keep the review local.")
        default: EmptyView()
        }
    }
}
