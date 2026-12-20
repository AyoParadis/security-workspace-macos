import Foundation

enum Tools {
    static var searchPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let nvm = home + "/.nvm/versions/node"
        let versions = ((try? FileManager.default.contentsOfDirectory(atPath: nvm)) ?? []).sorted {
            $0.localizedStandardCompare($1) == .orderedDescending
        }
        return
            ([home + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", home + "/.bun/bin", home + "/.cargo/bin"]
            + versions.map { nvm + "/" + $0 + "/bin" } + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).joined(
                separator: ":")
    }
    static func locate(_ tool: String) -> String? {
        guard !tool.contains("/") && !tool.isEmpty else { return nil }
        return searchPath.split(separator: ":").map { "\($0)/\(tool)" }.first {
            FileManager.default.isExecutableFile(atPath: $0)
        }
    }
    static func call(
        _ tool: String, _ args: [String], in dir: URL? = nil, input: Data? = nil, seconds: Double = 60,
        maxBytes: Int = 8_000_000, progress: (@Sendable (String) -> Void)? = nil
    ) async throws -> Data {
        guard let executable = locate(tool) else { throw WorkspaceError("Install \(tool), then try again.") }
        try Task.checkCancellation()
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try WorkspacePaths.privateDirectory(tmp)
        defer { try? fm.removeItem(at: tmp) }
        let output = tmp.appendingPathComponent("output")
        fm.createFile(atPath: output.path, contents: nil, attributes: [.posixPermissions: 0o600])
        let out = try FileHandle(forWritingTo: output)
        defer { try? out.close() }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = args
        proc.currentDirectoryURL = dir ?? tmp
        proc.environment = [
            "PATH": searchPath, "HOME": fm.homeDirectoryForCurrentUser.path, "LANG": "en_US.UTF-8",
            "TMPDIR": fm.temporaryDirectory.path, "GIT_TERMINAL_PROMPT": "0", "GH_PROMPT_DISABLED": "1",
            "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_ALLOW_PROTOCOL": "https",
            "GH_NO_UPDATE_NOTIFIER": "1", "NO_COLOR": "1",
        ]
        let diagnostics = tmp.appendingPathComponent("diagnostics")
        fm.createFile(atPath: diagnostics.path, contents: nil, attributes: [.posixPermissions: 0o600])
        let err = try FileHandle(forWritingTo: diagnostics)
        defer { try? err.close() }
        proc.standardError = err
        proc.standardOutput = out
        if let input {
            let url = tmp.appendingPathComponent("input")
            try input.write(to: url)
            proc.standardInput = try FileHandle(forReadingFrom: url)
        } else {
            proc.standardInput = FileHandle.nullDevice
        }
        try proc.run()
        let start = Date()
        let deadline = start.addingTimeInterval(seconds)
        var connected = false
        var waiting = false
        do {
            while proc.isRunning {
                try await Task.sleep(nanoseconds: 140_000_000)
                let size = (try? out.offset()) ?? 0
                if tool == "codex" && !connected {
                    if size > 0 {
                        connected = true
                        progress?("Codex is reviewing the selected files")
                    } else if Date().timeIntervalSince(start) > 40 {
                        throw WorkspaceError(
                            "Codex couldn’t start a review. Check your connection or open Agent to verify sign-in, then retry."
                        )
                    } else if !waiting && Date().timeIntervalSince(start) > 10 {
                        waiting = true
                        progress?("Still connecting to Codex. Your local findings are ready.")
                    }
                }
                if Date() > deadline || size > maxBytes || (try? err.offset()) ?? 0 > 4_000_000 {
                    throw WorkspaceError("\(tool) reached its time or output limit. Retry with a smaller selection.")
                }
            }
        } catch {
            if proc.isRunning {
                proc.terminate()
                for _ in 0..<10 where proc.isRunning { try? await Task.sleep(nanoseconds: 50_000_000) }
                if proc.isRunning { kill(proc.processIdentifier, SIGKILL) }
            }
            throw error
        }
        guard proc.terminationStatus == 0 else {
            switch tool {
            case "codex":
                throw WorkspaceError(
                    "Codex stopped. Check your connection, usage and sign-in status with codex login status, then retry."
                )
            case "gh":
                throw WorkspaceError(
                    "GitHub could not open this resource. Check your connection and account access with gh auth status."
                )
            case "git":
                throw WorkspaceError(
                    "Git couldn’t read this repository. Check the URL and your access, or connect a local folder.")
            default: throw WorkspaceError("The approved check did not pass. Open the project in Agent to investigate.")
            }
        }
        guard (try out.offset()) <= maxBytes else {
            throw WorkspaceError("This result is too large. Try a smaller project.")
        }
        return try Data(contentsOf: output)
    }
}
struct Repository: Identifiable, Decodable, Hashable {
    let fullName: String
    let archived: Bool
    let defaultBranch: String
    let isPrivate: Bool
    enum CodingKeys: String, CodingKey {
        case fullName = "full_name"
        case archived
        case defaultBranch = "default_branch"
        case isPrivate = "private"
    }
    var id: String { fullName }
}
enum Sources {
    static func repositories() async throws -> [Repository] {
        let result = try await Tools.call(
            "gh", ["api", "--paginate", "--slurp", "user/repos?per_page=100&sort=pushed"], seconds: 120,
            maxBytes: 40_000_000)
        return try JSONDecoder().decode([[Repository]].self, from: result).flatMap { $0 }
    }
    static func local(_ item: URL) throws -> Project {
        let url = item.standardizedFileURL.resolvingSymlinksInPath()
        let value = try url.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
        guard FileManager.default.isReadableFile(atPath: url.path),
            value.isDirectory == true || value.isRegularFile == true
        else {
            throw WorkspaceError("Choose a readable file or folder.")
        }
        let kind: SourceKind =
            value.isDirectory != true
            ? .file
            : url.pathExtension == "app"
                ? .app
                : FileManager.default.fileExists(atPath: url.appendingPathComponent(".git").path) ? .git : .folder
        guard url.path != "/", url.path != FileManager.default.homeDirectoryForCurrentUser.path,
            url.path != WorkspacePaths.home.path, url.path != WorkspacePaths.repos.path,
            !url.path.hasPrefix(WorkspacePaths.home.path + "/") || url.path.hasPrefix(WorkspacePaths.repos.path + "/")
        else {
            throw WorkspaceError(
                "Choose a particular project instead of an entire disk, home folder or review archive.")
        }
        var remote: String?
        if kind == .git,
            let config = try? String(contentsOf: url.appendingPathComponent(".git/config"), encoding: .utf8),
            let origin = config.components(separatedBy: "[remote \"origin\"]").dropFirst().first?.components(
                separatedBy: "["
            ).first,
            let line = origin.components(separatedBy: "\n").first(where: {
                $0.trimmingCharacters(in: .whitespaces).hasPrefix("url =")
            }),
            let address = line.split(separator: "=", maxSplits: 1).last
        {
            remote = try? repositoryLink(String(address))
        }
        return Project(name: url.lastPathComponent, path: url.path, kind: kind, remote: remote)
    }
    static func repositoryLink(_ input: String) throws -> String {
        var address = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if address.hasPrefix("git@github.com:") { address = "https://github.com/" + address.dropFirst(15) }
        if address.hasPrefix("github.com/") { address = "https://" + address }
        guard let url = URL(string: address), url.scheme == "https", let host = url.host?.lowercased(),
            host.contains("."), url.port == nil,
            url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
            host.range(of: #"^[a-z0-9.-]+\.[a-z]{2,}$"#, options: .regularExpression) != nil,
            !host.hasSuffix(".local"), !host.hasSuffix(".internal")
        else {
            throw WorkspaceError("Paste an HTTPS repository link without credentials, or connect the source folder.")
        }
        var parts = url.path.split(separator: "/").map(String.init)
        guard parts.count >= 2,
            parts.allSatisfy({
                $0 != ".." && $0 != "." && $0.range(of: #"^[a-zA-Z0-9_.-]+$"#, options: .regularExpression) != nil
            })
        else {
            throw WorkspaceError("Use the repository URL, such as https://github.com/owner/project.")
        }
        if host == "github.com" {
            parts = Array(parts.prefix(2))
        } else if !url.path.hasSuffix(".git") && !["gitlab.com", "bitbucket.org"].contains(host) {
            throw WorkspaceError("Link the source repository with an HTTPS .git URL, or choose its local checkout.")
        }
        if parts.last!.hasSuffix(".git") { parts[parts.count - 1].removeLast(4) }
        guard !parts.last!.isEmpty else { throw WorkspaceError("This repository link is incomplete.") }
        return "https://\(host)/" + parts.joined(separator: "/")
    }
    static func connect(_ link: String) async throws -> Project {
        let address = try repositoryLink(link)
        let github = address.hasPrefix("https://github.com/")
        let destination = WorkspacePaths.repos.appendingPathComponent(UUID().uuidString)
        try WorkspacePaths.privateDirectory(WorkspacePaths.repos)
        let name = address.split(separator: "/").suffix(2).joined(separator: "/")
        do {
            let opts = [
                "-c", "core.hooksPath=/dev/null", "-c", "http.followRedirects=false", "-c", "submodule.recurse=false",
            ]
            let auth =
                github
                ? [
                    "-c",
                    "credential.https://github.com.helper=!" + (Tools.locate("gh") ?? "gh") + " auth git-credential",
                ] : []
            _ = try await Tools.call(
                "git", opts + auth + ["clone", "--no-tags", "--", address + ".git", destination.path],
                seconds: 300)
            return Project(name: name, path: destination.path, kind: github ? .github : .remote, remote: address)
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }
    static func refreshManaged(_ project: Project) async throws {
        guard project.managed, let remote = project.remote, try repositoryLink(remote) == remote,
            branch(project) == "main"
        else {
            throw WorkspaceError("Open the checkout in Agent to update this branch.")
        }
        let noHooks = [
            "-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false", "-c", "submodule.recurse=false", "-c",
            "http.followRedirects=false",
        ]
        let auth =
            project.kind == .github
            ? ["-c", "credential.https://github.com.helper=!" + (Tools.locate("gh") ?? "gh") + " auth git-credential"]
            : []
        let status = try await Tools.call("git", noHooks + ["status", "--porcelain"], in: project.root)
        guard status.isEmpty else {
            throw WorkspaceError("This checkout has local edits. Inspect them in Agent before updating.")
        }
        let shallow = FileManager.default.fileExists(atPath: project.root.appendingPathComponent(".git/shallow").path)
        _ = try await Tools.call(
            "git",
            noHooks + auth + ["fetch", "--no-tags"] + (shallow ? ["--unshallow"] : [])
                + ["--", remote + ".git", "+refs/heads/*:refs/remotes/origin/*"],
            in: project.root, seconds: 240)
        guard branch(project) == "main",
            try await Tools.call("git", noHooks + ["status", "--porcelain"], in: project.root).isEmpty
        else { throw WorkspaceError("The checkout changed during refresh. Inspect local changes in Agent.") }
        _ = try await Tools.call(
            "git", noHooks + ["merge", "--ff-only", "--no-overwrite-ignore", "refs/remotes/origin/main"], in: project.root)
    }
    static func branch(_ project: Project) -> String? {
        var dir = project.root
        while dir.path != "/" {
            let metadata = dir.appendingPathComponent(".git")
            if FileManager.default.fileExists(atPath: metadata.path) {
                guard let head = try? String(contentsOf: metadata.appendingPathComponent("HEAD"), encoding: .utf8),
                    head.hasPrefix("ref: refs/heads/")
                else { return "detached or linked checkout" }
                return String(head.dropFirst(16)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            dir.deleteLastPathComponent()
        }
        return nil
    }
    static func editBlocker(_ p: Project) -> String? {
        if p.kind == .app { return "Link the app’s source folder to edit it." }
        if !FileManager.default.isWritableFile(atPath: p.path) { return "Connect a writable copy to apply fixes." }
        if let branch = branch(p), branch != "main" {
            return "This checkout is on \(branch). Connect main to apply fixes."
        }
        return nil
    }
}
