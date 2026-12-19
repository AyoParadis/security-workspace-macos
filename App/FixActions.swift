import SwiftUI

struct FixActions: View {
    @Environment(Store.self) var store
    let run: Review
    let project: Project?
    let shown: [Finding]
    let selected: Set<UUID>
    let filtered: Bool
    @State private var plan = false
    var body: some View {
        let selection = FixSelection(review: run, shown: shown, selected: selected)
        let editable = selection.editable
        let targets = selection.targets
        let picked = selection.picked
        let onlyTaste = selection.onlyTaste
        let localOnly = selection.requiresAgent
        let label =
            editable.count != shown.count && picked.isEmpty && !onlyTaste
            ? "Fix eligible (\(targets.count))"
            : !picked.isEmpty
                ? "Fix selected (\(picked.count))"
                : onlyTaste ? "Improve Taste" : filtered ? "Fix matching (\(targets.count))" : "Fix all issues"
        let blocker = project.flatMap(Sources.editBlocker)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button(plan ? "Hide fix plan" : "Show fix plan", systemImage: "list.number") { plan.toggle() }
                Spacer()
                if store.fixing == run.id {
                    ProgressView().controlSize(.small)
                    Text("Preparing and checking changes…")
                } else if editable.isEmpty && !shown.isEmpty {
                    Button("Connect source") { store.browse() }.buttonStyle(.borderedProminent)
                } else if blocker == nil {
                    if localOnly, let project {
                        Button("Work in Agent") { store.agent(project, issues: targets) }.buttonStyle(
                            .borderedProminent)
                    } else {
                        Button(label) { store.fix(run, issues: targets) }.buttonStyle(.borderedProminent).disabled(
                            targets.isEmpty || store.fixing != nil)
                    }
                    if !selection.byLevel.isEmpty {
                        Menu("Fix by level") {
                            ForEach(Level.allCases) { level in
                                if let group = selection.byLevel[level] {
                                    Button(
                                        level == .taste
                                            ? "Improve Taste (\(group.count))"
                                            : "Fix \(level.rawValue) (\(group.count))"
                                    ) { store.fix(run, issues: group) }
                                }
                            }
                        }.fixedSize().disabled(store.fixing != nil)
                    }
                }
            }.controlSize(.large)
            if editable.isEmpty && !shown.isEmpty {
                Text("Imported reports are read-only.").foregroundStyle(.secondary)
            } else if let blocker {
                Text(blocker).foregroundStyle(.secondary)
                Button("Connect source") { store.browse() }
            } else {
                HStack {
                    Text(
                        localOnly
                            ? "Local checks keep source on this Mac. Interactive agents have separate access."
                            : onlyTaste
                                ? "Taste suggestions are optional. Review changes and undo them at any time."
                                : picked.isEmpty && editable.count > targets.count
                                    ? "Taste suggestions are separate. Select them to include them."
                                    : "Fixes apply locally after checks pass. You can undo them."
                    ).font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button("Verification") { store.modal = .checks(run.project) }.buttonStyle(.link)
                }
            }
            if plan {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array((editable.isEmpty ? shown : targets).enumerated()), id: \.element.id) { i, f in
                        Text("\(i+1). \(f.remedy)").frame(maxWidth: .infinity, alignment: .leading)
                        Text(f.path + " · " + f.level.rawValue).font(.callout).foregroundStyle(.secondary)
                    }
                    Divider()
                    Text(
                        editable.isEmpty
                            ? "Connect the original source to make changes."
                            : "Run approved checks, recheck changed files, then review the diff."
                    ).fontWeight(.medium)
                }.panel()
            }
        }
    }
}
