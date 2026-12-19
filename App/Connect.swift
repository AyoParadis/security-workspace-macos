import SwiftUI

struct SheetFrame<Content: View, Footer: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String, subtitle: String
    var width: CGFloat = 610
    var height: CGFloat = 548
    @ViewBuilder var content: () -> Content
    @ViewBuilder var footer: () -> Footer
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                Headline(title, subtitle)
                Button("Close", systemImage: "xmark.circle.fill") { dismiss() }.labelStyle(.iconOnly)
                    .buttonStyle(.plain).foregroundStyle(.secondary).font(.title2).keyboardShortcut(.cancelAction)
            }
            content().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider()
            HStack(spacing: 12) { footer() }.controlSize(.large)
        }.padding(26).frame(width: width, height: height)
    }
}
struct Connection: View {
    var forAgent = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(Store.self) var store
    @State var link = ""
    @State var repos = [Repository]()
    @State var loading = false
    @State var filter = ""
    @State var chosen = Set<String>()
    @State var githubError: String?
    @State var task: Task<Void, Never>?
    var filtered: [Repository] {
        repos.filter { filter.isEmpty || $0.fullName.localizedCaseInsensitiveContains(filter) }
    }
    var address: String { link.trimmingCharacters(in: .whitespacesAndNewlines) }
    var browsing: Bool { !repos.isEmpty || loading || githubError != nil }
    func option(_ title: String, _ detail: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                SymbolBadge(symbol: symbol)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(detail).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }.panel(14)
        }.buttonStyle(HoverRow())
    }
    var body: some View {
        SheetFrame(
            title: browsing ? "Choose repositories" : "Connect a project",
            subtitle: browsing
                ? "Select one or more GitHub repositories to copy to this Mac."
                : forAgent
                    ? "Choose where your code lives. You’ll select an agent next."
                    : "Choose where your code lives. You’ll set up the review next.", height: browsing ? 560 : 445
        ) {
            VStack(alignment: .leading, spacing: 14) {
                if !browsing {
                    option("Browse this Mac", "Choose files, folders or apps.", "folder.badge.plus") { store.browse() }
                    option(
                        "Browse GitHub", "Use your signed-in GitHub CLI account.",
                        "point.3.connected.trianglepath.dotted"
                    ) { load() }
                    Text("Or paste a Git URL").font(.headline)
                    HStack {
                        TextField("https://github.com/owner/project", text: $link).workspaceInput()
                            .onSubmit { if !address.isEmpty && store.busy == nil { connect([address]) } }
                        Button("Connect") { connect([address]) }.buttonStyle(.borderedProminent).disabled(
                            address.isEmpty)
                    }.controlSize(.large)
                } else if loading {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("Loading your GitHub repositories…")
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let githubError {
                    EmptyPanel(
                        title: "GitHub unavailable", text: githubError, icon: "icloud.slash", button: "Try again"
                    ) { load() }
                } else {
                    HStack {
                        SearchBox("Search repositories", text: $filter)
                        let ids = Set(filtered.map(\.id))
                        if !ids.isEmpty {
                            Button(chosen.isSuperset(of: ids) ? "Deselect \(ids.count)" : "Select all \(ids.count)") {
                                if chosen.isSuperset(of: ids) { chosen.subtract(ids) } else { chosen.formUnion(ids) }
                            }.buttonStyle(.link)
                        }
                    }
                    if filtered.isEmpty {
                        Button("No matching repositories. Clear search") { filter = "" }.buttonStyle(.link)
                    }
                    WorkspaceScroll {
                        LazyVStack(spacing: 2) {
                            ForEach(filtered) { repo in
                                Button {
                                    if !chosen.insert(repo.id).inserted { chosen.remove(repo.id) }
                                } label: {
                                    HStack {
                                        Image(systemName: chosen.contains(repo.id) ? "checkmark.square.fill" : "square")
                                            .foregroundStyle(.blue)
                                        Text(repo.fullName).lineLimit(1).truncationMode(.middle)
                                        if repo.isPrivate { Image(systemName: "lock").foregroundStyle(.secondary) }
                                        Spacer()
                                        Text(repo.archived ? "Archived" : repo.defaultBranch).foregroundStyle(
                                            .secondary)
                                    }.padding(7)
                                }.buttonStyle(HoverRow())
                            }
                        }
                    }
                }
            }.disabled(store.busy != nil)
        } footer: {
            if let progress = store.busy {
                ProgressView().controlSize(.small)
                Text(progress)
                Spacer()
                Button("Stop") { task?.cancel() }
            } else {
                if browsing {
                    Button("Back") {
                        task?.cancel()
                        repos = []
                        loading = false
                        filter = ""
                        chosen = []
                        githubError = nil
                    }
                    Spacer()
                    if !repos.isEmpty {
                        Button(chosen.isEmpty ? "Connect selected" : "Connect \(chosen.count)") {
                            connect(chosen.sorted().map { "https://github.com/" + $0 })
                        }.buttonStyle(.borderedProminent).disabled(chosen.isEmpty)
                    }
                } else {
                    if !store.library.projects.isEmpty { Button("Existing projects") { store.setup([]) } }
                    Spacer()
                    Button("Cancel") { store.modal = nil }
                }
            }
        }.animation(reduced ? nil : .smooth(duration: 0.25), value: browsing).onDisappear { task?.cancel() }
    }
    func connect(_ links: [String]) { task = Task { await store.connect(links) } }
    func load() {
        loading = true
        task = Task {
            defer { if !Task.isCancelled { loading = false } }
            do {
                let result = try await Sources.repositories()
                guard !Task.isCancelled else { return }
                repos = result
                if repos.isEmpty {
                    githubError = "No repositories found. Connect a local project or check your GitHub account."
                }
            } catch {
                guard !Task.isCancelled else { return }
                githubError = (error as? WorkspaceError)?.message ?? "Couldn’t load repositories. Check GitHub access."
            }
        }
    }
}
