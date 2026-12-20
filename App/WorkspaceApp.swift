import AppKit
import SwiftUI

enum WorkspaceAppearance: String, CaseIterable {
    case aurora = "Aurora"
    case system = "System"
    case light = "Light"
    case dark = "Dark"
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark, .aurora: .dark
        }
    }
}

@main struct WorkspaceApp: App {
    @State private var updates = AppUpdates()
    @State private var demo = false
    @State private var store = Store()
    @AppStorage("workspaceAppearance") private var appearance = WorkspaceAppearance.aurora
    var body: some Scene {
        Window("Security Workspace", id: "workspace") {
            Group {
                if demo { DemoMode { demo = false } } else { Workspace(startDemo: { demo = true }).environment(store) }
            }
            .environment(updates)
            .task(id: updates.automatic) { await updates.monitor() }
            .preferredColorScheme(demo ? .dark : appearance.scheme)
            .frame(minWidth: 900, minHeight: 620)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                store.save()
                for session in store.sessions.live.values { session.terminal.terminate() }
            }
        }.windowStyle(.hiddenTitleBar).defaultSize(width: 1170, height: 770)
            .commands {
                CommandGroup(replacing: .newItem) {
                    Button("New Review") { store.setup([]) }.keyboardShortcut("n").disabled(demo)
                    Button("Connect Project…") { store.modal = .connect }.keyboardShortcut("o").disabled(demo)
                }
                CommandGroup(replacing: .appSettings) {
                    Button("Settings…") { store.modal = .settings }.keyboardShortcut(",").disabled(demo)
                }
                CommandMenu("Workspace") {
                    if demo {
                        Button("Exit Demo") { demo = false }
                            .keyboardShortcut("d", modifiers: [.command, .shift])
                        Divider()
                    }
                    ForEach(Array(Destination.allCases.enumerated()), id: \.offset) { i, d in
                        Button(d.rawValue) {
                            store.focused = nil
                            store.page = d
                        }.keyboardShortcut(KeyEquivalent(Character(String(i + 1)))).disabled(demo)
                    }
                }
            }
    }
}
