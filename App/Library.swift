import SwiftUI

struct Projects: View {
    @Environment(Store.self) var store
    @State var search = ""
    var body: some View {
        let list = store.library.projects.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
        if store.library.projects.isEmpty {
            ModuleIntro(page: .projects)
        } else {
            VStack(spacing: 18) {
                HStack {
                    SearchBox("Find a project", text: $search).frame(maxWidth: 280)
                    Spacer()
                    if list.count > 1 { Button("Review all \(list.count)") { store.setup(Set(list.map(\.id))) } }
                    Button("Connect project", systemImage: "folder.badge.plus") { store.modal = .connect }
                }.controlSize(.large)
                if list.isEmpty {
                    EmptyPanel(
                        title: "No matching projects",
                        text: "Try a different project name.", icon: "folder",
                        button: "Clear search"
                    ) { search = "" }
                } else {
                    WorkspaceScroll { ProjectList(projects: list) }.collectionSurface().id(search)
                }
            }.padding(28)
        }
    }
}
struct ProjectList: View {
    let projects: [Project]
    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(projects) { project in
                ProjectRow(project: project).rowDivider(last: project.id == projects.last?.id)
            }
        }.padding(5)
    }
}
struct ProjectRow: View {
    @Environment(Store.self) var store
    let project: Project
    @State var confirm = false
    @State var refreshing = false
    var body: some View {
        let recent = store.library.reviews.first { $0.project == project.id }
        HStack(spacing: 13) {
            SymbolBadge(symbol: project.kind.symbol)
            VStack(alignment: .leading, spacing: 4) {
                Text(project.name).font(.headline).lineLimit(1).help(project.path)
                HStack(spacing: 5) {
                    Text(project.managed ? "Local copy" : project.kind.rawValue)
                    if let recent {
                        Text("·")
                        Text(recent.updated, style: .relative)
                        Text("ago")
                    } else {
                        Text("· Ready for first review")
                    }
                }.lineLimit(1).foregroundStyle(.secondary).font(.callout)
            }
            Spacer()
            if let recent {
                let count = recent.openCount
                Button(
                    recent.status == .completed
                        ? (count == 0 ? "View report" : "\(count) open")
                        : recent.status.title
                ) {
                    store.open(recent.id)
                }.buttonStyle(.link)
            }
            if refreshing {
                ProgressView().controlSize(.small)
                Text("Updating…")
            } else {
                if recent?.status.active != true {
                    Button(recent == nil ? "Review" : "Review again") { store.setup([project.id]) }.buttonBorderShape(
                        .capsule
                    ).controlSize(.large)
                }
            }
            Button("Agent", systemImage: "terminal") { store.agent(project) }.labelStyle(.iconOnly).buttonStyle(
                .borderless
            ).help("Open in Agent")
            Menu {
                if project.managed {
                    Button("Update local copy from main") {
                        refreshing = true
                        Task {
                            defer { refreshing = false }
                            do {
                                try await Sources.refreshManaged(project)
                                store.notify("Local copy updated. Ready to review.")
                            } catch { store.fail(error) }
                        }
                    }.disabled(refreshing || recent?.status.active == true || store.fixing != nil)
                }
                Button("Open in Finder") { NSWorkspace.shared.activateFileViewerSelecting([project.url]) }
                Button("Verification settings…") { store.modal = .checks(project.id) }
                if let b = store.library.batches.first(where: { $0.project == project.id }) {
                    Button("Latest changes…") { store.modal = .diff(b.id) }
                }
                Button("Connect source folder…") { store.browse() }
                Divider()
                Button("Remove project…", role: .destructive) { confirm = true }
            } label: {
                Image(systemName: "ellipsis.circle")
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Project options")
        }.padding(14)
            .confirmationDialog(
                "Remove \(project.name) and delete its review history and undo copies? Source files will be kept.",
                isPresented: $confirm, titleVisibility: .visible
            ) {
                Button("Remove project", role: .destructive) { store.forget(project) }
            }
    }
}
struct SkillLibrary: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var section = 0
    @Namespace private var selection
    @State private var search = ""
    @State private var area: Area?
    @State private var includeDiscovered = false

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 4) {
                tab(0, "My skills", "square.stack.3d.up")
                tab(1, "Catalog", "square.grid.2x2", count: store.updatesAvailable)
                tab(2, "Wiz & tools", "puzzlepiece.extension")
            }.padding(4).background(.primary.opacity(0.06), in: Capsule())
                .overlay(Capsule().strokeBorder(.primary.opacity(0.075)))
            Group {
                switch section {
                case 1: PublisherCatalog()
                case 2: ConnectedSkills()
                default: library
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .transition(reduced ? .identity : .opacity)
        }.padding(.horizontal, 26).padding(.bottom, 24).padding(.top, 4)
            .onAppear { store.refresh() }
    }

    private func tab(_ index: Int, _ title: String, _ symbol: String, count: Int = 0) -> some View {
        let active = section == index
        return Button {
            withAnimation(reduced ? nil : .smooth(duration: 0.23)) { section = index }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: symbol).foregroundStyle(active ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                Text(title)
                if count > 0 { Text("\(count)").foregroundStyle(.tint) }
            }.font(.system(size: 13, weight: .medium))
                .foregroundStyle(active ? .primary : .secondary)
                .padding(.horizontal, 15).frame(height: 32).contentShape(Capsule())
                .background {
                    if active {
                        Capsule().fill(.primary.opacity(0.105))
                            .overlay(Capsule().strokeBorder(.primary.opacity(0.10)))
                            .matchedGeometryEffect(id: "tab", in: selection)
                    }
                }
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }

    private var results: [Skill] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let attached = Set(store.library.attachments)
        return store.skills.filter { skill in
            guard area == nil || area == skill.area else { return false }
            if query.isEmpty {
                return skill.builtIn || skill.id.hasPrefix("catalog:") || attached.contains(skill.id)
                    || includeDiscovered
            }
            return skill.title.localizedCaseInsensitiveContains(query)
                || skill.summary.localizedCaseInsensitiveContains(query)
        }
    }

    private var library: some View {
        let list = results
        let missing = store.library.attachments.filter { path in !store.skills.contains { $0.id == path } }
        return VStack(spacing: 14) {
            HStack(spacing: 10) {
                SearchBox("Search all skills", text: $search)
                Menu {
                    Picker("Category", selection: $area) {
                        Text("All categories").tag(nil as Area?)
                        ForEach(Area.allCases) { Text($0.rawValue).tag(Optional($0)) }
                    }.pickerStyle(.inline)
                    Divider()
                    Toggle("Include discovered skills", isOn: $includeDiscovered)
                } label: {
                    Label(
                        area?.rawValue ?? (includeDiscovered ? "All skills" : "Filter"),
                        systemImage: "line.3.horizontal.decrease")
                }.fixedSize().menuStyle(.button).buttonStyle(.glass)
                Button("Refresh", systemImage: "arrow.clockwise") { store.refresh(feedback: true) }
                    .labelStyle(.iconOnly).buttonStyle(.glass).tint(nil).help("Refresh local skills")
            }.controlSize(.large)
            HStack {
                Text("\(list.count) \(list.count == 1 ? "skill" : "skills")").monospacedDigit().fontWeight(.medium)
                Spacer()
                Text("Choose skills when you start a review.").foregroundStyle(.secondary)
            }.font(.callout).padding(.horizontal, 5)
            WorkspaceScroll {
                LazyVStack(spacing: 0) {
                    if search.isEmpty && area == nil {
                        ForEach(missing, id: \.self) { path in
                            HStack {
                                Label(
                                    URL(fileURLWithPath: path).lastPathComponent + " · Unavailable",
                                    systemImage: "exclamationmark.triangle"
                                ).help(path)
                                Spacer()
                                Button("Detach") {
                                    store.library.attachments.removeAll { $0 == path }
                                    store.save()
                                    store.refresh()
                                }
                            }.padding(14)
                        }
                    }
                    if list.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "magnifyingglass").font(.title).foregroundStyle(.secondary)
                            Text("No matching skills").font(.headline)
                            Button("Clear filters") {
                                search = ""
                                area = nil
                            }
                        }.padding(.vertical, 50).frame(maxWidth: .infinity)
                    }
                    ForEach(list) { skill in
                        SkillLine(
                            title: skill.title, detail: skill.summary, area: skill.area, status: status(skill),
                            symbol: skill.symbolName, warning: skill.blockedReason != nil,
                            last: skill.id == list.last?.id
                        ) {
                            store.modal = .skill(skill)
                        }.help(skill.file ?? skill.summary)
                    }
                }.padding(.vertical, 5)
            }.collectionSurface().id(FilterKey(query: search, area: area, all: includeDiscovered))
        }
    }
    private struct FilterKey: Hashable {
        let query: String
        let area: Area?
        let all: Bool
    }

    private func status(_ skill: Skill) -> String {
        if skill.blockedReason != nil { return "Blocked" }
        if skill.builtIn { return skill.technology == nil ? "Built in" : "Optional" }
        if store.library.projects.contains(where: { $0.approvals[skill.id].map { $0 != skill.version } ?? false }) {
            return "Changed"
        }
        if skill.id.hasPrefix("catalog:") { return "Catalog" }
        return store.library.attachments.contains(skill.id) ? "Attached" : "Discovered"
    }
}

extension Skill {
    fileprivate var symbolName: String {
        switch id {
        case "privacy": "lock"
        case "dependencies": "shippingbox"
        case "secure-defaults": "checkmark.shield"
        case "reliability": "point.3.connected.trianglepath.dotted"
        case "efficiency": "gauge.with.dots.needle.67percent"
        case "convex": "cylinder.split.1x2"
        case CloudflareReports.skill.id: "cloud"
        default: area.symbol
        }
    }
}

struct SkillLine: View {
    let title: String
    let detail: String
    let area: Area
    let status: String
    var symbol: String?
    var warning = false
    var last = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                SymbolBadge(
                    symbol: symbol ?? area.symbol, size: 36,
                    tint: area == .security ? .cyan : area == .quality ? .mint : .purple)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Text(detail).font(.system(size: 12.5)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(status).font(.system(size: 12, weight: .medium)).foregroundStyle(
                    warning ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary)
                ).fixedSize()
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary)
            }.padding(.leading, 12).padding(.trailing, 16).frame(height: 65)
        }.buttonStyle(HoverRow()).padding(.horizontal, 7)
            .rowDivider(last: last)
    }
}

struct SkillInfo: View {
    @Environment(\.dismiss) var dismiss
    @Environment(Store.self) var store
    let skill: Skill
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Headline(skill.title, skill.file ?? skill.area.rawValue)
            if let reason = skill.blockedReason {
                Label(reason, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            } else if !skill.builtIn {
                Text("SHA-256 " + skill.version).font(.caption.monospaced()).textSelection(.enabled)
            }
            WorkspaceScroll { Text(skill.body).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                .panel()
            HStack {
                if skill.id == CloudflareReports.skill.id {
                    Link(
                        "Cloudflare documentation",
                        destination: URL(string: "https://github.com/cloudflare/security-audit-skill")!)
                }
                if store.library.attachments.contains(skill.id) {
                    Button("Detach") {
                        store.library.attachments.removeAll { $0 == skill.id }
                        store.save()
                        store.refresh()
                        dismiss()
                    }
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(26).frame(width: 610, height: 500)
    }
}
struct AddSkill: View {
    @Environment(Store.self) var store
    let run: Review
    @State var search = ""
    @State var chosen: Skill?
    var body: some View {
        SheetFrame(
            title: "Add to review", subtitle: "The next pass checks all eligible files with your selected instructions."
        ) {
            VStack {
                SearchBox("Find a skill", text: $search)
                WorkspaceScroll {
                    LazyVStack(spacing: 2) {
                        ForEach(
                            store.skills.filter {
                                $0.optionalCriterion && run.matches($0) && $0.blockedReason == nil
                                    && run.modes.contains($0.area)
                                    && run.selected[$0.id] != $0.version
                                    && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search))
                            }, id: \.id
                        ) { s in
                            Button {
                                chosen = s
                            } label: {
                                HStack {
                                    Text(s.title)
                                    Spacer()
                                    if chosen == s { Image(systemName: "checkmark") }
                                }
                            }.buttonStyle(HoverRow()).padding(8)
                        }
                    }
                }.collectionSurface()
                if let chosen {
                    WorkspaceScroll {
                        Text(chosen.body).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(height: 115)
                }
            }
        } footer: {
            Button("Attach…") { store.attach() }
            Spacer()
            if run.acceptsSkills {
                Button("Add skill") { if let chosen { store.append(chosen, to: run) } }.disabled(chosen == nil)
                    .buttonStyle(.borderedProminent)
            } else {
                Text("This review is no longer accepting skills.").foregroundStyle(.secondary)
                Button("Start another review") { store.setup([run.project]) }.buttonStyle(.borderedProminent)
            }
        }
    }
}
