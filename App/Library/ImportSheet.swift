import SwiftUI
import AppKit
import Engine
import Sync
import Themes
import Core

/// Everything opened from Finder or dropped on the app: packs, themes, invites, AppleScripts and command files.
/// Packs are always shown before they're installed, with the permissions their commands use.
struct ImportSheet: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    let url: URL

    enum Kind { case pack, theme, invite, appleScript, soundFlow, command, unknown }

    var kind: Kind {
        switch url.pathExtension.lowercased() {
        case PackIO.fileExtension, "zip": return .pack
        case TeamInvite.fileExtension: return .invite
        case "applescript", "scpt": return .appleScript
        case "js":
            // A SoundFlow script has no SonicFlow header. Bring it across instead of failing to load it.
            if let text = try? String(contentsOf: url, encoding: .utf8),
               !text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(CommandFile.scriptHeaderStart),
               SoundFlowScript.looksLikeSoundFlow(text) { return .soundFlow }
            return .command
        case "json":
            if let data = try? Data(contentsOf: url), let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if obj["palette"] != nil || obj["dark"] != nil || obj["typography"] != nil { return .theme }
                if obj["steps"] != nil || obj["name"] != nil { return .command }
            }
            return .unknown
        default:
            if url.hasDirectoryPath, FileManager.default.fileExists(atPath: url.appendingPathComponent("pack.json").path) { return .pack }
            return .unknown
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch kind {
            case .pack: PackReview(url: url)
            case .theme: ThemeImport(url: url)
            case .invite: InviteImport(url: url)
            case .appleScript: AppleScriptImportView(url: url)
            case .soundFlow: SoundFlowImportView(source: (try? String(contentsOf: url, encoding: .utf8)) ?? "",
                                                 name: url.deletingPathExtension().lastPathComponent)
            case .command: CommandImport(url: url)
            case .unknown:
                PageTitle(eyebrow: "Open", title: url.lastPathComponent)
                Muted("This file isn't something \(AppInfo.displayName) can open. It opens packs (.\(PackIO.fileExtension)), themes, team invites, AppleScripts and command files.")
                HStack { Spacer(); Button("Close") { dismiss() }.buttonStyle(.pbPrimary) }
            }
        }
        .padding(28).frame(width: 600).background(p.background)
    }
}

// MARK: Packs

/// What an update changes, before Update: the pack's notes, commands and decks in and out, and your
/// triggers, decks and presets that point at commands it removes.
struct PackDiffCard: View {
    @Environment(\.palette) var p
    let diff: PackDiff

    var body: some View {
        Card(highlight: diff.brokenReferences.isEmpty ? nil : p.error) {
            HStack {
                SectionTitle("What changes")
                Spacer()
                Tag("\(diff.fromVersion) \u{2192} \(diff.toVersion)", diff.isDowngrade ? .error : .plain)
            }
            ForEach(diff.notes, id: \.version) { n in
                VStack(alignment: .leading, spacing: 2) {
                    Text("New in \(n.version)" + (n.date.map { ", \($0)" } ?? "")).font(p.ui(13, .semibold)).foregroundStyle(p.text)
                    ForEach(n.notes, id: \.self) { Text("• " + $0).font(p.ui(13)).foregroundStyle(p.text) }
                }
            }
            line("New", diff.added.map(\.name), .ok)
            line("Changed", diff.changed.map(\.name), .plain)
            line("Renamed", diff.renamed.map { "\($0.from) \u{2192} \($0.to)" }, .plain)
            line("Removed", diff.removed.map(\.name), .error)
            line("Decks", diff.decksAdded.map { "+ " + $0.name } + diff.decksChanged.map(\.name) + diff.decksRemoved.map { "\u{2212} " + $0.name }, .plain)
            if !diff.newPermissions.isEmpty { line("Newly uses", diff.newPermissions, .accent) }
            if !diff.hasChanges { Muted("No commands or decks change.", size: 13) }
            if !diff.brokenReferences.isEmpty {
                Text("Yours that will need a new command").font(p.ui(13, .semibold)).foregroundStyle(p.error)
                ForEach(diff.brokenReferences, id: \.self) { Text("• " + $0).font(p.ui(13)).foregroundStyle(p.text) }
            }
            Muted("Your personal copies of pack commands stay as they are.", size: 12)
        }
    }

    @ViewBuilder func line(_ title: String, _ items: [String], _ kind: TagKind) -> some View {
        if !items.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Tag("\(title) \(items.count)", kind)
                Text(items.prefix(8).joined(separator: ", ") + (items.count > 8 ? ", \u{2026}" : "")).font(p.ui(13)).foregroundStyle(p.muted).lineLimit(3)
            }
        }
    }
}

struct PackReview: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    let url: URL
    @State private var preview: PackIO.Preview?
    @State private var error: String?
    @State private var confirmed = false

    static let permissionText: [String: String] = [
        "shell": "Runs Terminal commands on this Mac",
        "appleScript": "Runs AppleScript, which can control other apps",
        "network": "Opens web addresses or sends network messages",
        "files": "Writes text files, or moves files to the Trash, on this Mac",
    ]

    var body: some View {
        if let preview {
            let m = preview.manifest
            PageTitle(eyebrow: "Pack" + (m.author.map { " by \($0)" } ?? ""), title: m.name, art: Art.forApp(m.app))
            if let d = m.description { Muted(d) }
            HStack(spacing: 8) {
                Tag("Version \(m.version)")
                if let app = m.app { Tag(AppNames.display(app)) }
                Tag("\(preview.commands.count) commands")
                Tag("\(preview.decks.count) decks")
                if !preview.surfaces.isEmpty { Tag("\(preview.surfaces.count) surfaces") }
            }
            if !preview.permissions.isEmpty {
                Card(highlight: p.accent) {
                    SectionTitle("This pack can", art: .key)
                    ForEach(preview.permissions.sorted(), id: \.self) { perm in
                        Text("• " + (Self.permissionText[perm] ?? perm)).font(p.ui(14)).foregroundStyle(p.text)
                    }
                    Muted("Commands that use these ask you to review them once before they first run.", size: 13)
                    CheckRow("I trust where this pack came from", isOn: $confirmed)
                }
            }
            ForEach(preview.warnings, id: \.self) { w in Text(w).font(p.ui(13)).foregroundStyle(p.error) }
            if !preview.fixes.isEmpty {
                Muted("Keeps working after app updates that renamed: " + preview.fixes.map { f in
                    "\u{201C}\(f.from)\u{201D} \u{2192} \u{201C}\(f.to)\u{201D}" + (f.versions.map { " (\(AppNames.display(f.app)) \($0))" } ?? "")
                }.joined(separator: ", ") + ".", size: 13)
            }
            if let diff = preview.diff {
                PackDiffCard(diff: diff)
            } else if !preview.updates.isEmpty {
                Muted("Updates \(preview.updates.count) command\(preview.updates.count == 1 ? "" : "s") you already have from this pack. Your personal copies stay as they are.", size: 13)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(preview.commands, id: \.id) { c in
                        Row {
                            Text(c.name).font(p.ui(14)).foregroundStyle(p.text)
                            Spacer()
                            ForEach(Array(c.sensitivePermissions).sorted(), id: \.self) { Tag($0, .accent) }
                        }
                    }
                }
            }.frame(maxHeight: 220)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(.pb)
                Button(preview.diff == nil && preview.updates.isEmpty ? "Install" : preview.diff?.isDowngrade == true ? "Replace with older version" : "Update") { install(preview) }.buttonStyle(.pbPrimary)
                    .disabled(!preview.permissions.isEmpty && !confirmed)
            }
        } else if let error {
            PageTitle(eyebrow: "Pack", title: url.lastPathComponent)
            Text(error).font(p.ui(14)).foregroundStyle(p.error)
            HStack { Spacer(); Button("Close") { dismiss() }.buttonStyle(.pbPrimary) }
        } else {
            HStack { ProgressView().controlSize(.small); Muted("Opening \(url.lastPathComponent)…") }
                .task {
                    do { preview = try await PackIO.preview(url, library: model.library) }
                    catch { self.error = (error as? PackIO.PackError)?.description ?? error.localizedDescription }
                }
        }
    }

    func install(_ preview: PackIO.Preview) {
        do {
            try PackIO.install(preview, into: model.library)
            model.reload()
            model.did("Installed \(preview.manifest.name)", .added)
            dismiss()
        } catch { self.error = error.localizedDescription; self.preview = nil }
    }
}

// MARK: Themes

struct ThemeImport: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    let url: URL
    @State private var error: String?

    var theme: Theme? { try? JSONDecoder().decode(Theme.self, from: Data(contentsOf: url)) }

    var body: some View {
        if let t = theme {
            let warnings = Contrast.check(t)
            PageTitle(eyebrow: "Theme", title: t.name, art: .palette)
            HStack(spacing: 4) {
                ForEach([t.dark.background, t.dark.surface, t.dark.border, t.dark.accent, t.dark.text], id: \.self) { c in
                    RoundedRectangle(cornerRadius: p.smallCorner).fill(Color(hex: c)).frame(width: 36, height: 36)
                }
            }
            Muted("\(t.design.title) design, \(t.mode.rawValue) mode.")
            if warnings.isEmpty { Tag("Contrast AA pass", .ok) }
            ForEach(warnings) { w in Text(w.message).font(p.ui(13)).foregroundStyle(p.error) }
            if model.isLocked("appearance.theme") { Muted("Your team has locked the theme. You can import this one but can't switch to it.", size: 13) }
            if let error { Text(error).font(p.ui(13)).foregroundStyle(p.error) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(.pb)
                Button("Import") { importIt(use: false) }.buttonStyle(.pb)
                Button("Import and use") { importIt(use: true) }.buttonStyle(.pbPrimary).disabled(model.isLocked("appearance.theme"))
            }
        } else {
            PageTitle(eyebrow: "Theme", title: url.lastPathComponent)
            Text("This theme file can't be read. It may be from a newer version.").font(p.ui(14)).foregroundStyle(p.error)
            HStack { Spacer(); Button("Close") { dismiss() }.buttonStyle(.pbPrimary) }
        }
    }

    func importIt(use: Bool) {
        do {
            let t = try model.workspace.themes.importTheme(from: url)
            if use { model.prefs.themeID = t.id }
            model.did(use ? "Imported \(t.name), and using it now" : "Imported \(t.name)", .added)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: Invites

struct InviteImport: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    let url: URL
    @State private var error: String?

    var invite: TeamInvite? { try? JSONDecoder.iso.decode(TeamInvite.self, from: Data(contentsOf: url)) }

    var body: some View {
        if let i = invite {
            PageTitle(eyebrow: "Team invite", title: "Join \(i.team)", art: .handshake)
            Muted("\(i.invitedBy.map { "\($0) invited you" } ?? "You're invited") as \(i.role.rawValue). The library syncs through \(i.method == .git ? "a git repository" : "a shared folder").")
            if let path = i.path { Text(path).font(p.mono(13)).foregroundStyle(p.muted) }
            if let remote = i.gitRemote { Text(remote).font(p.mono(13)).foregroundStyle(p.muted) }
            if let error { Text(error).font(p.ui(13)).foregroundStyle(p.error) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(.pb)
                Button("Join") { join(i) }.buttonStyle(.pbPrimary)
            }
        } else {
            PageTitle(eyebrow: "Team invite", title: url.lastPathComponent)
            Text("The invite file is damaged. Ask for a new one.").font(p.ui(14)).foregroundStyle(p.error)
            HStack { Spacer(); Button("Close") { dismiss() }.buttonStyle(.pbPrimary) }
        }
    }

    func join(_ i: TeamInvite) {
        do {
            try Teams.join(i, model: model)
            if !model.prefs.onboarded { model.prefs.onboarded = true }
            model.screen = .team
            dismiss()
        } catch { self.error = (error as? LocalizedError)?.errorDescription ?? "\(error)" }
    }
}

// MARK: AppleScript

struct AppleScriptImportView: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    let url: URL

    var result: AppleScriptImport.Result? {
        var text = try? String(contentsOf: url, encoding: .utf8)
        if url.pathExtension.lowercased() == "scpt" {
            // Compiled scripts: decompile with osadecompile.
            let pipe = Pipe(), proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/osadecompile")
            proc.arguments = [url.path]
            proc.standardOutput = pipe
            if (try? proc.run()) != nil {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                proc.waitUntilExit()
                text = String(data: data, encoding: .utf8)
            }
        }
        return text.map { AppleScriptImport.convert($0, name: url.deletingPathExtension().lastPathComponent) }
    }

    var body: some View {
        if let r = result {
            PageTitle(eyebrow: "AppleScript", title: r.command.name)
            HStack(spacing: 8) {
                Tag("\(r.converted) steps converted", .ok)
                if r.kept > 0 { Tag("\(r.kept) kept as AppleScript", .accent) }
            }
            ForEach(r.notes, id: \.self) { n in Muted(n, size: 13) }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(r.command.steps.enumerated()), id: \.offset) { i, s in
                        Row {
                            Text("\(i + 1)").font(p.mono(12)).foregroundStyle(p.muted).frame(width: 24)
                            Text(StepDescriber.describe(s)).font(p.ui(14)).foregroundStyle(s.action == "system.appleScript" ? p.accent : p.text)
                            Spacer()
                        }
                    }
                }
            }.frame(maxHeight: 260)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(.pb)
                Button("Add to library") {
                    model.save(r.command, saying: "Added \(r.command.name) to your library", .added); model.selectedCommandID = r.command.id; model.screen = .library; dismiss()
                }.buttonStyle(.pbPrimary)
            }
        } else {
            PageTitle(eyebrow: "AppleScript", title: url.lastPathComponent)
            Text("Couldn't read the script. Save it as text from Script Editor and try again.").font(p.ui(14)).foregroundStyle(p.error)
            HStack { Spacer(); Button("Close") { dismiss() }.buttonStyle(.pbPrimary) }
        }
    }
}

// MARK: SoundFlow scripts

/// Brings a SoundFlow script across as a script command. Shows the calls that won't run yet before saving.
struct SoundFlowImportView: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    @State var source: String
    @State var name: String
    /// Pasting shows an editor. Opening a file shows only the review.
    var editable = false

    init(source: String, name: String, editable: Bool = false) {
        _source = State(initialValue: source); _name = State(initialValue: name); self.editable = editable
    }

    var body: some View {
        let result = SoundFlowScript.importScript(source, name: name.isEmpty ? "SoundFlow script" : name)
        PageTitle(eyebrow: "SoundFlow script", title: editable ? "Bring a script across" : result.command.name)
        Muted("SonicFlow runs common sf.ui, sf.keyboard, sf.wait and sf.interaction calls as they are. Each call becomes a step in the run log.", size: 13)
        if editable {
            PBTextField("Name", text: $name)
            TextEditor(text: $source)
                .font(p.mono(12))
                .scrollContentBackground(.hidden)
                .padding(10)
                .frame(height: 220)
                .background(p.surface, in: RoundedRectangle(cornerRadius: p.cardCorner))
                .overlay(RoundedRectangle(cornerRadius: p.cardCorner).strokeBorder(p.border))
        }
        HStack(spacing: 8) {
            if let app = result.command.app { Tag(AppNames.display(app)) }
            if result.notes.isEmpty { Tag("Every call is supported", .ok) } else { Tag("\(result.notes.count) won't run yet", .accent) }
            ForEach(result.command.sensitivePermissions.sorted(), id: \.self) { Tag($0, .accent) }
        }
        if !result.notes.isEmpty {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(result.notes, id: \.self) { n in Text(n).font(p.ui(13)).foregroundStyle(p.text).frame(maxWidth: .infinity, alignment: .leading) }
                }
            }.frame(maxHeight: 140)
            Muted("You can still add it and change those lines in the script editor.", size: 13)
        }
        HStack {
            LinkButton("What's supported") { model.openHelp("soundflow-scripts") }
            Spacer()
            Button("Cancel") { dismiss() }.buttonStyle(.pb)
            Button("Add to library") {
                model.save(result.command, saying: "Added \(result.command.name) to your library", .added); model.selectedCommandID = result.command.id; model.screen = .library; dismiss()
            }
            .buttonStyle(.pbPrimary)
            .disabled(source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}

// MARK: Command files

struct CommandImport: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    let url: URL

    var body: some View {
        switch Result(catching: { try CommandFile.load(url) }) {
        case .success(let c):
            let exists = model.library.command(c.id) != nil
            PageTitle(eyebrow: c.kind.isScript ? "Script" : "Macro", title: c.name)
            Muted("\(c.steps.count) steps" + (c.app.map { " for \(AppNames.display($0))" } ?? ""))
            if !c.sensitivePermissions.isEmpty {
                Text("Uses \(c.sensitivePermissions.sorted().joined(separator: ", ")). Check the steps before you run it.").font(p.ui(13)).foregroundStyle(p.accent)
            }
            if exists { Muted("You already have a command with this ID. Importing replaces your personal copy.", size: 13) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(.pb)
                Button("Add to library") { model.save(c, saying: "Added \(c.name) to your library", .added); model.selectedCommandID = c.id; model.screen = .library; dismiss() }.buttonStyle(.pbPrimary)
            }
        case .failure(let e):
            PageTitle(eyebrow: "Command", title: url.lastPathComponent)
            Text((e as? LocalizedError)?.errorDescription ?? "\(e)").font(p.ui(14)).foregroundStyle(p.error)
            HStack { Spacer(); Button("Close") { dismiss() }.buttonStyle(.pbPrimary) }
        }
    }
}
