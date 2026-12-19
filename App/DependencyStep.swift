import SwiftUI

struct DependencyStep: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduced
    let preview: ReviewPreview
    let projects: [Project]
    let hidden: [UUID: Set<String>]
    let selected: [String: String]
    let inspect: (Skill) -> Void
    let choose: (Skill, Bool) -> Void
    let retry: () -> Void
    @State private var publisher: SkillSource?
    @State private var request: UUID?
    @State private var priorities = [Technology]()
    @State private var rankingFailed = false
    @State private var details = false
    @State private var more = false
    @State private var confirmAI = false

    var body: some View {
        let plan = SkillPlan(evidence: preview.evidence, hidden: hidden, skills: store.skills)
        let choices = plan.priorityChoices
        WorkspaceScroll {
            VStack(alignment: .leading, spacing: 14) {
                summary(plan)
                if !preview.failed.isEmpty {
                    Label(
                        "Couldn’t read " + preview.failed.joined(separator: ", ")
                            + ". Check access and retry, or change the selection.",
                        systemImage: "exclamationmark.triangle"
                    )
                    .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                if !preview.limited.isEmpty || plan.incomplete > 0 {
                    Label(
                        "Partial inventory. Some files or declarations could not be read. Connect the source folder for better coverage.",
                        systemImage: "info.circle"
                    )
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                if !preview.hashes.isEmpty {
                    suggested(plan)
                    if !plan.catalog.isEmpty {
                        Text("Available in the catalog").font(.headline)
                        ForEach(plan.catalog) { source in
                            HStack {
                                Text(source.title)
                                Text(source.publisher).foregroundStyle(.secondary)
                                Spacer()
                                Button("Preview") { publisher = source }
                            }
                        }
                    }
                    if !plan.gaps.isEmpty {
                        Text(
                            "Specialist coverage is missing for " + plan.gaps.map(\.rawValue).joined(separator: ", ")
                                + (projects.count > 1 ? " in at least one project." : ".")
                                + " General checks still apply."
                        ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        Button("Attach skill…", systemImage: "paperclip") { store.attach() }.buttonStyle(.link)
                        Spacer()
                        if store.discoveringSkills {
                            ProgressView().controlSize(.small)
                            Text("Checking local skills…").foregroundStyle(.secondary)
                        }
                    }
                }
            }.padding(.trailing, 16)
        }
        .sheet(item: $publisher) { source in
            RevisionInspector(source: source).environment(store).presentationBackground { SheetAtmosphere() }
        }
        .alert("Prioritize with Codex?", isPresented: $confirmAI) {
            Button("Cancel", role: .cancel) {}
            Button("Prioritize") { request = UUID() }
        } message: {
            Text(
                "Only these technology names will be sent to Codex. Your source and skill instructions stay on this Mac.\n\n"
                    + choices.map(\.rawValue).joined(separator: ", "))
        }
        .onChange(of: choices) { resetRanking() }
        .task(id: request) {
            guard let token = request else { return }
            do {
                let ranked = try await Codex.prioritized(choices)
                guard !Task.isCancelled, request == token else { return }
                priorities = ranked
                rankingFailed = false
            } catch {
                guard !Task.isCancelled, request == token else { return }
                rankingFailed = true
            }
            request = nil
        }
        .animation(reduced ? nil : .smooth(duration: 0.22), value: priorities)
    }

    private func resetRanking() {
        priorities = []
        request = nil
        rankingFailed = false
    }

    private func summary(_ plan: SkillPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                SymbolBadge(symbol: "shippingbox", tint: .mint)
                VStack(alignment: .leading, spacing: 3) {
                    Text(
                        plan.packages.isEmpty
                            ? "No direct packages identified"
                            : "\(plan.packages.count) direct \(plan.packages.count == 1 ? "dependency" : "dependencies")"
                    ).font(.headline)
                    Text(
                        plan.detected.isEmpty
                            ? "No supported technology detected"
                            : plan.detected.map(\.rawValue).sorted().joined(separator: " · ")
                    ).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                Button("Check again", systemImage: "arrow.clockwise", action: retry).buttonStyle(.glass)
            }
            DisclosureGroup("See evidence by project", isExpanded: $details) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(projects) { project in
                        if let evidence = preview.evidence[project.id] {
                            let excluded = hidden[project.id] ?? []
                            let techs = evidence.matching(excluding: excluded)
                            Text(project.name).fontWeight(.semibold)
                            ForEach(Technology.allCases.filter(techs.contains), id: \.self) { tech in
                                let path = evidence.paths[tech]?.subtracting(excluded).min() ?? ""
                                Text(tech.rawValue + " · " + path).lineLimit(2).truncationMode(.middle)
                            }
                            ForEach(evidence.manifests.filter { !excluded.contains($0.path) }, id: \.path) { file in
                                let names = file.packages.sorted()
                                Text(
                                    file.path + " · " + names.prefix(25).joined(separator: ", ")
                                        + (names.count > 25 ? " and \(names.count-25) more" : "")
                                )
                                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    Text(
                        "Based on eligible manifests, imports and configuration. Private and local-only files are excluded. This step doesn’t check advisory databases."
                    ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }.font(.callout).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
            }.font(.callout)
        }.panel(14)
    }

    @ViewBuilder private func suggested(_ plan: SkillPlan) -> some View {
        let ordered = plan.matches.sorted { rank($0) < rank($1) }
        let ready = ordered.filter { $0.builtIn && $0.blockedReason == nil }
        if ordered.isEmpty {
            if !store.discoveringSkills {
                Label("Start with general checks", systemImage: "checkmark.shield").font(.headline)
                Text(
                    "Security and Code Quality are available without specialist skills. You can also attach your own instructions."
                ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Matching skills").font(.headline)
                    Spacer()
                    if plan.priorityChoices.count > 1 {
                        if request != nil {
                            ProgressView().controlSize(.small)
                            Button("Cancel ranking") { resetRanking() }
                        } else if priorities.isEmpty {
                            Button(rankingFailed ? "Retry Codex" : "Prioritize with Codex") { confirmAI = true }
                                .buttonStyle(.link)
                        } else {
                            Button("Clear priorities") { resetRanking() }.buttonStyle(.link)
                        }
                    }
                }
                if rankingFailed {
                    Text("Codex is unavailable. You can still choose from local matches.").foregroundStyle(.orange)
                }
                Text("Selecting a skill enables Codex for the review. Check files and permissions next.")
                    .foregroundStyle(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                ForEach(Array(ordered.prefix(more ? ordered.count : 4))) { skill in
                    matchRow(skill, plan: plan)
                }
            }.collectionSurface()
            if ordered.count > 4 || ready.count > 1 {
                HStack {
                    if ordered.count > 4 {
                        Button(more ? "Show fewer" : "Show all \(ordered.count) matches") { more.toggle() }
                    }
                    Spacer()
                    if ready.count > 1 {
                        let all = ready.allSatisfy { selected[$0.id] == $0.version }
                        Button(all ? "Clear built-in matches" : "Select \(ready.count) built-in matches") {
                            for skill in ready { choose(skill, !all) }
                        }
                    }
                }.buttonStyle(.link)
            }
        }
    }

    private func rank(_ skill: Skill) -> Int {
        if skill.blockedReason != nil { return 100 }
        if let tech = skill.technology, let index = priorities.firstIndex(of: tech) { return index }
        if skill.requiredPackage != nil { return 4 }
        return skill.builtIn ? 5 : 10
    }
    private func matchRow(_ skill: Skill, plan: SkillPlan) -> some View {
        let origin =
            skill.builtIn
            ? "Built in"
            : skill.id.hasPrefix("catalog:") ? skill.summary : skill.projectID != nil ? "Project skill" : "Local skill"
        let owners = plan.scopes.filter { id, scope in scope.supports(skill, project: id) }
        let label = skill.requiredPackage ?? skill.area.rawValue
        return HStack(spacing: 10) {
            Toggle(skill.title, isOn: Binding(get: { selected[skill.id] == skill.version }, set: { choose(skill, $0) }))
                .labelsHidden().disabled(skill.blockedReason != nil)
            VStack(alignment: .leading, spacing: 3) {
                Text(skill.title).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                Text(
                    origin + " · " + label
                        + (projects.count > 1 ? " · \(owners.count) of \(projects.count) projects" : "")
                ).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if skill.blockedReason != nil {
                Text("Blocked").foregroundStyle(.orange)
            } else if let tech = skill.technology, let index = priorities.firstIndex(of: tech) {
                Text("Codex · #\(index+1)").font(.caption.bold()).foregroundStyle(.tint)
            }
            Button("Inspect") { inspect(skill) }.buttonStyle(.link)
        }.padding(.horizontal, 13).padding(.vertical, 9)
    }
}
