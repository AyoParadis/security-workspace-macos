import SwiftUI

struct Preferences: View {
    let startDemo: () -> Void
    @Environment(Store.self) private var store
    @AppStorage("workspaceAppearance") private var appearance = WorkspaceAppearance.aurora

    var body: some View {
        SheetFrame(title: "Settings", subtitle: "Customize your workspace on this Mac.", height: 586) {
            WorkspaceScroll {
                VStack(alignment: .leading, spacing: 18) {
                    UpdatePanel()
                    Picker("Appearance", selection: $appearance) {
                        ForEach(WorkspaceAppearance.allCases, id: \.self) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }.pickerStyle(.segmented)
                    HStack(spacing: 12) {
                        SymbolBadge(symbol: "play.rectangle.fill", tint: .cyan).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Demo mode").font(.headline)
                            Text("Explore a review with a sample project.").foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Button("Open demo", action: startDemo)
                            .buttonStyle(.glass).controlSize(.large)
                            .keyboardShortcut("d", modifiers: [.command, .shift])
                            .help("Open the launch demo or tutorial · ⇧⌘D")
                    }.panel(14)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Tools on this Mac").font(.headline)
                        ForEach(["codex", "claude", "gh", "git"], id: \.self) { tool in
                            let installed = Tools.locate(tool) != nil
                            HStack {
                                Text(
                                    ["gh": "GitHub CLI", "codex": "Codex", "claude": "Claude Code", "git": "Git"][tool]
                                        ?? tool)
                                Spacer()
                                Label(
                                    installed ? "Installed" : "Missing",
                                    systemImage: installed ? "checkmark.circle.fill" : "exclamationmark.triangle"
                                )
                                .foregroundStyle(installed ? Color.green : .orange)
                            }
                        }
                        Text("Repository connections, hosted agents and publisher checks use the internet.")
                            .foregroundStyle(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
                    }.padding(.horizontal, 4)
                }
            }
        } footer: {
            Label("Review history stays on this Mac", systemImage: "internaldrive").foregroundStyle(.secondary)
            Spacer()
            Button("Done") { store.modal = nil }.keyboardShortcut(.defaultAction)
        }.preferredColorScheme(appearance.scheme)
    }
}
