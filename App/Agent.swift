import SwiftTerm
import SwiftUI

enum AgentTool: String, CaseIterable {
    case codex = "Codex"
    case claude = "Claude Code"
    var binary: String { self == .codex ? "codex" : "claude" }
}
@MainActor final class TerminalSession: NSObject, LocalProcessTerminalViewDelegate {
    let terminal = LocalProcessTerminalView(frame: NSRect(x: 0, y: 0, width: 900, height: 500))
    let id = UUID()
    var ended: ((Bool) -> Void)?
    init(tool: AgentTool, executable: String, root: URL, prompt: String, resume: Bool) {
        super.init()
        terminal.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        terminal.nativeForegroundColor = NSColor(srgbRed: 0.94, green: 0.96, blue: 1, alpha: 1)
        terminal.nativeBackgroundColor = NSColor(srgbRed: 0.06, green: 0.08, blue: 0.125, alpha: 1)
        terminal.caretColor = .systemBlue
        terminal.processDelegate = self
        var env = ProcessInfo.processInfo.environment
        let inherited = (env["PATH"] ?? "").split(separator: ":").filter { $0.hasPrefix("/") }
        env["PATH"] = ([Tools.searchPath] + inherited.map(String.init)).joined(separator: ":")
        env["TERM"] = "xterm-256color"
        env["COLORFGBG"] = "15;0"
        env["COLORTERM"] = "truecolor"
        env["PWD"] = root.path
        var args = [String]()
        if resume {
            args = tool == .codex ? ["resume"] : ["--resume"]
        } else if !prompt.isEmpty {
            args = [prompt.hasPrefix("-") ? " " + prompt : prompt]
        }
        terminal.startProcess(
            executable: executable, args: args, environment: env.map { "\($0.key)=\($0.value)" },
            currentDirectory: root.path)
    }
    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}
    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func processTerminated(source: TerminalView, exitCode: Int32?) { ended?(exitCode != 0) }
    func processFailedToStart(source: TerminalView, error: LocalProcessError) { ended?(true) }
}
@Observable @MainActor final class AgentSessions {
    var tool = AgentTool.codex
    var live = [String: TerminalSession]()
    var failure: String?
    func key(_ p: Project, for choice: AgentTool? = nil) -> String { p.id.uuidString + (choice ?? tool).binary }
    func launch(_ project: Project, _ prompt: String, resume: Bool = false) throws {
        guard let executable = Tools.locate(tool.binary) else {
            throw WorkspaceError("Install \(tool.rawValue) on this Mac, then try again.")
        }
        guard FileManager.default.isReadableFile(atPath: project.path) else {
            throw WorkspaceError("Reconnect this project before opening Agent.")
        }
        guard resume || prompt.utf8.count < 120_000 else {
            throw WorkspaceError(
                "This task is too long for the CLI. Select a smaller group of findings or shorten the task.")
        }
        let k = key(project)
        let session = TerminalSession(
            tool: tool, executable: executable, root: project.root, prompt: prompt, resume: resume)
        let provider = tool.rawValue
        failure = nil
        session.ended = { [weak self, weak session] failed in
            guard let self, let session, self.live[k] === session else { return }
            self.live[k] = nil
            if failed {
                self.failure =
                    "\(provider) stopped in \(project.name). Check the CLI and your sign-in, then reopen or resume the session."
            }
        }
        live[k] = session
    }
    func stop(_ project: Project) { live.removeValue(forKey: key(project))?.terminal.terminate() }
}
struct TerminalPane: NSViewRepresentable {
    let session: TerminalSession
    func makeNSView(context: Context) -> LocalProcessTerminalView {
        let view = session.terminal
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return view
    }
    func updateNSView(_ view: LocalProcessTerminalView, context: Context) {}
}
struct AgentView: View {
    @Environment(Store.self) var store
    @State private var ending = false
    var body: some View {
        @Bindable var model = store
        @Bindable var hub = store.sessions
        VStack(spacing: 18) {
            if let p = store.project(store.agentProject) ?? store.library.projects.first {
                let active = hub.live[hub.key(p)]
                HStack(spacing: 14) {
                    Picker(
                        "Project",
                        selection: Binding(
                            get: { Optional(p.id) },
                            set: {
                                store.agentProject = $0
                                store.agentPrompt = ""
                            })
                    ) {
                        ForEach(store.library.projects) { item in
                            let running = AgentTool.allCases.filter { hub.live[hub.key(item, for: $0)] != nil }.map(
                                \.rawValue)
                            Text(running.isEmpty ? item.name : item.name + " · " + running.joined(separator: ", ")).tag(
                                Optional(item.id))
                        }
                    }.labelsHidden().frame(minWidth: 110, maxWidth: 265).layoutPriority(-1).help(p.name)
                    Picker("Agent", selection: $hub.tool) {
                        ForEach(AgentTool.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 210)
                    Spacer()
                    if active != nil {
                        Button("End session", role: .destructive) { ending = true }
                            .confirmationDialog("End this agent session?", isPresented: $ending) {
                                Button("End session", role: .destructive) { hub.stop(p) }
                            }
                    }
                    Button("Recheck") { store.setup([p.id]) }
                }
                if let failure = hub.failure {
                    HStack {
                        Label(failure, systemImage: "exclamationmark.triangle")
                        Spacer()
                        Button("Dismiss") { hub.failure = nil }
                    }.panel(12)
                }
                if let active {
                    if !store.agentPrompt.isEmpty {
                        HStack {
                            Text(store.agentPrompt).lineLimit(2).font(.callout)
                            Spacer()
                            Button("Copy task") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(store.agentPrompt, forType: .string)
                                store.agentPrompt = ""
                                store.notify("Task copied. Paste it into the session to continue.")
                            }
                        }
                    }
                    TerminalPane(session: active).id(active.id).padding(10).background(
                        Color(red: 0.06, green: 0.08, blue: 0.125), in: RoundedRectangle(cornerRadius: 12))
                    HStack {
                        Label(p.root.path, systemImage: "folder").lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text("Live session")
                    }.foregroundStyle(.secondary)
                } else {
                    WorkspaceScroll {
                        VStack(spacing: 16) {
                            PrismShield(size: 142, symbol: "terminal")
                            Text("Work with \(hub.tool.rawValue)").font(
                                .system(size: 28, weight: .bold, design: .rounded))
                            Text(
                                "This agent can send code to its provider and edit files with your CLI permissions. Review Undo won’t restore those edits."
                            ).multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 415)
                            if p.kind == .file {
                                Text("The session opens in the containing folder and can access other files.")
                                    .foregroundStyle(.secondary)
                            }
                            Button {
                                NSWorkspace.shared.open(p.root)
                            } label: {
                                Label(p.root.path, systemImage: "folder").lineLimit(1).truncationMode(.middle)
                            }.buttonStyle(.link)
                            TextField(
                                "Optional task for \(hub.tool.rawValue)", text: $model.agentPrompt, axis: .vertical
                            )
                            .lineLimit(3...7).workspaceInput()
                            HStack {
                                Button("Resume a session") { launch(p, true) }
                                Button(store.agentPrompt.isEmpty ? "Open \(hub.tool.rawValue)" : "Start task") {
                                    launch(p, false)
                                }.buttonStyle(.borderedProminent)
                            }.controlSize(.large)
                        }.frame(maxWidth: 510).panel(22).padding(.vertical, 14).frame(maxWidth: .infinity)
                    }.scrollBounceBehavior(.basedOnSize).defaultScrollAnchor(.center, for: .alignment)
                }
            } else {
                ModuleIntro(page: .agent)
            }
        }.padding(store.library.projects.isEmpty ? 0 : 24)
    }
    func launch(_ p: Project, _ resume: Bool) {
        do {
            try store.sessions.launch(p, store.agentPrompt, resume: resume)
            if !resume { store.agentPrompt = "" }
        } catch { store.fail(error) }
    }
}
