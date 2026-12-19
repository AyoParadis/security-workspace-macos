import Foundation

enum Remediation {
    static func location(_ path: String, in project: Project) throws -> URL {
        let root = project.root.standardizedFileURL
        let url = root.appendingPathComponent(path).standardizedFileURL
        guard !path.isEmpty, !path.hasPrefix("/"), !path.split(separator: "/").contains(".."),
            url.path.hasPrefix(root.path + "/"), url.resolvingSymlinksInPath().path == url.path,
            !Inventory.secretFile(path), !path.split(separator: "/").contains(".git"),
            project.kind != .file || project.url.path == url.path
        else { throw WorkspaceError("The file is outside the approved project. Refresh the review.") }
        return url
    }
    static func fingerprint(_ command: String, inventory: Inventory) -> String {
        let executable = command.split(separator: " ").first.flatMap { Tools.locate(String($0)) } ?? ""
        let snapshot = inventory.files.map { hashText($0.path) + $0.hash }.joined()
        return hashText("v2:" + hashText(command) + hashText(executable) + snapshot)
    }
    static func draft(_ project: Project, _ review: Review, _ selected: [Finding]) async throws -> Batch {
        if let message = Sources.editBlocker(project) { throw WorkspaceError(message) }
        let inventory = try Inventory.read(project)
        var edits = [Change]()
        var needsTests = false
        for (path, issues) in Dictionary(grouping: selected, by: \.path) {
            try Task.checkCancellation()
            guard let file = inventory.files.first(where: { $0.path == path }), review.hashes[path] == file.hash else {
                continue
            }
            if issues.contains(where: \.reportOnly) { continue }
            var updated = file.text
            if issues.allSatisfy(\.supportsLocalFix) {
                updated = updated.replacingOccurrences(
                    of: #"(?m)[ \t]+(?=\r?$)"#, with: "", options: .regularExpression)
            } else {
                guard review.canSend(path), !file.requiresLocalReview else {
                    continue
                }
                let context = try JSONSerialization.data(
                    withJSONObject: [
                        "file": file.text, "path": path,
                        "issues": issues.map { ["title": $0.title, "suggestion": $0.remedy] },
                    ] as [String: Any])
                let changes = try await Codex.response(
                    prompt: Codex.policy + """
                        Propose minimal edits only for the selected issues. Return exact nonoverlapping unique substrings before and after each change. Preserve unrelated work, comments, public APIs and tests. Do not edit commands, scripts, lockfiles, reports or credentials. If the issues cannot all be resolved safely in this file, return no changes.
                        """ + String(decoding: context, as: UTF8.self), array: "edits",
                    fields: ["before": "string", "after": "string"])
                guard !changes.isEmpty else { continue }
                for change in changes {
                    guard let before = change["before"] as? String, !before.isEmpty,
                        let after = change["after"] as? String,
                        file.text.components(separatedBy: before).count == 2,
                        updated.components(separatedBy: before).count == 2
                    else {
                        updated = file.text
                        break
                    }
                    updated = updated.replacingOccurrences(of: before, with: after)
                }
                needsTests = true
            }
            guard !updated.isEmpty, updated != file.text, !Inventory.sensitive(updated), updated.utf8.count <= 500_000
            else { continue }
            let check = Checks.local(
                SourceFile(path: path, text: updated, hash: hashText(updated)), modes: review.modes)
            if check.contains(where: { issue in issues.contains { $0.matches(issue) } }) { continue }
            edits.append(
                Change(path: path, before: Data(file.text.utf8), after: Data(updated.utf8), issues: issues.map(\.id)))
        }
        guard !edits.isEmpty else {
            throw WorkspaceError(
                "No matching edits could be prepared. Recheck changed files, or open Agent to work through the findings."
            )
        }
        let batch = Batch(
            project: project.id, run: review.id, changes: edits,
            note: needsTests ? "Requires a passing project check." : "Whitespace checks passed.")
        return batch
    }
    static func verify(_ batch: Batch, project: Project) async throws {
        let inventory = try Inventory.read(project)
        let stage = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(
            UUID().uuidString)
        try WorkspacePaths.privateDirectory(stage)
        defer { try? FileManager.default.removeItem(at: stage) }
        guard batch.project == project.id, !batch.changes.isEmpty,
            Set(batch.changes.map(\.path)).count == batch.changes.count
        else { throw WorkspaceError("Invalid change set. Prepare new fixes.") }
        let changes = Dictionary(uniqueKeysWithValues: batch.changes.map { ($0.path, $0) })
        let onlyWhitespace = batch.changes.allSatisfy {
            let original = String(decoding: $0.before, as: UTF8.self)
            return original.replacingOccurrences(of: #"(?m)[ \t]+(?=\r?$)"#, with: "", options: .regularExpression)
                == String(decoding: $0.after, as: UTF8.self)
        }
        for file in inventory.files {
            try Task.checkCancellation()
            let target = stage.appendingPathComponent(file.path)
            if let change = changes[file.path], digest(change.before) != file.hash {
                throw WorkspaceError("A file changed during review. Recheck the project before applying fixes.")
            }
            try WorkspacePaths.privateDirectory(target.deletingLastPathComponent())
            try (changes[file.path]?.after ?? Data(file.text.utf8)).write(to: target)
        }
        guard
            batch.changes.allSatisfy({
                FileManager.default.fileExists(atPath: stage.appendingPathComponent($0.path).path)
            })
        else { throw WorkspaceError("A file is no longer available. Review the project again.") }
        if onlyWhitespace { return }
        guard let command = project.verifiedCommand, !command.isEmpty,
            project.commandFingerprint == fingerprint(command, inventory: inventory),
            !batch.changes.contains(where: {
                ["sh", "bash", "zsh", "command", "lock"].contains(($0.path as NSString).pathExtension)
                    || [
                        "Makefile", "package.json", "Package.swift", "Cargo.toml", "pyproject.toml", "build.gradle",
                        "pom.xml",
                    ].contains(($0.path as NSString).lastPathComponent) || $0.path.contains("scripts/")
            })
        else {
            throw WorkspaceError(
                "Open Verification to approve a check for the current files. Review build script edits in Agent.")
        }
        let parts = command.split(separator: " ").map(String.init)
        if batch.changes.contains(where: { c in parts.contains { $0 == c.path || $0 == "./" + c.path } }) {
            throw WorkspaceError(
                "A proposed change edits the verification command’s input script. Inspect it in Agent.")
        }
        guard let executable = parts.first else { throw WorkspaceError("Choose a test command first.") }
        _ = try await Tools.call(executable, Array(parts.dropFirst()), in: stage, seconds: 300)
        let current = try Inventory.read(project)
        guard current.hashes == inventory.hashes, fingerprint(command, inventory: current) == project.commandFingerprint
        else {
            throw WorkspaceError("The project changed while checks ran. Recheck the project before applying edits.")
        }
        for change in batch.changes {
            let url = stage.appendingPathComponent(change.path)
            guard url.resolvingSymlinksInPath().path == url.path,
                try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]).isRegularFile == true,
                try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true,
                try Data(contentsOf: url) == change.after
            else {
                throw WorkspaceError("The check rewrote a proposed edit. Inspect the diff in Agent.")
            }
        }
    }
    static func write(_ batch: Batch, to project: Project, undo: Bool) throws {
        if let message = Sources.editBlocker(project) { throw WorkspaceError(message) }
        let files = try batch.changes.map { change -> (String, Data, Data) in
            let url = try location(change.path, in: project)
            let current = try Data(contentsOf: url)
            let before = undo ? change.after : change.before
            let after = undo ? change.before : change.after
            guard current == before, FileManager.default.isWritableFile(atPath: url.path) else {
                throw WorkspaceError(
                    "The file \(change.path) changed or became read-only. Your work was preserved. Review it again.")
            }
            return (change.path, before, after)
        }
        var written = [(String, Data, Data)]()
        do {
            for (file, before, after) in files {
                let url = try location(file, in: project)
                guard try Data(contentsOf: url) == before else {
                    throw WorkspaceError("Files changed. Refresh this review.")
                }
                try after.write(to: url, options: .atomic)
                written.append((file, before, after))
                guard try Data(contentsOf: url) == after else {
                    throw WorkspaceError("The saved edit could not be verified.")
                }
            }
        } catch {
            for (file, before, after) in written.reversed() {
                if let url = try? location(file, in: project), (try? Data(contentsOf: url)) == after {
                    try? before.write(to: url, options: .atomic)
                }
            }
            throw error
        }
    }
}
