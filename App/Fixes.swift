import Foundation

extension Store {
    func configure(_ command: String, for p: Project) async {
        do {
            if !command.isEmpty {
                guard let tool = command.split(separator: " ").first, Tools.locate(String(tool)) != nil,
                    !Inventory.sensitive(command)
                else {
                    throw WorkspaceError("Choose an installed command and remove any private values.")
                }
            }
            let files = command.isEmpty ? Inventory() : try await Task.detached { try Inventory.read(p) }.value
            guard let index = library.projects.firstIndex(where: { $0.id == p.id }) else { return }
            library.projects[index].verifiedCommand = command.isEmpty ? nil : command
            library.projects[index].commandFingerprint =
                command.isEmpty ? nil : Remediation.fingerprint(command, inventory: files)
            save()
            if !command.isEmpty, let latest = library.reviews.first(where: { $0.project == p.id }),
                let pending = library.batches.first(where: { $0.run == latest.id && $0.state == .proposed })
            {
                modal = .diff(pending.id)
            } else {
                modal = nil
            }
            notify(command.isEmpty ? "Approval removed" : "Check approved for \(p.name)")
        } catch { fail(error) }
    }
    func fix(_ run: Review, issues: [Finding]) {
        guard fixing == nil, !issues.isEmpty, let p = project(run.project) else { return }
        fixing = run.id
        Task {
            defer { fixing = nil }
            do {
                let b = try await Remediation.draft(p, run, issues)
                library.batches.insert(b, at: 0)
                guard save() else { return }
                fixing = nil
                await apply(b, p)
            } catch { fail(error) }
        }
    }
    func apply(_ batch: Batch, _ p: Project) async {
        guard fixing == nil else {
            error = "Wait for the current fix to finish before applying another."
            return
        }
        guard library.reviews.first(where: { $0.project == p.id })?.id == batch.run else {
            error = "Open the latest review to prepare fresh changes."
            return
        }
        fixing = batch.run
        defer { fixing = nil }
        guard let i = library.batches.firstIndex(where: { $0.id == batch.id && $0.state == .proposed }) else { return }
        guard !active.contains(where: { $0.project == p.id }) else {
            error = "Finish this review before applying changes."
            return
        }
        do {
            try await Remediation.verify(batch, project: p)
            guard project(p.id)?.commandFingerprint == p.commandFingerprint else {
                throw WorkspaceError("The approved check changed. Try again.")
            }
            library.batches[i].state = .applying
            guard save() else { return }
            try Remediation.write(batch, to: p, undo: false)
            library.batches[i].state = .applied
            library.batches[i].note = "Checks passed. Review the diff or undo the changes."
            if let j = library.reviews.firstIndex(where: { $0.id == batch.run }) {
                library.reviews[j].record("Applied \(batch.changes.count) file changes. Rechecking.")
            }
            save()
            modal = nil
            notify("Changes applied. Reviewing the result.")
            fixing = nil
            if let r = review(batch.run) {
                var expected = r.hashes
                for c in batch.changes { expected[c.path] = digest(c.after) }
                recheck(r, expected: expected)
            }
        } catch {
            if library.batches[i].state == .applying { library.batches[i].state = .conflict }
            library.batches[i].note =
                (error as? WorkspaceError)?.message
                ?? "Verification stopped. Inspect the proposed changes before retrying."
            save()
            modal = .diff(batch.id)
        }
    }
    private func recheck(_ run: Review, expected: [String: String]) {
        let id = run.project
        start(
            [id], run.modes, access: run.ai ? .all : .local, full: true, perProject: [id: run.selected],
            scope: [id: expected])
    }
    func undo(_ b: Batch) {
        guard fixing == nil, !active.contains(where: { $0.project == b.project }) else {
            error = "Wait for the current work to finish before undoing changes."
            return
        }
        guard let i = library.batches.firstIndex(where: { $0.id == b.id && $0.state == .applied }),
            let p = project(b.project)
        else { return }
        do {
            try Remediation.write(b, to: p, undo: true)
            library.batches[i].state = .reverted
            library.batches[i].note = "Original files restored."
            save()
            modal = nil
            notify("Changes undone")
            if let r = review(b.run) { recheck(r, expected: r.hashes) }
        } catch { fail(error) }
    }
}
