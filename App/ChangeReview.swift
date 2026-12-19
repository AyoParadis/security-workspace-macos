import SwiftUI

struct BatchRow: View {
    @Environment(Store.self) var store
    let batch: Batch
    var body: some View {
        HStack {
            Image(systemName: "doc.badge.gearshape").foregroundStyle(.blue)
            VStack(alignment: .leading, spacing: 4) {
                Text(
                    "\(batch.changes.count) \(batch.changes.count == 1 ? "file" : "files") · \(batch.state.rawValue.capitalized)"
                ).bold()
                Text(batch.note).foregroundStyle(.secondary)
            }
            Spacer()
            if batch.state == .applied && !store.active.contains(where: { $0.project == batch.project }) {
                Button("Undo") { store.undo(batch) }.disabled(store.fixing != nil)
            }
            Button("View diff") { store.modal = .diff(batch.id) }
        }.panel(14)
    }
}
struct DiffView: View {
    @Environment(Store.self) var store
    var batch: Batch
    @State var diff = ""
    var body: some View {
        SheetFrame(title: "\(batch.state.rawValue.capitalized) changes", subtitle: batch.note, width: 760, height: 590)
        {
            WorkspaceScroll([.vertical, .horizontal]) {
                Text(diff.isEmpty ? "Comparing files…" : diff).font(.system(.body, design: .monospaced)).textSelection(
                    .enabled)
            }.task {
                var out = ""
                for change in batch.changes {
                    let before = String(decoding: change.before, as: UTF8.self).components(separatedBy: "\n")
                    let after = String(decoding: change.after, as: UTF8.self).components(separatedBy: "\n")
                    let delta = after.difference(from: before)
                    out += change.path + "\n"
                    for edit in delta {
                        switch edit {
                        case .remove(let n, let s, _): out += "− \(n+1)   \(s)\n"
                        case .insert(let n, let s, _): out += "+ \(n+1)   \(s)\n"
                        }
                    }
                    out += "\n"
                }
                diff = out
            }
        } footer: {
            if let p = store.project(batch.project) {
                Button("Reveal project") { NSWorkspace.shared.activateFileViewerSelecting([p.url]) }
                Spacer()
                if batch.state == .applied {
                    Button("Undo changes") { store.undo(batch) }.disabled(
                        store.fixing != nil || store.active.contains { $0.project == p.id })
                }
                if batch.state == .proposed, let recent = store.library.reviews.first(where: { $0.project == p.id }),
                    recent.id != batch.run
                {
                    Button("Open latest review") {
                        store.modal = nil
                        store.open(recent.id)
                    }.buttonStyle(.borderedProminent)
                } else if batch.state == .proposed {
                    Button("Verification") { store.modal = .checks(p.id) }
                    Button(store.fixing == nil ? "Verify and apply" : "Checking…") {
                        Task { await store.apply(batch, p) }
                    }.disabled(store.fixing != nil)
                }
                Button("Done") { store.modal = nil }.keyboardShortcut(.defaultAction)
            }
        }
    }
}
struct VerificationView: View {
    @Environment(Store.self) var store
    var project: Project
    @State var command = ""
    @State var saving = false
    var body: some View {
        SheetFrame(title: "Verification", subtitle: project.name, height: 390) {
            VStack(alignment: .leading, spacing: 16) {
                Text(
                    "Choose a trusted check to run on a temporary copy before applying fixes. This command can execute project code with your Mac account’s permissions."
                ).fixedSize(horizontal: false, vertical: true)
                TextField("Example: swift test", text: $command).workspaceInput().controlSize(.large)
                Text(
                    "Use space-separated arguments without secrets or pipes. Approval expires when eligible project files change. Dependencies and private files are excluded from the copy."
                ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } footer: {
            if project.verifiedCommand != nil {
                Button("Remove approval") { Task { await store.configure("", for: project) } }
            }
            Spacer()
            Button(saving ? "Saving…" : "Approve check") {
                saving = true
                Task {
                    await store.configure(command, for: project)
                    saving = false
                }
            }.disabled(saving || command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty).buttonStyle(
                .borderedProminent)
        }.onAppear { command = project.verifiedCommand ?? "" }
    }
}
