import SwiftUI

struct ReviewSetup: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(Store.self) var store
    @State var areas = Set<Area>([.security, .quality])
    @State private var access: ReviewAccess = .local
    private var codexProjects: Set<UUID> { access.projects(for: selections) }
    private var useCodex: Bool { access == .all || (access == .selectedSkills && !codexProjects.isEmpty) }
    @State var privateFiles = [UUID: Set<String>]()
    @State private var preview: ReviewPreview?
    @State private var attempt: UUID?
    @State private var options = false
    @State private var initialized = false
    private var scope: [UUID: [String: String]] { preview?.hashes ?? [:] }
    private var projects: [Project] { store.library.projects.filter { store.picked.contains($0.id) } }
    @State var full = false
    @State var approve = [String: String]()
    @State var skillFilter = ""
    @State var picking = false
    @State var expanded = false
    @State var inspected: Skill?
    @State var search = ""
    private var stacks: [UUID: DependencyScope] {
        Dictionary(
            uniqueKeysWithValues: store.picked.map { id in
                (
                    id,
                    preview?.evidence[id]?.scope(excluding: privateFiles[id] ?? [])
                        ?? DependencyScope(stack: [], packages: [])
                )
            })
    }
    private var selections: [UUID: [String: String]] {
        Dictionary(
            uniqueKeysWithValues: stacks.map { id, stack in
                (
                    id,
                    Skills.route(
                        approve, available: store.skills, areas: areas, stack: stack.stack, projectID: id,
                        packages: stack.packages)
                )
            })
    }
    private var matched: [String: String] {
        selections.values.reduce(into: [:]) { $0.merge($1) { first, _ in first } }
    }
    private var availableSkills: [Skill] {
        let profiles = stacks
        return store.skills.filter { skill in
            guard skill.optionalCriterion else { return false }
            if !skillFilter.isEmpty { return skill.title.localizedCaseInsensitiveContains(skillFilter) }
            if skill.technology != nil || skill.requiredPackage != nil {
                return profiles.contains { id, scope in scope.supports(skill, project: id) }
            }
            return skill.id.hasPrefix("catalog:") || store.library.attachments.contains(skill.id)
                || approve[skill.id] != nil
        }.sorted { ($0.technology != nil && $0.builtIn) && !($1.technology != nil && $1.builtIn) }
    }
    private func selectSkill(_ skill: Skill, _ value: Bool) {
        if value {
            if !useCodex {
                approve = [:]
                access = .selectedSkills
            }
            areas.insert(skill.area)
        }
        approve[skill.id] = value ? skill.version : nil
        if approve.isEmpty && access == .selectedSkills { access = .local }
    }
    private func skillRow(_ skill: Skill, selected: [String: String], stacks: [UUID: DependencyScope]) -> some View {
        let count = stacks.filter { id, stack in
            stack.supports(skill, project: id)
        }.count
        return HStack {
            Toggle(
                skill.title,
                isOn: Binding(
                    get: { selected[skill.id] == skill.version },
                    set: { value in selectSkill(skill, value)
                    })
            ).disabled(skill.blockedReason != nil || count == 0)
            if skill.blockedReason != nil {
                Text("Blocked").foregroundStyle(.orange)
            } else if count == 0 {
                Text("No match").foregroundStyle(.secondary)
            } else if let v = approve[skill.id], v != skill.version {
                Text("Changed").foregroundStyle(.orange)
            } else if skill.technology != nil || skill.requiredPackage != nil {
                Text(stacks.count > 1 ? "\(count) of \(stacks.count) projects" : "Matches project").foregroundStyle(
                    .secondary)
            }
            Spacer()
            Button("Inspect") { inspected = skill }.buttonStyle(.link)
        }.padding(.vertical, 3)
    }
    private var waitingForSkills: Bool { access != .local && store.discoveringSkills && !approve.isEmpty }
    var guidance: String {
        if store.picked.isEmpty { return "Choose a project" }
        if areas.isEmpty { return "Select a review category" }
        if useCodex && Set(scope.keys) != store.picked { return "Check the file preview" }
        if waitingForSkills { return "Checking saved skills…" }
        return useCodex ? "Read-only review" : "On this Mac"
    }
    var project: Project? { store.picked.count == 1 ? store.project(store.picked.first) : nil }
    var targets: [Project] {
        store.library.projects.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
    }
    var body: some View {
        SheetFrame(
            title: picking ? "Choose projects" : options ? "Review options" : "Dependency check",
            subtitle: picking
                ? "Choose which projects to review together."
                : options
                    ? "Step 2 of 2 · Confirm the checks and files before you start."
                    : "Step 1 of 2 · Match skills on this Mac before reviewing code.", width: 678,
            height: 602
        ) {
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    Button {
                        picking = true
                    } label: {
                        Label(
                            project?.name
                                ?? (store.picked.isEmpty ? "Choose projects" : "\(store.picked.count) projects"),
                            systemImage: "folder"
                        ).lineLimit(1)
                        Image(systemName: "chevron.down")
                    }.controlSize(.large).disabled(picking)
                    Spacer()
                    Button("Connect another") { store.modal = .connect }.buttonStyle(.link)
                }
                Divider()
                if picking {
                    HStack {
                        SearchBox("Search projects", text: $search)
                        Button("Select all") { store.picked.formUnion(targets.map(\.id)) }.disabled(targets.isEmpty)
                        Button("Clear") { store.picked = [] }
                    }
                    WorkspaceScroll {
                        LazyVStack(alignment: .leading) {
                            if targets.isEmpty {
                                Button("No matching projects. Clear search") { search = "" }.buttonStyle(.link)
                            }
                            ForEach(targets) { item in
                                Toggle(
                                    item.name,
                                    isOn: Binding(
                                        get: { store.picked.contains(item.id) },
                                        set: { value in
                                            if value {
                                                store.picked.insert(item.id)
                                            } else {
                                                store.picked.remove(item.id)
                                            }
                                        })
                                ).padding(5)
                            }
                        }
                    }
                } else if !options {
                    if let preview {
                        DependencyStep(
                            preview: preview, projects: projects, hidden: privateFiles,
                            selected: useCodex ? matched : [:],
                            inspect: { inspected = $0 }, choose: selectSkill, retry: rescan)
                    } else {
                        HStack(spacing: 16) {
                            ProgressView().controlSize(.small)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Checking dependencies on this Mac…").font(.headline)
                                Text("Reading manifests, imports and configuration. No code is running.")
                                    .foregroundStyle(.secondary)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).panel()
                        Spacer()
                    }
                } else {
                    WorkspaceScroll {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(Area.allCases) { area in
                                HStack(spacing: 13) {
                                    SymbolBadge(
                                        symbol: area.symbol,
                                        tint: area == .taste ? .purple : area == .quality ? .teal : .blue)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(area.rawValue).font(.headline)
                                        Text(area.detail).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Toggle(
                                        area.rawValue,
                                        isOn: Binding(
                                            get: { areas.contains(area) },
                                            set: { value in if value { areas.insert(area) } else { areas.remove(area) }
                                            })
                                    ).labelsHidden().toggleStyle(.switch)
                                }
                            }
                            Divider()
                            HStack {
                                Text("Include Codex review").font(.headline)
                                Spacer()
                                Toggle(
                                    "Include Codex review",
                                    isOn: Binding(
                                        get: { useCodex },
                                        set: {
                                            access = $0 ? .all : .local
                                        })
                                ).labelsHidden().toggleStyle(.switch)
                            }
                            Text(
                                useCodex
                                    ? "Codex receives eligible source text and selected skill instructions. The privacy filter can miss secrets. Check the file list before starting."
                                    : access == .selectedSkills
                                        ? "No selected skill still matches. Checks will stay on this Mac. Turn on Codex to change file access."
                                        : "Local checks adapt to your files. Turn on Codex to choose optional skills and get suggested changes."
                            ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            if useCodex {
                                let included = codexProjects
                                if included.count < projects.count {
                                    Text(
                                        "Codex will review \(included.count) of \(projects.count) projects with selected skills. The rest stay on this Mac."
                                    )
                                    .font(.callout).fixedSize(horizontal: false, vertical: true)
                                    Button("Include all projects in Codex") { access = .all }.buttonStyle(.link)
                                }
                                if let preview {
                                    SourcePreview(preview: preview, projects: included, privateFiles: $privateFiles)
                                }
                                DisclosureGroup(
                                    "Selected and additional skills (\(matched.count))", isExpanded: $expanded
                                ) {
                                    VStack(alignment: .leading) {
                                        HStack {
                                            SearchBox("Search all skills", text: $skillFilter)
                                            Button("Attach…") { store.attach() }
                                        }
                                        let starter = SkillSource.starter.filter { source in
                                            store.skills.contains {
                                                $0.id == source.id && $0.version == source.baseline
                                            }
                                        }
                                        if starter.count == SkillSource.starter.count {
                                            Button("Select starter set · Security and Code Quality") {
                                                for source in starter {
                                                    areas.insert(source.area)
                                                    approve[source.id] = source.baseline
                                                }
                                            }.buttonStyle(.link)
                                        }
                                        let selected = matched
                                        let profiles = stacks
                                        ForEach(availableSkills) { skill in
                                            skillRow(skill, selected: selected, stacks: profiles)
                                        }
                                        if availableSkills.isEmpty {
                                            Text("No matching skills. Try a different name.").foregroundStyle(
                                                .secondary)
                                        }
                                    }.padding(.top, 8)
                                }
                            }
                            if store.library.reviews.contains(where: { store.picked.contains($0.project) }) {
                                HStack {
                                    Text("Recheck every file").font(.headline)
                                    Spacer()
                                    Toggle("Recheck every file", isOn: $full).labelsHidden().toggleStyle(.switch)
                                }
                                Text("Otherwise, unchanged results are reused when skills and review settings match.")
                                    .font(.callout).foregroundStyle(.secondary)
                            }
                        }.padding(.trailing, 16)
                    }
                }
            }
        } footer: {
            if picking {
                Text(store.picked.isEmpty ? "Select at least one project" : "\(store.picked.count) selected")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Done") {
                    picking = false
                    load()
                }.buttonStyle(.borderedProminent).disabled(store.picked.isEmpty)
            } else if !options {
                Text(
                    preview == nil
                        ? "Checking…"
                        : useCodex
                            ? "Codex · \(matched.count) optional \(matched.count == 1 ? "skill" : "skills")"
                            : "Local checks"
                ).foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { store.modal = nil }
                if let preview, !preview.failed.isEmpty {
                    Button("Change projects") { picking = true }.buttonStyle(.borderedProminent)
                } else {
                    Button("Review options", systemImage: "arrow.right") { options = true }
                        .buttonStyle(.borderedProminent).disabled(preview == nil || Set(scope.keys) != store.picked)
                }
            } else {
                Button("Back", systemImage: "chevron.left") { options = false }
                Text(guidance).foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { store.modal = nil }
                Button("Start review") {
                    store.start(
                        store.picked, Area.allCases.filter(areas.contains), access: access, full: full,
                        perProject: selections,
                        scope: scope,
                        privateFiles: privateFiles)
                }.buttonStyle(.borderedProminent).disabled(
                    waitingForSkills || areas.isEmpty || store.picked.isEmpty
                        || (useCodex && Set(scope.keys) != store.picked))
            }
        }.task(id: attempt) {
            guard let token = attempt else { return }
            let input = projects
            let job = Task.detached(priority: .userInitiated) { try ReviewPreview.read(input) }
            do {
                let snapshot = try await withTaskCancellationHandler(
                    operation: { try await job.value }, onCancel: { job.cancel() })
                guard !Task.isCancelled, attempt == token else { return }
                preview = snapshot
            } catch {
                if !Task.isCancelled && attempt == token { preview = ReviewPreview(failed: input.map(\.name)) }
            }
        }.onAppear {
            guard !initialized else { return }
            initialized = true
            if store.picked.isEmpty {
                if store.library.projects.count == 1 {
                    store.picked = [store.library.projects[0].id]
                } else {
                    picking = true
                }
            }
            if !picking { load() }
        }.animation(reduced ? nil : .smooth(duration: 0.23), value: picking)
            .animation(reduced ? nil : .smooth(duration: 0.22), value: expanded)
            .animation(reduced ? nil : .smooth(duration: 0.22), value: options)
            .animation(reduced ? nil : .easeInOut(duration: 0.2), value: preview != nil)
            .sheet(item: $inspected) { s in
                SkillInfo(skill: s).environment(store).presentationBackground { SheetAtmosphere() }
            }
    }
    private func rescan() {
        preview = nil
        attempt = UUID()
        store.refresh(project: project)
    }
    func load() {
        options = false
        expanded = false
        skillFilter = ""
        privateFiles = Dictionary(
            uniqueKeysWithValues: store.library.projects.filter { store.picked.contains($0.id) }.map {
                ($0.id, $0.localPaths ?? [])
            })
        if let p = project {
            areas = Set(p.modes)
            approve = p.approvals
            access = p.useAI ? .all : .local
        } else {
            areas = [.security, .quality]
            approve = [:]
            access = .local
        }
        rescan()
    }
}

private struct SourcePreview: View {
    let preview: ReviewPreview
    let projects: Set<UUID>
    @Binding var privateFiles: [UUID: Set<String>]
    private func enabled(_ item: ReviewPreview.File) -> Binding<Bool> {
        Binding(
            get: { privateFiles[item.project]?.contains(item.path) != true },
            set: { value in
                if value {
                    privateFiles[item.project]?.remove(item.path)
                } else {
                    privateFiles[item.project, default: []].insert(item.path)
                }
            })
    }
    @State private var filter = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let names = preview.files.filter { projects.contains($0.project) }
            let kept = names.filter { privateFiles[$0.project]?.contains($0.path) == true }.count
            DisclosureGroup("Eligible for Codex (\(names.count - kept))") {
                Text(
                    "Uncheck files to keep them local during automated reviews and fixes. Your choices are saved when you start."
                ).font(.callout).foregroundStyle(.secondary)
                SearchBox("Filter paths", text: $filter)
                let matches = names.filter { filter.isEmpty || $0.display.localizedCaseInsensitiveContains(filter) }
                if matches.isEmpty { Text("No matching files").foregroundStyle(.secondary) }
                ForEach(matches.prefix(60)) { name in
                    Toggle(name.display, isOn: enabled(name)).font(.system(.caption, design: .monospaced)).frame(
                        maxWidth: .infinity, alignment: .leading)
                }
                if matches.count > 60 {
                    Text("Showing 60 paths. Refine the filter to see others.").foregroundStyle(.secondary)
                }
            }
            Text("\(preview.local + preview.files.count - names.count + kept) local only · \(preview.skipped) excluded")
                .font(.callout).foregroundStyle(
                    .secondary)
        }
    }
}
