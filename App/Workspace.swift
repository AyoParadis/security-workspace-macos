import SwiftUI

struct Workspace: View {
    let startDemo: () -> Void
    @Environment(AppUpdates.self) private var updates
    @Environment(Store.self) var store
    @Environment(\.accessibilityReduceMotion) var reduce
    @State private var targeted = false
    @State private var sidebar = true
    @State private var demoRequested = false
    private let headerHeight: CGFloat = 68
    private var standaloneContent: Bool {
        switch store.page {
        case .overview, .projects, .agent: store.library.projects.isEmpty
        case .reviews: store.library.reviews.isEmpty
        case .skills: false
        }
    }
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        @Bindable var model = store
        HStack(spacing: 0) {
            if sidebar {
                NavigationRail().frame(width: 224)
                    .transition(reduce ? .identity : .move(edge: .leading).combined(with: .opacity))
            }
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    Button {
                        sidebar.toggle()
                    } label: {
                        Image(systemName: "sidebar.left")
                    }
                    .buttonStyle(.glass).tint(nil).help("Toggle sidebar").accessibilityLabel("Toggle sidebar")
                    .keyboardShortcut(
                        "s", modifiers: [.control, .command])
                    if store.page == .reviews, store.focused != nil {
                        Button("All reviews", systemImage: "chevron.left") { store.focused = nil }.buttonStyle(.glass)
                    } else if !standaloneContent {
                        Text(store.page.rawValue).font(.system(size: 29, weight: .medium))
                    }
                    Spacer()
                    if let release = updates.release {
                        Button("Update \(release.tag)", systemImage: "arrow.down.circle.fill") {
                            store.modal = .settings
                        }.buttonStyle(.glass).help("View release and copy update prompt")
                            .transition(.opacity)
                    }
                    if store.page == .skills {
                        Button("Attach skill", systemImage: "plus") { store.attach() }.buttonStyle(.glassProminent)
                    } else if store.page != .agent && !store.library.projects.isEmpty
                        && !(store.page == .reviews && store.library.reviews.isEmpty)
                    {
                        Button("New review", systemImage: "plus") { store.setup([]) }.buttonStyle(.glassProminent)
                    }
                }.controlSize(.large).padding(.leading, sidebar ? 26 : 94).padding(.trailing, 26).frame(
                    height: headerHeight
                )
                .background { Color.clear.contentShape(Rectangle()).gesture(WindowDragGesture()) }
                ZStack {
                    Group {
                        switch store.page {
                        case .overview: Overview()
                        case .projects: Projects()
                        case .reviews:
                            if let r = store.review(store.focused) { Report(run: r).id(r.id) } else { History() }
                        case .agent: AgentView()
                        case .skills: SkillLibrary()
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                        .id(store.page)
                        .transition(
                            reduce
                                ? .identity
                                : .asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .opacity))
                    if targeted {
                        RoundedRectangle(cornerRadius: 24).fill(.cyan.opacity(0.14)).overlay {
                            RoundedRectangle(cornerRadius: 24).stroke(.cyan, style: .init(lineWidth: 2, dash: [8]))
                        }.padding().allowsHitTesting(false)
                    }
                }
            }
        }
        .animation(reduce ? nil : .easeInOut(duration: 0.2), value: updates.release)
        .ignoresSafeArea(.container, edges: .top)
        .background {
            Aurora(hero: standaloneContent, page: store.page).ignoresSafeArea()
        }
        .tint(scheme == .dark ? .rgb(0x60d9ff) : .rgb(0x394ad6))
        .animation(reduce ? nil : .smooth(duration: 0.26), value: sidebar)
        .animation(reduce ? nil : .easeOut(duration: 0.18), value: targeted)
        .dropDestination(for: URL.self) { urls, _ in
            if let link = urls.first, !link.isFileURL {
                Task { await store.connect([link.absoluteString]) }
            } else {
                store.add(urls)
            }
            return true
        } isTargeted: {
            targeted = $0
        }
        .animation(reduce ? nil : .easeInOut(duration: 0.32), value: store.page)
        .animation(reduce ? nil : .easeOut(duration: 0.18), value: store.focused)
        .overlay(alignment: .bottom) {
            if let notice = store.notice {
                Text(notice).padding(.vertical, 12).padding(.horizontal, 18).background(.regularMaterial, in: Capsule())
                    .shadow(color: .black.opacity(0.08), radius: 12).padding(22).allowsHitTesting(false)
            }
        }.animation(reduce ? nil : .easeInOut(duration: 0.2), value: store.notice)
        .sheet(
            item: $model.modal,
            onDismiss: {
                guard demoRequested else { return }
                demoRequested = false
                startDemo()
            }
        ) { sheet in
            Group {
                switch sheet {
                case .sample: SampleReview()
                case .connect: Connection()
                case .agentConnect: Connection(forAgent: true)
                case .setup: ReviewSetup()
                case .settings:
                    Preferences {
                        demoRequested = true
                        store.modal = nil
                    }
                case .skill(let s): SkillInfo(skill: s)
                case .checks(let id): if let p = store.project(id) { VerificationView(project: p) }
                case .live(let id): if let r = store.review(id) { AddSkill(run: r) }
                case .diff(let id):
                    if let b = store.library.batches.first(where: { $0.id == id }) { DiffView(batch: b) }
                }
            }.environment(store).presentationBackground { SheetAtmosphere(page: store.page) }.alert(
                "Action needed",
                isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })
            ) {
                Button("OK") { store.error = nil }
            } message: {
                Text(store.error ?? "")
            }
        }
        .alert(
            "Action needed",
            isPresented: Binding(
                get: { store.modal == nil && store.error != nil }, set: { if !$0 { store.error = nil } })
        ) {
            Button("OK") { store.error = nil }
        } message: {
            Text(store.error ?? "")
        }
    }
}

struct NavigationRail: View {
    @Environment(Store.self) var store
    @Environment(\.accessibilityReduceMotion) var reduced
    @Environment(\.colorScheme) var scheme
    @Namespace var selection
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                PrismShield(size: 58).frame(width: 38, height: 46).allowsHitTesting(false)
                Text("Security\nWorkspace").font(.system(size: 17, weight: .bold, design: .rounded)).tracking(-0.25)
                Spacer()
            }.padding(.horizontal, 18).padding(.top, 51).padding(.bottom, 30)
                .contentShape(Rectangle()).gesture(WindowDragGesture())
            VStack(spacing: 7) {
                ForEach(Destination.allCases) { item in
                    let selected = store.page == item
                    let count =
                        item == .reviews
                        ? store.active.count
                        : item == .agent ? store.sessions.live.count : item == .skills ? store.updatesAvailable : 0
                    Button {
                        store.page = item
                        store.focused = nil
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: item.symbol).symbolVariant(.fill)
                                .font(.system(size: 18, weight: .medium)).frame(width: 26)
                                .foregroundStyle(
                                    (scheme == .dark
                                        ? (selected ? item.lighting.highlight : Color.white.opacity(0.78))
                                        : item.lighting.base).gradient
                                )
                                .shadow(color: item.lighting.highlight.opacity(selected ? 0.45 : 0), radius: 7)
                                .scaleEffect(selected && !reduced ? 1.12 : 1)
                            Text(item.rawValue).font(.system(size: 14, weight: selected ? .semibold : .medium))
                            Spacer()
                            if count > 0 { Text(String(count)).monospacedDigit().foregroundStyle(.secondary) }
                        }.padding(.horizontal, 12).frame(height: 50)
                            .background {
                                if selected {
                                    RoundedRectangle(cornerRadius: 13).fill(
                                        LinearGradient(
                                            colors: [Color.primary.opacity(0.14), Color.primary.opacity(0.045)],
                                            startPoint: .leading, endPoint: .trailing)
                                    )
                                    .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.white.opacity(0.19)))
                                    .matchedGeometryEffect(id: "page", in: selection)
                                }
                            }
                    }.buttonStyle(HoverRow()).accessibilityAddTraits(selected ? .isSelected : [])
                }
            }.padding(.horizontal, 11).animation(reduced ? nil : .smooth(duration: 0.28), value: store.page)
            Spacer()
            if let run = store.active.first {
                Button {
                    store.open(run.id)
                } label: {
                    HStack {
                        Image(systemName: "waveform.path.ecg").foregroundStyle(.cyan)
                        VStack(alignment: .leading) {
                            Text(run.name).lineLimit(1)
                            Text(run.status.title).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption)
                    }.padding(10)
                }.buttonStyle(HoverRow()).padding(.horizontal, 10)
            }
            Divider().padding(.horizontal, 20).padding(.vertical, 6)
            Button {
                store.modal = .settings
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "gearshape").frame(width: 22)
                    Text("Settings")
                    Spacer()
                }.font(.system(size: 14, weight: .medium)).padding(12)
            }.buttonStyle(HoverRow()).padding(.horizontal, 11).padding(.bottom, 12).help("Settings · ⌘,")
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 6)
        .background(.black.opacity(scheme == .dark ? 0.095 : 0.025))
        .overlay(alignment: .trailing) { Divider() }
    }
}
