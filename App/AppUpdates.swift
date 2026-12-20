import AppKit
import SwiftUI

@MainActor @Observable final class AppUpdates {
    let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
    var automatic = UserDefaults.standard.object(forKey: "checkAppUpdates") as? Bool ?? true {
        didSet { UserDefaults.standard.set(automatic, forKey: "checkAppUpdates") }
    }
    private(set) var release: AppRelease?
    private(set) var checking = false
    private(set) var checked: Date?
    private(set) var failure: String?

    func monitor() async {
        while automatic && !Task.isCancelled {
            await check()
            do {
                try await Task.sleep(for: .seconds(failure == nil ? 7 * 86400 : 3600))
            } catch { return }
        }
    }

    func check() async {
        guard !checking else { return }
        checking = true
        defer { checking = false }
        do {
            let result = try await AppRelease.latest(installed: installed)
            try Task.checkCancellation()
            release = result
            checked = Date()
            failure = nil
        } catch {
            guard !Task.isCancelled else { return }
            switch (error as? URLError)?.code {
            case .notConnectedToInternet, .networkConnectionLost:
                failure = "You’re offline. Reconnect and try again."
            case .resourceUnavailable:
                failure = "GitHub is limiting requests. Try again in an hour."
            default:
                failure = "Couldn’t check GitHub. Try again or visit Releases."
            }
        }
    }
}

struct UpdatePanel: View {
    @Environment(AppUpdates.self) private var updates
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var copied = false
    @State private var copyFailed = false

    var body: some View {
        @Bindable var model = updates
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                SymbolBadge(
                    symbol: updates.release == nil ? "arrow.triangle.2.circlepath" : "arrow.down.circle.fill",
                    tint: .cyan
                ).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(updates.release.map { "Update available · \($0.tag)" } ?? "Software update").font(.headline)
                    HStack(spacing: 6) {
                        Text("Installed \(updates.installed)")
                        if let checked = updates.checked, updates.failure == nil, !updates.checking,
                            updates.release == nil
                        {
                            Label("Up to date", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                                .help("Checked \(checked.formatted())")
                        }
                    }.foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    Task { await updates.check() }
                } label: {
                    ZStack {
                        Text("Check for updates").opacity(updates.checking ? 0 : 1)
                        if updates.checking {
                            HStack {
                                ProgressView().controlSize(.small)
                                Text("Checking…")
                            }
                        }
                    }
                }.buttonStyle(.glass).controlSize(.large).disabled(updates.checking)
            }
            if let message = updates.failure, !updates.checking {
                HStack {
                    Label(message, systemImage: "exclamationmark.circle").foregroundStyle(.secondary)
                    Spacer()
                    Link("Releases", destination: URL(string: AppRelease.repository + "/releases")!)
                }
            }
            if let release = updates.release {
                Text("Paste the prompt into Codex or Claude Code to rebuild with your signing team.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button(
                        copied ? "Prompt copied" : "Copy update prompt",
                        systemImage: copied ? "checkmark" : "doc.on.doc"
                    ) {
                        let board = NSPasteboard.general
                        board.clearContents()
                        copied = board.setString(release.prompt, forType: .string)
                        copyFailed = !copied
                    }.buttonStyle(.glassProminent)
                    Link(destination: release.url) { Label("View on GitHub", systemImage: "arrow.up.right") }
                        .buttonStyle(.glass)
                }.controlSize(.large)
                    .task(id: copied) {
                        guard copied else { return }
                        do {
                            try await Task.sleep(for: .seconds(2))
                            copied = false
                        } catch {}
                    }
                if copyFailed { Text(release.prompt).textSelection(.enabled) }
            }
            Divider()
            Toggle("Check GitHub at launch and weekly while open", isOn: $model.automatic)
                .toggleStyle(.switch).controlSize(.small)
        }
        .panel(14)
        .animation(reduce ? nil : .easeInOut(duration: 0.2), value: updates.release)
        .animation(reduce ? nil : .easeInOut(duration: 0.2), value: updates.failure)
        .animation(reduce ? nil : .easeInOut(duration: 0.18), value: copied)
    }
}
