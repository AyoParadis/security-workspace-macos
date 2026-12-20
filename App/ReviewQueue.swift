import Foundation

extension Store {
    func start(
        _ ids: Set<UUID>, _ modes: [Area], access: ReviewAccess, full: Bool,
        perProject: [UUID: [String: String]], scope: [UUID: [String: String]],
        privateFiles: [UUID: Set<String>] = [:]
    ) {
        guard fixing == nil || !ids.contains(where: { id in review(fixing)?.project == id }) else {
            error = "Wait for the current fix to finish before starting a new review."
            return
        }
        let activeProjects = Set(active.map(\.project))
        let codexProjects = access.projects(for: perProject)
        var results = [Review]()
        for i in library.projects.indices where ids.contains(library.projects[i].id) {
            var p = library.projects[i]
            guard !activeProjects.contains(p.id) else { continue }
            let ai = codexProjects.contains(p.id)
            p.modes = modes
            p.useAI = ai
            if let paths = privateFiles[p.id] { p.localPaths = paths }
            let choices = perProject[p.id] ?? [:]
            if ai {
                if ids.count == 1 { p.approvals = choices } else { p.approvals.merge(choices) { _, new in new } }
            }
            library.projects[i] = p
            var r = Review(project: p.id, name: p.name, modes: modes, ai: ai, full: full)
            r.rulesVersion = Skills.rulesVersion
            r.selected = ai ? choices : [:]
            if ai {
                r.hashes = scope[p.id] ?? [:]
                r.localPaths = p.localPaths
            }
            results.append(r)
        }
        guard !results.isEmpty else {
            error = "These reviews are already in progress. Open Reviews to follow them."
            return
        }
        library.reviews.insert(contentsOf: results, at: 0)
        modal = nil
        focused = results.count == 1 ? results.first?.id : nil
        page = .reviews
        save()
        pump()
    }
    func cancel(_ id: UUID) {
        guard let idx = library.reviews.firstIndex(where: { $0.id == id && $0.status.active }) else { return }
        if let job = jobs[id] {
            job.cancel()
        } else {
            extras[id] = nil
            library.reviews[idx].status = .cancelled
            library.reviews[idx].record("Removed from the queue.")
            save()
        }
    }
    func append(_ skill: Skill, to r: Review) {
        guard let r = review(r.id), r.acceptsSkills else { return }
        guard r.matches(skill), r.modes.contains(skill.area), let current = skills.first(where: { $0.id == skill.id }),
            current.version == skill.version,
            SkillChecks.problem(skill.body) == nil
        else {
            error = "This skill changed or failed the local checks. Inspect it in Skills before trying again."
            return
        }
        extras[r.id, default: []].removeAll { $0.id == skill.id }
        extras[r.id, default: []].append(skill)
        if let i = library.projects.firstIndex(where: { $0.id == r.project }) {
            library.projects[i].approvals[skill.id] = skill.version
        }
        modal = nil
        notify("\(skill.title) added to this review")
    }
    private func pump() {
        for r in library.reviews where r.status == .queued && jobs[r.id] == nil && jobs.count < 2 {
            guard let p = project(r.project) else { continue }
            jobs[r.id] = Task {
                await run(r, p)
                jobs[r.id] = nil
                extras[r.id] = nil
                connectionStatus[r.id] = nil
                save()
                pump()
            }
        }
    }
    private func update(_ r: Review) {
        if let i = library.reviews.firstIndex(where: { $0.id == r.id }) {
            library.reviews[i] = r
            checkpoint()
        }
    }
    private func run(_ initial: Review, _ p: Project) async {
        var r = initial
        r.status = .running
        r.started = Date()
        r.record("Checking files and permissions")
        update(r)
        do {
            let paths = library.attachments
            let scan = Task.detached {
                let inventory = try Inventory.read(p)
                let stack =
                    initial.ai
                    ? StackEvidence(inventory.files).scope(excluding: initial.localPaths ?? [])
                    : DependencyScope(stack: [], packages: [])
                return (inventory, Skills.discover(paths, project: p), stack, inventory.hasConvex)
            }
            let (inventory, discovered, profile, localConvex) = try await withTaskCancellationHandler(
                operation: { try await scan.value }, onCancel: { scan.cancel() })
            try Task.checkCancellation()
            var partial = inventory.limited
            r.skipped = inventory.skipped
            if r.ai { try inventory.validateScope(initial.hashes) }
            r.hashes = inventory.hashes
            r.eligiblePackageSkills = Dictionary(
                uniqueKeysWithValues: discovered.filter {
                    $0.requiredPackage != nil && profile.supports($0, project: p.id)
                }.map { ($0.id, $0.version) })
            r.detectedStack = profile.stack.map(\.rawValue).sorted()
            if let names = r.detectedStack, !names.isEmpty {
                r.record("Detected for Codex · " + names.joined(separator: ", "))
            }
            if inventory.privateItems > 0 {
                r.record(
                    "Privacy filter excluded \(inventory.privateItems) items with sensitive content, private paths or shared file links."
                )
            }
            let last = library.reviews.first {
                $0.project == p.id && $0.status == .completed && $0.modes == r.modes && $0.ai == r.ai
                    && $0.rulesVersion == r.rulesVersion && $0.selected == r.selected
                    && ($0.localPaths ?? []) == (r.localPaths ?? [])
            }
            r.baseline = last != nil
            r.previous = last?.findings.map(\.key) ?? []
            r.full = r.full || last == nil
            let base = r.full ? nil : last
            let changed = await Task.detached { inventory.changed(since: base) }.value
            let files = inventory.files.filter { changed.contains($0.path) }
            if let base {
                r.merge(
                    base.outstanding.filter {
                        $0.commitID == nil && r.hashes[$0.path] != nil && !CloudflareReports.accepts($0.path) && !changed.contains($0.path)
                    }.map {
                        var f = $0
                        f.carried = true
                        return f
                    })
            }
            r.reused = inventory.files.count - files.count
            r.checked = r.reused
            r.stage = 1
            r.record("\(files.count) files to check · \(r.reused) unchanged · \(r.skipped) excluded")
            update(r)
            r.includeCredentials(from: inventory)
            if !inventory.credentialFindings.isEmpty { partial = true }
            let extraCheck = r.modes.contains(.security) && SecretReview.supported(p)
            if extraCheck {
                r.record(p.kind == .app ? "Checking the app for embedded secrets" : "Checking Git history for secrets")
                update(r)
                let job = Task.detached { try SecretReview.scan(p) }
                let result = try await withTaskCancellationHandler(
                    operation: { try await job.value }, onCancel: { job.cancel() })
                try Task.checkCancellation()
                r.merge(result.findings)
                r.secretSummary = result.summary
                r.record(result.summary)
                partial = partial || result.partial || inventory.files.isEmpty
                update(r)
            }
            guard extraCheck || !inventory.files.isEmpty || !r.findings.isEmpty else {
                throw WorkspaceError(
                    "No readable source found. Connect a source folder or a supported text file. Sensitive files stay excluded."
                )
            }
            let reports = inventory.files.filter { CloudflareReports.accepts($0.path) }
            let importing = r.modes.contains(.security) && !reports.isEmpty
            if importing {
                let imported = await Task.detached { CloudflareReports.read(reports) }.value
                r.merge(imported.findings)
                r.reportSummary = imported.message
                r.record(imported.message)
                if imported.invalid > 0 || imported.pending > 0 { partial = true }
                update(r)
            }
            let builtin = Skills.defaults.filter {
                r.modes.contains($0.area) && $0.id != "convex" && ($0.id != "secure-defaults" || r.ai)
            }
            let available = library.catalogSkills + discovered
            let routed = Skills.route(
                r.selected, available: available, areas: Set(r.modes), stack: profile.stack, projectID: p.id,
                packages: profile.packages)
            var selected = available.filter { routed[$0.id] == $0.version && SkillChecks.problem($0.body) == nil }
            if localConvex && r.modes.contains(.quality) { r.record("Local checks · Convex backend") }
            if !selected.isEmpty { r.record("Optional skills · " + selected.map(\.title).joined(separator: ", ")) }
            if selected.count != r.selected.count {
                partial = true
                r.record("Some selected skills no longer match, changed or are unavailable. Review them in Skills.")
            }
            try await checkLocalFiles(files, review: &r)
            r.completedSkills =
                builtin.count
                + (localConvex && r.modes.contains(.quality) && !selected.contains { $0.id == "convex" } ? 1 : 0)
            var criteria = builtin + selected
            var additionalPass = false
            while r.ai {
                let groups = ReviewGroups(files: additionalPass ? inventory.files : files, review: r)
                let chunks = groups.chunks
                if !additionalPass {
                    r.checked += groups.localCount + groups.oversizedCount
                    if groups.localCount > 0 { r.record("Local-only files · \(groups.localCount)") }
                }
                if groups.oversizedCount > 0 {
                    partial = true
                    r.record("Files larger than \(ReviewLimits.sourceBytes / 1000) KB received local checks only.")
                }
                try await checkGroups(chunks, criteria: criteria, additionalPass: additionalPass, review: &r)
                if !chunks.isEmpty { r.completedSkills += selected.count }
                guard let extra = extras.removeValue(forKey: r.id), !extra.isEmpty else { break }
                additionalPass = true
                selected = extra.filter { SkillChecks.problem($0.body) == nil }
                for skill in selected { r.selected[skill.id] = skill.version }
                criteria = selected
                if selected.isEmpty {
                    partial = true
                    break
                }
            }
            try Task.checkCancellation()
            if importing { r.completedSkills += 1 }
            r.stage = 2
            r.record("Combining related findings")
            update(r)
            await Task.yield()
            try Task.checkCancellation()
            r.findings.sort { $0.level.order < $1.level.order }
            r.stage = 3
            r.record("Prioritizing fixes by severity")
            update(r)
            await Task.yield()
            try Task.checkCancellation()
            r.stage = 4
            r.status = partial ? .partial : .completed
            r.record(
                p.kind == .app
                    ? "Limited app review. Connect the source folder for a full review."
                    : partial
                        ? "Some checks were skipped. Open activity for coverage."
                        : "\(r.checked) files covered · \(r.openCount) open findings")
        } catch {
            r.status = Task.isCancelled ? .cancelled : r.checked > 0 || !r.findings.isEmpty ? .partial : .failed
            r.record(
                Task.isCancelled
                    ? "Review cancelled. Earlier findings are still available."
                    : (error as? WorkspaceError)?.message ?? "The review stopped. Check source access and retry.")
        }
        update(r)
    }

    private func checkLocalFiles(_ files: [SourceFile], review r: inout Review) async throws {
        let batchSize = 60
        for start in stride(from: 0, to: files.count, by: batchSize) {
            try Task.checkCancellation()
            let slice = Array(files[start..<min(files.count, start + batchSize)])
            let modes = r.modes
            let findings = await Task.detached { slice.flatMap { Checks.local($0, modes: modes) } }.value
            try Task.checkCancellation()
            r.merge(findings)
            if !r.ai { r.checked += slice.count }
            r.record("Local checks · \(start+slice.count) of \(files.count) files")
            update(r)
        }
    }

    private func checkGroups(_ chunks: [[SourceFile]], criteria: [Skill], additionalPass: Bool, review r: inout Review)
        async throws
    {
        for (n, chunk) in chunks.enumerated() {
            try Task.checkCancellation()
            r.record(
                "Codex · group \(n+1) of \(chunks.count) · \(criteria.map(\.title).joined(separator:", "))")
            update(r)
            let id = r.id
            connectionStatus[id] = "Connecting to Codex…"
            let items = try await Codex.review(chunk, skills: criteria) { [weak self] message in
                Task { @MainActor in
                    guard let self, self.connectionStatus[id] != nil else { return }
                    self.connectionStatus[id] = message
                }
            }
            connectionStatus[id] = nil
            try Task.checkCancellation()
            r.merge(items)
            if !additionalPass { r.checked += chunk.count }
            update(r)
        }
    }
}
