import SwiftUI
import AppKit
import Engine
import Actions
import Sync

struct TroubleshootingScreen: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var selectedRunID: String?
    @State private var filter: RunFilter = .all
    @State private var checksTick = 0
    @State private var updateCheck: UpdateCheck?

    enum RunFilter: String, CaseIterable { case all = "All", failed = "Failed", passed = "Passed" }

    struct UpdateCheck {
        var total: Int
        var done: Int = 0
        var problems: [RunRecord] = []
        var finished: Bool { done >= total }
    }

    var body: some View {
        Page(eyebrow: "Health and run log", title: "Troubleshooting") {
            Button("Copy diagnostic report") { copyReport() }.buttonStyle(.pb)
            Button("Run all checks") { checksTick += 1; model.permissionsTick += 1; model.syncNow() }.buttonStyle(.pbPrimary)
        } content: {
            checks
            // Check my DAW, for each DAW picked in setup, as in setup's last step.
            ForEach(model.prefs.daws.compactMap(AppNames.bundleID(forName:)).filter { SetupCheck.englishMenus[$0] != nil }, id: \.self) { daw in
                DAWCheckCard(app: daw)
            }
            HStack(alignment: .top, spacing: 16) {
                runList.frame(width: 360)
                VStack(spacing: 16) {
                    if let run = selectedRun { RunDetail(run: run) }
                    updateCard
                    panicCard
                }.frame(maxWidth: .infinity)
            }
        }
        .onAppear {
            if let id = model.pendingRunID {
                selectedRunID = id
                model.pendingRunID = nil
            } else if selectedRunID == nil {
                selectedRunID = (model.runs.first { $0.status == .failed } ?? model.runs.first)?.id
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .runUpdateCheck)) { _ in runUpdateCheck() }
    }

    var selectedRun: RunRecord? { model.runs.first { $0.id == selectedRunID } }

    // MARK: Health

    struct Check: Identifiable { var id: String { name }; var name: String; var status: String; var kind: TagKind; var fix: (() -> Void)?; var fixLabel = "Fix" }

    var healthChecks: [Check] {
        let _ = (checksTick, model.permissionsTick)
        var out: [Check] = []
        let ax = Permission.accessibility.isGranted
        out.append(Check(name: "Accessibility", status: ax ? "OK" : "Not allowed", kind: ax ? .ok : .error, fix: ax ? nil : { Permission.accessibility.request() }))
        out.append(Check(name: "Keyboard triggers", status: model.hotkeysActive ? "OK" : "Off", kind: model.hotkeysActive ? .ok : .error,
                         fix: model.hotkeysActive ? nil : { Permission.inputMonitoring.request(); model.startTriggers() }))
        for daw in model.prefs.daws.isEmpty ? ["Pro Tools"] : model.prefs.daws {
            guard let id = AppNames.bundleID(forName: daw) else { continue }
            let installed = MacActions.installedURL(id) != nil
            let running = MacActions.running(id) != nil
            out.append(Check(name: daw, status: running ? "Detected" : (installed ? "Not open" : "Not installed"), kind: running ? .ok : .plain, fix: nil))
        }
        out.append(Check(name: "Stream Deck", status: model.streamDecks.isEmpty ? "None connected" : "OK", kind: model.streamDecks.isEmpty ? .plain : .ok, fix: nil))
        // A phone that can't find the Mac is often macOS's Local Network permission, which apps can't read.
        let noPhoneYet = model.prefs.surfaceServerOn && model.serverError == nil && model.connectedSurfaces.isEmpty
        out.append(Check(name: "Surface server", status: model.prefs.surfaceServerOn ? (model.serverError == nil ? (noPhoneYet ? "On · no phone connected" : "On") : "Error") : "Off",
                         kind: model.serverError != nil ? .error : (model.prefs.surfaceServerOn ? .ok : .plain),
                         fix: noPhoneYet ? { Permission.open(.localNetwork) } : nil, fixLabel: "Local Network"))
        let sync: (String, TagKind) = {
            if !model.conflicts.isEmpty { return (SyncStatus.conflict(model.conflicts.count).label, .accent) }
            switch model.syncStatus {
            case .synced: return ("OK", .ok)
            case .error: return ("Error", .error)
            default: return (model.syncStatus.label, .plain)
            }
        }()
        out.append(Check(name: "Sync", status: sync.0, kind: sync.1, fix: model.conflicts.isEmpty ? nil : { model.screen = .sync }))
        let watcher = model.workspace.stateWatcher
        if !watcher.current.isEmpty {
            let paused = watcher.paused
            out.append(Check(name: "Key lights", status: paused.isEmpty ? "OK" : "\(paused.count) can't read the menu", kind: paused.isEmpty ? .ok : .error,
                             fix: paused.isEmpty ? nil : { model.toast = paused.map { "\($0.watch.display): \($0.reason)" }.joined(separator: "\n"); watcher.set(watcher.current) }))
        }
        if !model.library.loadErrors.isEmpty {
            out.append(Check(name: "Library files", status: "\(model.library.loadErrors.count) unreadable", kind: .error, fix: { NSWorkspace.shared.open(model.library.root) }))
        }
        return out
    }

    var checks: some View {
        VStack(alignment: .leading, spacing: 8) {
            checkGrid
            HStack(spacing: 6) {
                Muted("Allowed but still not working after an update?", size: 13)
                Button("Known issues") { model.helpTopic = "known-issues"; model.screen = .help }.buttonStyle(.pbSmall)
            }
        }
    }

    var checkGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 10)], spacing: 10) {
            ForEach(healthChecks) { c in
                HStack {
                    Text(c.name).font(p.ui(14)).foregroundStyle(p.text)
                    Spacer()
                    if let fix = c.fix { Button(c.fixLabel) { fix() }.buttonStyle(.pbSmall) }
                    Tag(c.status, c.kind)
                }
                .padding(12).background(p.surface, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.border))
            }
        }
    }

    // MARK: Runs

    var runList: some View {
        let runs = model.runs.filter { r in
            switch filter {
            case .all: return true
            case .failed: return r.status == .failed || r.status == .passedWithErrors
            case .passed: return r.status == .passed
            }
        }.prefix(100)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                SectionTitle("Recent runs")
                Spacer()
                Picker("Filter", selection: $filter) { ForEach(RunFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    .labelsHidden().frame(width: 100)
            }.padding(.bottom, 8)
            if runs.isEmpty { Row { Muted("No runs yet.") } }
            ForEach(Array(runs)) { r in
                Button { selectedRunID = r.id } label: {
                    Row(selected: selectedRunID == r.id) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.commandName).font(p.ui(14, .semibold)).foregroundStyle(p.text)
                            Muted("\(r.headline) · \(r.startedAt.formatted(.relative(presentation: .named)))", size: 12)
                        }
                        Spacer()
                        Tag(statusText(r.status, dry: r.dryRun), statusKind(r.status))
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }

    // MARK: Update check

    var updateCard: some View {
        Card {
            SectionTitle("Updated your DAW?")
            Muted("Test every command in dry mode and get a list of the ones that need attention.", size: 13)
            if let u = updateCheck {
                if !u.finished {
                    ProgressView(value: Double(u.done), total: Double(max(u.total, 1)))
                    Muted("Checked \(u.done) of \(u.total)", size: 13)
                } else if u.problems.isEmpty {
                    Text("All \(u.total) commands look fine.").font(p.ui(14)).foregroundStyle(p.ok)
                } else {
                    Text("\(u.problems.count) of \(u.total) need attention").font(p.ui(14, .semibold)).foregroundStyle(p.error)
                    ForEach(u.problems) { r in
                        Button { selectedRunID = r.id } label: {
                            HStack {
                                Text(r.commandName).font(p.ui(13)).foregroundStyle(p.text)
                                Spacer()
                                Text(r.failure?.message ?? r.headline).font(p.ui(12)).foregroundStyle(p.muted).lineLimit(1)
                            }
                        }.buttonStyle(.plain)
                    }
                }
            }
            Button("Run update check") { runUpdateCheck() }.buttonStyle(.pbPrimary).disabled(updateCheck.map { !$0.finished } ?? false)
        }
    }

    func runUpdateCheck() {
        let commands = model.library.sortedCommands
        updateCheck = UpdateCheck(total: commands.count)
        let engine = model.engine
        Task {
            for c in commands {
                let r = await Task.detached { await engine.run(c, options: RunOptions(dryRun: true, trigger: "Update check", reviewed: true)) }.value
                updateCheck?.done += 1
                if r.status == .failed || r.status == .passedWithErrors { updateCheck?.problems.append(r) }
            }
        }
    }

    var panicCard: some View {
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    SectionTitle("Panic key")
                    Muted("\(KeyChord(parsing: model.prefs.panicKey)?.display ?? model.prefs.panicKey) stops every running command and releases held keys.", size: 13)
                }
                Spacer()
                Button("Stop everything") { model.panic() }.buttonStyle(.pb)
                Button("Panic key settings") { model.screen = .settings }.buttonStyle(.pbSmall)
            }
        }
    }

    // MARK: Report

    func copyReport() {
        var lines: [String] = []
        lines.append("\(AppInfo.displayName) \(AppInfo.version)")
        lines.append("macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        lines.append("Design: \(model.prefs.design.rawValue), theme: \(model.prefs.themeID)")
        lines.append("")
        lines.append("Health")
        for c in healthChecks { lines.append("  \(c.name): \(c.status)") }
        lines.append("")
        lines.append("Library: \(model.library.commands.count) commands, \(model.library.decks.count) decks, \(model.library.packs.count) packs, \(model.library.triggers.count) triggers")
        for e in model.library.loadErrors { lines.append("  Unreadable: \(e.url.lastPathComponent): \(e.message)") }
        for daw in model.prefs.daws {
            if let id = AppNames.bundleID(forName: daw), let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id),
               let v = Bundle(url: url)?.infoDictionary?["CFBundleShortVersionString"] as? String { lines.append("\(daw) \(v)") }
        }
        lines.append("")
        lines.append("Recent failures")
        for r in model.runs.filter({ $0.status == .failed }).prefix(10) {
            lines.append("  \(r.startedAt.formatted()) \(r.commandName): \(r.headline). \(r.failure?.message ?? "")")
        }
        lines.append("")
        lines.append("No command contents, names of people or file paths beyond the above are included.")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
        model.toast = "Diagnostic report copied"
    }
}

/// "New vocal track stopped at step 4": what it was doing, the steps, likely causes and what to do next.
struct RunDetail: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.openWindow) var openWindow
    let run: RunRecord

    var body: some View {
        Card(highlight: run.status == .failed ? p.error : nil) {
            HStack {
                Text("\(run.commandName) \(run.headline.prefix(1).lowercased() + run.headline.dropFirst())").font(p.ui(16, .semibold)).foregroundStyle(p.text)
                Spacer()
                Tag(statusText(run.status, dry: run.dryRun), statusKind(run.status))
            }
            if let f = run.failure { Text(f.message).font(p.ui(14)).foregroundStyle(p.text) }
            Muted([run.trigger.map { "From \($0)" }, "\(run.durationMs) ms", run.startedAt.formatted(date: .abbreviated, time: .standard)].compactMap { $0 }.joined(separator: " · "), size: 12)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(run.steps) { s in
                    HStack(alignment: .top, spacing: 8) {
                        Text(s.index).font(p.mono(12)).foregroundStyle(p.muted).frame(width: 34, alignment: .trailing)
                        Text(s.summary).font(p.ui(13)).foregroundStyle(s.status == .failed ? p.error : p.text)
                        Spacer()
                        if s.attempts > 1 { Text("×\(s.attempts)").font(p.mono(11)).foregroundStyle(p.muted) }
                        Text(statusText(s.status)).font(p.mono(11)).foregroundStyle(s.status == .failed ? p.error : (s.status == .passed ? p.ok : p.muted))
                    }
                }
            }
            if let f = run.failure, !f.suggestion.isEmpty {
                FieldLabel("Likely causes")
                Muted(f.suggestion, size: 13)
            }
            if let f = run.failure, let wanted = f.wanted, let near = f.nearby, !near.isEmpty {
                fixThisStep(f, wanted: wanted, near: near)
            }
            ForEach(run.messages, id: \.self) { m in Text(m).font(p.mono(12)).foregroundStyle(p.muted) }
            HStack {
                if model.library.command(run.commandID) != nil {
                    Button(run.failure?.topLevelStep == nil ? "Open command" : "Open the step") { open() }.buttonStyle(.pb)
                    Button("UI inspector") { openWindow(id: "inspector") }.buttonStyle(.pb)
                    Button("Step through") { open(stepThrough: true) }.buttonStyle(.pb)
                    Button("Run again") { model.run(run.commandID, trigger: "Troubleshooting") }.buttonStyle(.pbPrimary)
                }
                Menu("Copy report") {
                    Button("Copy report") { copyReport(withCommand: false) }
                    Button("Copy report with the command's steps") { copyReport(withCommand: true) }
                }.menuStyle(.borderlessButton).fixedSize()
                    .help("Copies this run as text to paste into a bug report or a forum post. Steps can contain paths and names, so they're only included if you choose.")
                if let shot = run.steps.compactMap(\.screenshot).last {
                    Button("See screenshot") { NSWorkspace.shared.open(URL(fileURLWithPath: shot)) }.buttonStyle(.pb)
                }
            }
        }
    }

    /// "Fix this step": the controls in the window closest to the one the step wanted, each with Use this one, which
    /// points the step at it and runs the command again from that step.
    @ViewBuilder func fixThisStep(_ f: RunRecord.Failure, wanted: Target, near: [Target]) -> some View {
        let item = model.library.commands[CommandRef(run.commandID).commandID]
        let editable = item.map { canEdit($0.layer) } ?? false
        let fixable = item.map { i in near.contains { StepRepair.apply(StepRepair.retarget(wanted, to: $0), replacing: wanted, at: f.stepIndex, in: i.value) != nil } } ?? false
        FieldLabel("Fix this step")
        Muted("\(StepRepair.describe(wanted).prefix(1).uppercased() + StepRepair.describe(wanted).dropFirst()) isn't in the window. These are:", size: 13)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(near.enumerated()), id: \.offset) { _, control in
                HStack(spacing: 8) {
                    Image(systemName: "cursorarrow.click").foregroundStyle(p.muted).accessibilityHidden(true)
                    Text(StepRepair.describe(control)).font(p.ui(13)).foregroundStyle(p.text)
                    if let id = control.identifier, control.label == nil { Text(id).font(p.mono(11)).foregroundStyle(p.muted) }
                    Spacer()
                    if editable && fixable {
                        Button("Use this one") { use(control, instead: wanted, failure: f) }.buttonStyle(.pb)
                            .help("Points step \(f.stepIndex) at \(StepRepair.describe(control)) and runs the command again from that step.")
                            .accessibilityLabel("Use \(StepRepair.describe(control)) for step \(f.stepIndex)")
                    }
                }
            }
        }
        if item != nil && !editable {
            Muted("This command comes from a pack or your team, so it can't be changed here. Duplicate it in the Library to fix the step in your own copy.", size: 12)
        } else if let item, !fixable {
            if case .script = item.value.kind {
                Muted("This command is a script, so change the name in its code: open the command and search for \"\(wanted.label ?? wanted.identifier ?? "")\".", size: 12)
            } else {
                Muted("The step is inside a repeated or shared part of the command, so open it to choose which one to change.", size: 12)
            }
        }
    }

    func canEdit(_ layer: Layer) -> Bool {
        if case .pack = layer { return false }
        if case .team = layer, let team = model.library.teams.first, team.role == .member { return false }
        return true
    }

    func use(_ control: Target, instead wanted: Target, failure f: RunRecord.Failure) {
        guard let item = model.library.commands[CommandRef(run.commandID).commandID] else { return }
        let replacement = StepRepair.retarget(wanted, to: control)
        // Unsaved edits in the editor would be lost by saving over them, so those come first.
        guard model.drafts[item.value.id] == nil else {
            model.toast = "\(item.value.name) has unsaved changes in the editor. Save or discard them first."
            return
        }
        guard let fixed = StepRepair.apply(replacement, replacing: wanted, at: f.stepIndex, in: item.value) else { return }
        model.save(fixed, layer: item.layer)
        model.toast = "Step \(f.stepIndex) now uses \(StepRepair.describe(control)). Running again from there."
        model.run(fixed.id, trigger: "Troubleshooting", from: (f.topLevelStep ?? 0) + 1)
    }

    func copyReport(withCommand: Bool) {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let text = RunReport.markdown(run, appVersion: run.app.flatMap { model.host.appVersion($0) },
                                      macOS: "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)",
                                      command: model.library.command(run.commandID), includeCommand: withCommand)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        model.toast = "Report copied."
    }

    func open(stepThrough: Bool = false) {
        model.selectedCommandID = run.commandID
        model.screen = .library
        if let i = run.failure?.topLevelStep { model.pendingStepFocus = (run.commandID, i) }
        if stepThrough { model.pendingStepThrough = run.commandID }
    }
}
