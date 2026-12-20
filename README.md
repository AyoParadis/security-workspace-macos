<div align="center">
  <img src="docs/images/icon.png" width="92" alt="">
  <h1>Security Workspace</h1>
  <p><strong>Security Workspace checks your code for security problems and shows you how to fix them.</strong></p>
  <p>
    <img alt="macOS 26 or later" src="https://img.shields.io/badge/macOS-26%2B-202434?logo=apple&amp;logoColor=white">
    <img alt="Apple silicon" src="https://img.shields.io/badge/Apple_silicon-arm64-6755CF">
    <img alt="Built with Swift" src="https://img.shields.io/badge/Swift-SwiftUI-EC572D?logo=swift&amp;logoColor=white">
    <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-147A66"></a>
  </p>
  <p>
    <a href="#install-with-codex-or-claude-code"><strong>Copy install prompt</strong></a> ·
    <a href="#screenshots">Screenshots</a> ·
    <a href="#private-history">Privacy</a> ·
    <a href="#what-could-be-next">Contribute</a>
  </p>
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/live.jpg">
    <img src="docs/images/tour.gif" width="880" alt="The demo shows how to stop an app from saving email addresses in its logs when people sign in.">
  </picture>
  <p>Choose a project on your Mac to see which files need attention and what to fix first. After you make changes, run the checks again to see if the problem is gone.</p>
</div>

## Install with Codex or Claude Code

Copy this prompt into your agent on an Apple silicon Mac running macOS 26 or later. You’ll need Xcode and a signing team with keychain access.

```text
Install Security Workspace from https://github.com/AyoParadis/security-workspace-macos
and configure it for this Mac. Read the README and inspect the build scripts first.
Follow “Agent installation” through launch and demo verification. Use my own Xcode
signing team. Ask before changing my Apple account, registering an app ID, replacing
an installation or enabling a hosted service. Never ask me to paste secrets.
Keep reviews local. Tell me where the app is, what passed and what still needs me.
```

## Update Security Workspace

Starting with 1.3.0, the app checks [GitHub Releases](https://github.com/AyoParadis/security-workspace-macos/releases) at launch and weekly while open. The check sends no project files, review history or account credentials. Turn it off in **Settings → Software update** or choose **Check for updates** at any time.

When a newer version appears, click the update button in the toolbar. Choose **View on GitHub** to read the release notes or **Copy update prompt** to rebuild with Codex or Claude Code. The app never replaces itself. On earlier versions, use the install prompt above and ask your agent to keep your current signing team, bundle ID and review history.

## Screenshots

Start with a local folder, a file or a repository. The built-in checks run offline. Before connecting your code, choose **Overview → Try sample project**. Scan a tiny Python file for a fake API key, preview the fix, apply it and recheck the file. The sample uses the local secret scanner and a built-in edit. It runs in memory and leaves no review history.

| Overview | Connect a project |
| --- | --- |
| [![Code review overview with the Connect button](docs/images/live.jpg)](docs/images/live.jpg) | [![Project picker with local files, GitHub and Git URL options](docs/images/picker.jpg)](docs/images/picker.jpg) |

### Inside the sample review

| Choose what Codex can see | Trace the finding to a line of code |
| --- | --- |
| [![Local checks and optional Codex file preview](docs/images/privacy.jpg)](docs/images/privacy.jpg) | [![Email logging in auth/events.ts at line 18](docs/images/evidence.jpg)](docs/images/evidence.jpg) |
| **Give an agent a specific task** | **Review the proposed change** |
| [![Claude Code selected for the sample privacy fix](docs/images/agent.jpg)](docs/images/agent.jpg) | [![Diff replacing the email address with the sign-in event](docs/images/diff.jpg)](docs/images/diff.jpg) |

Interactive agents have their own permissions. The file choices you make for automated reviews don’t restrict an agent session.

## Review a project

- **Security** covers defensive settings, permission hygiene and existing dependency audit reports. Connect source code for a full review. For compiled Mac apps, the review covers metadata and readable strings.
- **Code Quality** checks logic, reliability, performance and bandwidth.
- **Taste** covers readability and interface polish. Choose it separately when applying fixes.

### Check for hardcoded secrets

Choose **Security** to check your app’s source code or a connected GitHub repository for passwords, API keys, access tokens and private keys. The check runs on your Mac. It also reads GitHub Actions workflows and common configuration files such as `.env` and `Info.plist`.

If a line looks like it contains a secret, the report shows the file and line number and hides the value. The app excludes the entire file from automated Codex review and fixes. Check the line yourself. If you committed or shared a real credential, revoke or rotate it and remove it from the code.

**Git history.** Connect the repository root and choose **Security**. The app checks lines added in earlier commits, even if someone later removed the line or deleted the file. Open a finding to see the commit ID, file and line. Deleting a secret from the latest version doesn’t make it safe to use again.

New repository connections download branch history. If you connected a repository with an earlier version, choose **Projects → Update local copy from main** on a clean managed checkout of `main`, or connect a full local clone. Refreshing updates the working copy too. A shallow clone contains only part of the history.

**Compiled Mac apps.** Select the `.app` in the project picker. Security Workspace checks the main property list and looks for readable strings in executables, frameworks and resources without opening the app. A string number identifies a match in the scan, not a source line. Connect the source folder to investigate further.

**Coverage.** Check **Activity and coverage** for scan limits. These checks can miss secrets or flag sample values. They run locally and don’t test credentials against providers.

- Source checks skip most hidden folders, generated dependencies, unsupported binaries and files over 500 KB. Files above 90 KB receive local checks only.
- Git checks cover text patches reachable from local refs, including downloaded remote branches. They don’t search commit messages, unreachable commits, binary patches, GitHub’s stored secrets or build logs. The scan stops at 128 MiB of patch output or two minutes.
- Bundle checks read up to 256 MiB across 20,000 files. They skip symbolic links and don’t unpack archives, decrypt data or reconstruct strings assembled at runtime. Only readable ASCII strings are checked in binaries.
- Each scan reports up to 500 matches. History and bundle contents stay out of automated Codex reviews and fixes.

### Choose what to share

**Dependency check** runs on this Mac when you choose projects for a review. Expand **See evidence by project** to check which files led to each suggestion. The app reads direct dependencies from `package.json`, `requirements.txt`, `requirements-dev.txt`, `composer.json` and literal Swift package URLs or paths in `Package.swift`. It also recognizes common imports and configuration files. It skips private and local-only files. This step matches skills without running builds, installing packages or querying advisory databases.

Inspect a matching skill before selecting it. To suggest a custom skill for a specific dependency, add a line such as `package: '@example/widget'` to the front matter of its `SKILL.md`. A project skill applies only to its own project. In a batch, selecting skills enables Codex only for projects that match your selections. You can include the other projects in **Review options**. Files under `skills/` named `SKILL.md` are sent only as selected instructions. With two or more supported technologies that have matching skills, **Prioritize with Codex** can rank up to three. The confirmation shows which technology names will leave your Mac. This step sends no source, file paths or skill instructions.

New projects start with local checks. Turn on **Include Codex review** and expand **Eligible for Codex** to inspect the paths. Uncheck any files you want to keep local during automated reviews and fixes. The app remembers these choices by project and path. Renamed files count as new paths. If the file list or contents change after the preview, the review stops so you can check the list again. Starting a Codex review sends eligible source text and selected skill instructions to your signed-in Codex service. Secret detection is best effort. Turn off Codex to run local checks without sharing source text. Review attached instructions before selecting them. Automated review does not run skill scripts.

## Make changes

For a Codex fix, the app sends the full text of each affected eligible file, its relative path, the selected finding titles and their suggested fixes. Files flagged for likely credentials stay out of automated fixes.

Use **Verification** to approve a project command such as `swift test` or `node check.mjs`. Checks run with your account permissions in a temporary copy of eligible files. Only approve trusted commands. Verification commands can read local files. Approval expires when eligible project files or the command path change. If a check needs dependencies or files missing from the copy, the app holds the proposal for review. Automatic edits require a writable project on main or a writable folder outside Git. Review **View diff** to inspect or undo applied changes.

**Agent** opens your installed Codex or Claude Code CLI in the selected folder with its own tools, permissions and native session history. Check the directory and CLI permissions before starting. Agents can read and change files outside the automatic fix workflow, including files you kept local in review settings. Review Undo only covers changes applied by Security Workspace.

GitHub projects use the existing GitHub CLI account. Remote checkouts remain under `~/Library/Application Support/Security Workspace/Repositories`. Removing a project leaves the source copy intact. The app does not push changes.

## Private history

Security Workspace saves project details, findings, file hashes and undo copies on this Mac. It has no account or sync service. Local reviews and the demo work offline. To watch the guided tour, open **Settings → Demo mode → Open demo**.

Connecting a repository, checking publisher updates or using a hosted agent can contact external services. Choose **Skills → Catalog → Check sources** to check publishers manually. A Codex review sends the files and instructions you approve. CLI agents and verification commands use their own permissions.

## Cloudflare Security Audit reports

Connect an existing findings.json or final.json file, or choose its folder and start a **Security** review. The built-in reader imports confirmed entries and counts rejected and unverified records separately. Unreadable records or pending validation produce a partial review. The usual file size and privacy filters apply.

The reader uses saved reports from [Cloudflare’s security-audit-skill](https://github.com/cloudflare/security-audit-skill). It runs locally and leaves the reports unchanged. It does not install the upstream agent workflow or independently verify reported issues.

## Agent installation

1. Check `uname -m`, `sw_vers -productVersion`, `xcodebuild -version` and `swift --version`. Use full Xcode 26 or later with Swift 6.2 or newer. Check for Git and Python 3. If anything is missing, explain what the user needs to install.
2. Clone the URL in the prompt into an unused directory and work from its root. If you already have a checkout, inspect its remote and local changes first. Read `script/build_and_run.sh`, `script/build`, `script/signing`, `script/dependencies` and `script/verify`. The build downloads SwiftTerm and verifies its archive digest.
3. Run `swift test` with the optional `WORKSPACE_*_TEST` flags unset. Stop on failure. Check `security find-identity -v -p codesigning` locally. Use the user's Apple Development identity and corresponding team in Xcode Settings → Accounts. Ask which team to use if ambiguous. Let the user handle sign-in and Keychain prompts.
4. In the same shell, replace the placeholder below with the ten-character team ID. Keep signing settings out of Git. The default bundle ID ends in the team ID. For an existing compatible app ID, export `SECURITY_WORKSPACE_ID` as well. Keep both choices consistent for upgrades.

   ```sh
   export SECURITY_WORKSPACE_TEAM="<team ID>"
   ./script/build
   ./script/verify ".build/mac/Build/Products/Release/Security Workspace.app"
   ```

   If Xcode reports a missing profile, ask before letting Xcode register identifiers or update signing assets. With approval, run `./script/build -allowProvisioningUpdates` and repeat verification. If signing still fails, report the missing capability or profile and stop. Keep signing and all entitlements enabled.

5. Confirm the app is closed and the user approves any replacement. Check write access to `/Applications`. Run `./script/build_and_run.sh --install`. It rebuilds, checks the signature and entitlements, installs and launches the app. If an existing copy fails verification, leave it in place.
6. Confirm the running executable is inside `/Applications/Security Workspace.app`. Open **Settings → Demo mode → Open demo** and check that the sample loads. If you lack UI access, tell the user that this check remains. Leave real projects untouched. Codex, Claude Code and GitHub CLI are optional. Use existing sessions only for integrations the user chooses.

## What could be next

Fork the project or open a pull request. These are ideas for contributors.

- **Parallel review.** Let a builder propose a patch while an adversary writes a regression test for the original bug. Give an independent reviewer the diff and test results. Try Codex as builder, Google Gemini as adversary and Claude as reviewer, then swap roles and compare which mistakes each team catches.
- **Independent second opinions.** Run two read-only reviewers in parallel on the same approved files. Show where they disagree and let the user decide. Require separate consent for each provider before sharing code.
- **Better evidence.** Build a set of synthetic projects with known bugs. Compare missed issues, false alarms, cost and time against a single reviewer before making any combination the default.

Run `swift test` and include the result with your change. Use synthetic examples in issues and tests. Keep private reports, keys and signing profiles out of contributions. If you add or remove Swift files, regenerate the checked-in Xcode project with `ruby script/project.rb` using the xcodeproj gem.

## License

[MIT](LICENSE). See [third-party notices](Resources/ThirdParty.txt) for SwiftTerm and its components.
