import SwiftUI

struct Report: View {
    @Environment(Store.self) var store
    let run: Review
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State var area: Area?
    @State var severity: Level?
    @State var expanded: UUID?
    @State var selected = Set<UUID>()
    var project: Project? { store.project(run.project) }
    var superseded: Review? {
        guard let newest = store.library.reviews.first(where: { $0.project == run.project }), newest.id != run.id else {
            return nil
        }
        return newest
    }
    var actionable: Bool { run.status.hasResults && superseded == nil }
    var body: some View {
        let outstanding = run.outstanding
        let shown = outstanding.filter { (area == nil || area == $0.area) && (severity == nil || severity == $0.level) }
        WorkspaceScroll {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Headline(
                        run.name,
                        run.started.formatted(date: .abbreviated, time: .shortened) + " · "
                            + (run.ai ? "Codex and local checks" : "Local checks") + " · "
                            + (run.full ? "Full" : "Incremental"))
                    if run.status.active {
                        if run.acceptsSkills { Button("Add skill") { store.modal = .live(run.id) } }
                        Button("Cancel") { store.cancel(run.id) }
                    } else {
                        if actionable, let project {
                            Button("Agent", systemImage: "terminal") { store.agent(project, run: run) }
                        }
                        Button(run.status == .completed ? "Review again" : "Retry") { store.setup([run.project]) }
                    }
                }
                ReviewProgress(run: run, project: project, count: outstanding.count)
                    .animation(reduced ? nil : .easeInOut(duration: 0.26), value: run.stage)
                    .animation(reduced ? nil : .easeInOut(duration: 0.25), value: run.status)
                if let b = store.library.batches.first(where: {
                    $0.project == run.project && ($0.run == run.id || $0.state == .applied)
                }) {
                    BatchRow(batch: b)
                }
                if let newer = superseded {
                    Button("Open latest review") { store.open(newer.id) }.primaryCTA()
                }
                if !outstanding.isEmpty {
                    SeverityBar(findings: outstanding)
                    if actionable && !shown.isEmpty {
                        FixActions(
                            run: run, project: project, shown: shown, selected: selected,
                            filtered: area != nil || severity != nil)
                    }
                    HStack {
                        Text("Findings").font(.title2.bold())
                        Spacer()
                        Picker("Category", selection: $area) {
                            Text("All categories").tag(nil as Area?)
                            ForEach(Area.allCases) { Text($0.rawValue).tag(Optional($0)) }
                        }.labelsHidden().frame(width: 145)
                        Picker("Severity", selection: $severity) {
                            Text("All levels").tag(nil as Level?)
                            ForEach(Level.allCases) { Text($0.rawValue).tag(Optional($0)) }
                        }.labelsHidden().frame(width: 120)
                    }
                    if shown.isEmpty {
                        Button("No matching issues. Clear filters") {
                            area = nil
                            severity = nil
                        }
                    }
                    LazyVStack(spacing: 10) {
                        ForEach(shown) { f in
                            FindingRow(
                                finding: f, expanded: expanded == f.id, selected: selected.contains(f.id),
                                active: !actionable, toggle: { expanded = expanded == f.id ? nil : f.id },
                                select: { if !selected.insert(f.id).inserted { selected.remove(f.id) } },
                                agent: { if let project { store.agent(project, issue: f) } },
                                show: {
                                    if let project, let file = try? Remediation.location(f.path, in: project),
                                        FileManager.default.fileExists(atPath: file.path)
                                    {
                                        NSWorkspace.shared.activateFileViewerSelecting([file])
                                    } else {
                                        store.error =
                                            "This file is unavailable. Check the project location and review again."
                                    }
                                })
                        }
                    }
                } else if run.status.active {
                    Label("Findings will appear here as checks finish.", systemImage: "waveform.path.ecg")
                        .foregroundStyle(.secondary)
                } else if run.status == .completed {
                    Label(
                        run.findings.isEmpty ? "No findings in the checked files" : "All findings addressed",
                        systemImage: "checkmark.circle.fill"
                    ).font(.title2.bold())
                        .foregroundStyle(.teal)
                    Text(
                        run.ai
                            ? "Review again after your next changes."
                            : "Include Codex for a deeper review of logic and data handling."
                    ).foregroundStyle(.secondary)
                } else if project?.kind == .app {
                    Button("Connect source folder") { store.browse() }.primaryCTA()
                }
            }.frame(maxWidth: 980).padding(30).frame(maxWidth: .infinity)
        }.onChange(of: area) { selected.removeAll() }.onChange(of: severity) { selected.removeAll() }
    }
}

private struct ReviewProgress: View {
    @Environment(Store.self) var store
    let run: Review
    let project: Project?
    let count: Int
    @State private var activity = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                PrismShield(
                    size: run.status.active ? 92 : 65, scanning: run.status == .running,
                    progress: run.status.active ? run.fraction : nil,
                    symbol: run.status.active
                        ? "waveform.path.ecg"
                        : run.status == .completed && count == 0 ? "checkmark" : "exclamationmark")
                Text(run.status == .running ? Review.steps[run.stage] : run.status.title).font(
                    .system(size: 18, weight: .bold, design: .rounded))
                Spacer()
                if run.status == .running { Text(run.started, style: .timer).monospacedDigit() }
                Text(run.fileProgress)
                    .monospacedDigit().contentTransition(.numericText()).foregroundStyle(.secondary)
            }
            HStack(spacing: 7) {
                ForEach(Review.steps.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 6) {
                        Capsule().fill(
                            i > run.stage
                                ? Color.secondary.opacity(0.15)
                                : (run.status == .completed ? .teal : run.status.active ? .cyan : .orange)
                        ).frame(height: 5)
                        Text(Review.steps[i]).font(.caption).foregroundStyle(i == run.stage ? .primary : .secondary)
                    }
                }
            }
            if let status = store.connectionStatus[run.id], run.status.active {
                HStack {
                    ProgressView().controlSize(.small)
                    Text(status)
                }
            }
            Text(
                run.status == .completed
                    ? "\(count) open \(count == 1 ? "finding" : "findings")"
                    : run.status.active && run.stage == 1 && run.ai && run.label.hasPrefix("Codex")
                        ? (run.label.components(separatedBy: " · ").dropFirst().first ?? "Working…")
                            + " · Open activity for skill details" : run.label
            ).foregroundStyle(run.status == .failed ? Color.orange : .primary).fixedSize(
                horizontal: false, vertical: true)
            if run.baseline && run.status == .completed {
                let reuse = run.full ? "" : " · Reused results for \(run.reused) \(run.reused == 1 ? "file" : "files")"
                Text("\(run.newCount) new · \(run.resolved) no longer reported" + reuse).foregroundStyle(.secondary)
            }
            if let summary = run.secretSummary {
                Label(summary, systemImage: "lock.shield").fixedSize(horizontal: false, vertical: true)
            }
            if let summary = run.reportSummary {
                Label(summary, systemImage: "doc.text.magnifyingglass").fixedSize(horizontal: false, vertical: true)
                if let p = project {
                    Button("Reveal report location") { NSWorkspace.shared.activateFileViewerSelecting([p.url]) }
                        .buttonStyle(.link)
                }
            }
            DisclosureGroup("Activity and coverage", isExpanded: $activity) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(
                        "\(run.completedSkills) skills · \(run.skipped) exclusions · \(run.modes.map(\.rawValue).joined(separator:", "))"
                    ).fontWeight(.medium)
                    Text(
                        "Source checks skip most hidden folders, dependencies, binaries and oversized files. Checks for secrets run locally."
                    ).foregroundStyle(.secondary)
                    ForEach(run.events.reversed()) { event in
                        HStack(alignment: .top) {
                            Text(event.time.formatted(date: .omitted, time: .standard)).monospacedDigit()
                                .foregroundStyle(.secondary)
                            Text(event.text)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
            }
        }.panel()
    }
}

struct FindingRow: View {
    let finding: Finding
    let expanded: Bool, selected: Bool, active: Bool
    let toggle: () -> Void, select: () -> Void, agent: () -> Void, show: () -> Void
    @Environment(\.accessibilityReduceMotion) var reduce
    var body: some View {
        let f = finding
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                if !active && !f.reportOnly {
                    Toggle("Select \(f.title)", isOn: Binding(get: { selected }, set: { _ in select() })).labelsHidden()
                }
                Button {
                    withAnimation(reduce ? nil : .easeInOut(duration: 0.18)) { toggle() }
                } label: {
                    HStack {
                        Label(f.level.rawValue, systemImage: "circle.fill").font(.callout.weight(.medium))
                            .foregroundStyle(f.level.tint).frame(width: 94, alignment: .leading)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(f.title).font(.headline).lineLimit(expanded ? nil : 2).help(f.title)
                            Text(f.locationLabel).lineLimit(1).truncationMode(.middle).help(f.path).foregroundStyle(
                                .secondary)
                        }
                        Spacer()
                        Text(f.area.rawValue).foregroundStyle(.secondary)
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    }.padding(7)
                }.buttonStyle(HoverRow())
            }
            if expanded {
                Divider()
                Text(f.reason)
                Text(f.evidence).font(.system(.body, design: .monospaced)).textSelection(.enabled).padding(10)
                    .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
                Text(f.remedy).fontWeight(.medium)
                HStack {
                    Text(
                        f.confidence == "Reported"
                            ? f.skill
                            : "\(f.skill) · \(f.confidence) confidence" + (f.carried ? " · Carried forward" : "")
                    )
                    .foregroundStyle(.secondary).font(.callout)
                    Spacer()
                    if f.commitID == nil && !Inventory.secretFile(f.path) { Button("Show file", action: show) }
                    if !active && !f.reportOnly { Button("Open in Agent", action: agent) }
                }
            }
        }.panel(12)
    }
}
