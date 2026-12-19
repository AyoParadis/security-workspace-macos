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
