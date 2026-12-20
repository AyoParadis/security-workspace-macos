import SwiftUI

struct Overview: View {
    @Environment(Store.self) var store
    var body: some View {
        if store.library.projects.isEmpty {
            ModuleIntro(page: .overview)
        } else {
            WorkspaceScroll {
                VStack(alignment: .leading, spacing: 24) {
                    let summary = OverviewSummary(library: store.library)
                    let latest = summary.latest
                    let stopped = summary.stopped
                    let remaining = summary.remaining
                    let findings = summary.findings
                    let priority = findings.filter { $0.level.order < 2 }.count
                    if let active = store.active.first {
                        ReviewBanner(symbol: "waveform.path.ecg", scanning: true, progress: active.fraction) {
                            Headline(
                                active.status == .queued ? "Review queued" : "Review in progress",
                                "\(active.name) · \(active.fileProgress)")
                            Button("Follow review") { store.open(active.id) }.buttonStyle(LuminousAction())
                        }
                        ForEach(store.active.dropFirst().prefix(3)) { ReviewRow(run: $0) }
                    } else if let last = stopped.first, findings.isEmpty {
                        ReviewBanner(symbol: "exclamationmark") {
                            Headline("Review \(last.status.title.lowercased())", last.name + " · " + last.label)
                            Button("Try again") { store.setup([last.project]) }.buttonStyle(LuminousAction())
                        }
                    } else if latest.isEmpty {
                        ReviewBanner(symbol: "magnifyingglass") {
                            Headline("Ready to review", "Choose what to check in your connected projects.")
                            Button("Review all projects") { store.setup(Set(store.library.projects.map(\.id))) }
                                .buttonStyle(LuminousAction())
                        }
                    } else if !remaining.isEmpty && findings.isEmpty
                        && !latest.contains(where: { $0.status == .partial })
                    {
                        ReviewBanner(symbol: "magnifyingglass") {
                            Headline(
                                "\(remaining.count) \(remaining.count == 1 ? "project" : "projects") left to review",
                                "Finish checking your connected projects.")
                            Button("Review remaining") { store.setup(remaining) }.buttonStyle(LuminousAction())
                        }
                    } else {
                        let partial = latest.filter { $0.status == .partial }.count
                        let coverage =
                            store.library.projects.count == 1
                            ? latest[0].name : "Reviewed \(latest.count) of \(store.library.projects.count) projects"
                        let coverageLabel = partial == 0 ? coverage : "\(coverage) · \(partial) partial"
                        let title =
                            priority > 0
                            ? "\(priority) high-priority \(priority == 1 ? "issue" : "issues")"
                            : findings.isEmpty
                                ? (partial > 0 ? "Review incomplete" : "No open findings")
                                : "\(findings.count) open \(findings.count == 1 ? "finding" : "findings")"
                        ReviewBanner(symbol: findings.isEmpty && partial == 0 ? "checkmark" : "exclamationmark") {
                            Headline(title, coverageLabel)
                            if let next = summary.recommended {
                                Button("Review findings") { store.open(next.id) }.buttonStyle(LuminousAction())
                            } else if let incomplete = latest.first(where: { $0.status == .partial }) {
                                Button("Check coverage") { store.open(incomplete.id) }.buttonStyle(LuminousAction())
                            } else {
                                Button("Review changes") { store.setup(Set(store.library.projects.map(\.id))) }
                                    .buttonStyle(LuminousAction())
                            }
                        }
                        if !findings.isEmpty { SeverityBar(findings: findings).panel() }
                    }
                    ForEach(stopped.dropFirst(store.active.isEmpty && findings.isEmpty ? 1 : 0).prefix(3)) {
                        ReviewRow(run: $0)
                    }
                    if let b = store.library.batches.first, b.state == .applied || b.state == .proposed {
                        BatchRow(batch: b)
                    }
                    HStack {
                        Text("Projects").font(.title2.bold())
                        Spacer()
                        Button("Try sample project") { store.modal = .sample }.buttonStyle(.link)
                        Button("View all") { store.page = .projects }.buttonStyle(.link)
                    }
                    ProjectList(projects: Array(summary.projects.prefix(8))).collectionSurface()
                }.frame(maxWidth: 940).padding(32).frame(maxWidth: .infinity)
            }
        }
    }
}
extension Review {
    var fraction: Double { hashes.isEmpty ? 0 : Double(checked) / Double(hashes.count) }
}
struct SeverityBar: View {
    let findings: [Finding]
    var body: some View {
        let counts = Dictionary(grouping: findings, by: \.level).mapValues(\.count)
        VStack(spacing: 14) {
            if !findings.isEmpty {
                GeometryReader { geo in
                    HStack(spacing: 0) {
                        ForEach(Level.allCases) { l in
                            Rectangle().fill(l.tint).frame(
                                width: geo.size.width * CGFloat(counts[l, default: 0]) / CGFloat(max(1, findings.count))
                            )
                        }
                    }.clipShape(Capsule())
                }.frame(height: 9)
            }
            HStack {
                ForEach(Level.allCases) { l in
                    HStack(spacing: 6) {
                        Circle().fill(l.tint).frame(width: 8, height: 8).shadow(color: l.tint.opacity(0.46), radius: 5)
                        Text(l.rawValue)
                        Text("\(counts[l,default:0])").monospacedDigit().fontWeight(.bold).contentTransition(
                            .numericText())
                    }
                    if l != .taste { Spacer() }
                }
            }
        }
    }
}

struct SampleReview: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var project = SampleProject()

    private var guidance: (title: String, detail: String, action: String) {
        switch project.step {
        case .ready:
            ("Can you spot the key?",
             "This tiny weather app contains a fake API key. Run the same privacy check that screens your files before a review.",
             "Scan sample")
        case .found:
            (project.finding?.title ?? "API key in source code",
             "Anyone who can read this file can copy the key. In real projects, the report hides the value and excludes the file from Codex reviews and fixes.",
             "Preview fix")
        case .preview:
            ("Read the key at runtime",
             "The new line reads WEATHER_KEY from the server’s environment. You set its value outside the code. This sample uses a built-in edit and never calls Codex.",
             "Apply sample fix")
        case .applied:
            ("Sample updated",
             "The fake key is gone. Run the local check again to see whether it still flags this file.",
             "Recheck sample")
        case .verified:
            ("No key detected",
             "The local check passed for weather.py. If you shared a real key, revoke it and issue a new one. Editing the file alone leaves the old key usable.",
             "Try again")
        case .failed:
            ("The check returned an unexpected result",
             "Restart with a fresh copy of the sample. Your projects are unchanged.",
             "Restart sample")
        }
    }

    var body: some View {
        SheetFrame(title: "Sample project", subtitle: "Runs offline in memory. Your files and review history stay untouched.", height: 480) {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    Label("weather.py", systemImage: "doc.text").font(.headline)
                    Divider()
                    Text("1   from os import environ\n2")
                    if project.step == .preview {
                        Text("−   " + project.line).foregroundStyle(.red)
                        Text("+   " + SampleProject.replacement).foregroundStyle(.green)
                    } else {
                        Text("\(project.finding?.line ?? 3)   " + project.line)
                            .foregroundStyle(project.step == .found ? Color.orange : Color.primary)
                    }
                }.font(.system(.body, design: .monospaced)).panel(16)
                VStack(alignment: .leading, spacing: 7) {
                    Label(guidance.title, systemImage: project.step == .verified ? "checkmark.seal.fill" : "key.fill")
                        .font(.title3.bold())
                    Text(guidance.detail).lineSpacing(3).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.id(project.step).transition(.opacity)
                .animation(reduced ? nil : .easeInOut(duration: 0.2), value: project.step)
        } footer: {
            if [.found, .preview, .applied].contains(project.step) {
                Button("Start over") { project = SampleProject() }
            }
            Spacer()
            if project.step == .verified {
                Button(guidance.action) { project.advance() }
                Button("Done") { dismiss() }.buttonStyle(.glassProminent).keyboardShortcut(.defaultAction)
            } else {
                Button(guidance.action) { project.advance() }.buttonStyle(.glassProminent).keyboardShortcut(.defaultAction)
            }
        }
    }
}
