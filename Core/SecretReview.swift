import Foundation

/// Extra security checks only. Neither patches nor bundle contents enter the source inventory.
struct SecretReview {
    var findings = [Finding]()
    var partial = false
    var inspected = 0
    var history = false
    var shallow = false
    var summary: String {
        let unit = history ? (inspected == 1 ? "commit" : "commits") : (inspected == 1 ? "file" : "files")
        let count = "\(history ? "Git history" : "Compiled app") · \(inspected) \(unit)"
        let note = shallow ? " Shallow checkout. Refresh the managed repository or connect a full clone." :
            partial ? " Some data was unavailable or exceeded the scan limits." : ""
        let noun = findings.count == 1 ? "secret" : "secrets"
        return "\(count) checked · \(findings.count) possible \(noun)." + note
    }

    static func supported(_ p: Project) -> Bool {
        p.kind == .app || [.git, .github, .remote].contains(p.kind)
    }

    static func scan(_ p: Project) throws -> SecretReview {
        var result = SecretReview()
        guard p.root.resolvingSymlinksInPath().path == p.root.path else {
            throw WorkspaceError("Reconnect the project before checking for secrets.")
        }
        if p.kind == .app {
            try result.bundle(p.root)
        } else if supported(p) {
            try result.commits(p.root)
        }
        return result
    }

    private mutating func inspect(_ text: String, path: String, start: Int, commit: String? = nil) {
        var inventory = Inventory()
        _ = inventory.inspectCredentials(text, path: path)
        if inventory.limited { partial = true }
        for var finding in inventory.credentialFindings {
            guard findings.count < 500 else { partial = true; break }
            finding.line += start - 1
            if let commit {
                finding.title = "Possible secret in Git history"
                finding.commitID = commit
                finding.evidence = "Commit \(commit)\n\(path) · line \(finding.line)\nCredential hidden."
                finding.reason = "Removing a credential from the latest version leaves it in earlier commits."
            } else {
                finding.title = "Possible secret in the compiled app"
                finding.bundleString = true
                finding.evidence = "A readable string in the app looks like a credential. The value is hidden."
                finding.reason = "Anyone with a copy of the app could read this value."
                finding.remedy = "Check the source and build settings. Rotate any exposed secret and keep private credentials on the server."
            }
            findings.append(finding)
        }
    }

    private mutating func bundle(_ root: URL) throws {
        let fm = FileManager.default
        var inaccessible = false
        guard let entries = fm.enumerator(at: root, includingPropertiesForKeys: [.isSymbolicLinkKey, .isRegularFileKey],
            errorHandler: { _, _ in inaccessible = true; return true }) else {
            partial = true
            return
        }
        var budget = 256 * 1024 * 1024
        for case let entry as URL in entries {
            let file = entry.standardizedFileURL
            try Task.checkCancellation()
            guard let attrs = try? file.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .linkCountKey])
            else { partial = true; entries.skipDescendants(); continue }
            if attrs.isSymbolicLink == true { entries.skipDescendants(); continue }
            let path = String(file.path.dropFirst(root.path.count + 1))
            guard attrs.isRegularFile == true, path != "Contents/Info.plist" else { continue }
            guard budget > 0, inspected < 20000, findings.count < 500 else { partial = true; break }
            guard attrs.linkCount == 1, file.resolvingSymlinksInPath().path == file.path,
                !Inventory.privatePath(path), !Inventory.sensitive(path),
                let handle = try? FileHandle(forReadingFrom: file) else { partial = true; continue }
            defer { try? handle.close() }
            inspected += 1
            var tail = Data()
            var index = 1
            do {
                while budget > 0, let data = try handle.read(upToCount: min(budget, 512 * 1024)), !data.isEmpty {
                    try Task.checkCancellation()
                    budget -= data.count
                    tail.append(data)
                    // Retain a split string across blocks, with a bound for unbroken binary runs.
                    let end = tail.lastIndex(of: 0).map { $0 + 1 } ?? max(0, tail.count - 1024)
                    let block = tail.prefix(end)
                    let strings = Self.readable(block)
                    inspect(strings, path: path, start: index)
                    index += strings.utf8.count { $0 == 10 }
                    tail = Data(tail.dropFirst(end))
                    if findings.count >= 500 { partial = true; break }
                }
                if !tail.isEmpty { inspect(Self.readable(tail), path: path, start: index) }
                if budget == 0 { partial = true }
            } catch is CancellationError { throw CancellationError() }
            catch { partial = true }
        }
        if inaccessible { partial = true }
    }

    private static func readable(_ bytes: Data) -> String {
        var text = [UInt8]()
        var run = [UInt8]()
        for byte in bytes {
            if (32...126).contains(byte) || byte == 9 { run.append(byte) }
            else {
                if run.count >= 4 { text += run; text.append(10) }
                run.removeAll(keepingCapacity: true)
            }
        }
        if run.count >= 4 { text += run; text.append(10) }
        return String(decoding: text, as: UTF8.self)
    }

    private mutating func commits(_ root: URL) throws {
        history = true
        let git = root.appendingPathComponent(".git")
        guard git.resolvingSymlinksInPath().path == git.path,
            FileManager.default.fileExists(atPath: git.path) else { partial = true; return }
        shallow = FileManager.default.fileExists(atPath: git.appendingPathComponent("shallow").path)
        partial = shallow
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.currentDirectoryURL = root
        process.environment = ["PATH": "/usr/bin:/bin", "GIT_CONFIG_GLOBAL": "/dev/null",
            "GIT_CONFIG_NOSYSTEM": "1", "GIT_ALLOW_PROTOCOL": "", "GIT_NO_LAZY_FETCH": "1",
            "GIT_TERMINAL_PROMPT": "0", "GIT_NO_REPLACE_OBJECTS": "1", "LC_ALL": "C"]
        process.arguments = ["--no-pager", "-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false",
            "-c", "core.quotePath=false", "log", "--all", "--root", "--diff-merges=first-parent",
            "--no-show-signature", "--no-ext-diff", "--no-textconv", "--no-color", "--no-renames", "--format=REV%H",
            "--src-prefix=a/", "--dst-prefix=b/", "-U0", "-p", "--"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch { partial = true; return }
        let reader = pipe.fileHandleForReading
        defer {
            try? reader.close()
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
        }
        let watchdog = DispatchWorkItem {
            if process.isRunning { process.terminate() }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 120, execute: watchdog)
        defer { watchdog.cancel() }
        var patch = Patch()
        var pending = Data()
        var budget = 128 * 1024 * 1024
        while true {
            try Task.checkCancellation()
            let data = reader.availableData
            if data.isEmpty { break }
            budget -= data.count
            if budget < 0 || findings.count >= 500 {
                patch.flush(into: &self)
                partial = true
                return
            }
            var start = data.startIndex
            for i in data.indices where data[i] == 10 {
                pending.append(data[start..<i])
                if pending.count <= 1_000_000 {
                    patch.consume(String(decoding: pending, as: UTF8.self), into: &self)
                } else { partial = true; return }
                pending.removeAll(keepingCapacity: true)
                start = i + 1
            }
            pending.append(data[start...])
            if pending.count > 1_000_000 { partial = true; return }
        }
        patch.flush(into: &self)
        process.waitUntilExit()
        if process.terminationReason != .exit || process.terminationStatus != 0 { partial = true }
    }

    private struct Patch {
        var commit = ""
        var path = ""
        var line = 0
        var additions = ""

        mutating func flush(into result: inout SecretReview) {
            guard !additions.isEmpty else { return }
            result.inspect(additions, path: path, start: line, commit: commit)
            additions = ""
        }

        mutating func consume(_ row: String, into result: inout SecretReview) {
            if line > 0, row.hasPrefix("+") {
                if !path.isEmpty && !commit.isEmpty {
                    additions += row.dropFirst() + "\n"
                    if additions.utf8.count > 512_000 {
                        let count = additions.utf8.count { $0 == 10 }
                        flush(into: &result)
                        line += count
                    }
                }
                return
            }
            if row.hasPrefix("-") || row.hasPrefix("\\") { return }
            flush(into: &result)
            line = 0
            if row.hasPrefix("REV") {
                commit = String(row.dropFirst(3))
                path = ""
                result.inspected += 1
            } else if row.hasPrefix("diff --git ") {
                path = ""
            } else if row.hasPrefix("+++ b/") {
                let name = String(row.dropFirst(6)).trimmingCharacters(in: .newlines.union(.init(charactersIn: "\t")))
                path = Inventory.privatePath(name) || Inventory.sensitive(name) ? "[private path]" : name
            } else if row.hasPrefix("@@ "), let plus = row.firstIndex(of: "+") {
                if row[plus...].prefix(while: { $0 != " " }).hasSuffix(",0") { return }
                line = Int(row[row.index(after: plus)...].prefix(while: \.isNumber)) ?? 0
                if path.isEmpty || line == 0 { result.partial = true }
            }
        }
    }
}
