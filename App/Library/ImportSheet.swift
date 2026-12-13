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

    enum Kind { case pack, theme, invite, appleScript, command, unknown }

    var kind: Kind {
        switch url.pathExtension.lowercased() {
        case PackIO.fileExtension, "zip": return .pack
        case TeamInvite.fileExtension: return .invite
        case "applescript", "scpt": return .appleScript
        case "js": return .command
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
    ]

    var body: some View {
        if let preview {
            let m = preview.manifest
            PageTitle(eyebrow: "Pack" + (m.author.map { " by \($0)" } ?? ""), title: m.name)
            if let d = m.description { Muted(d) }
            HStack(spacing: 8) {
                Tag("Version \(m.version)")
                if let app = m.app { Tag(AppNames.display(app)) }
                Tag("\(preview.commands.count) commands")
                Tag("\(preview.decks.count) decks")
            }
            if !preview.permissions.isEmpty {
                Card(highlight: p.accent) {
                    SectionTitle("This pack can")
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
            if !preview.updates.isEmpty { Muted("Updates \(preview.updates.count) command\(preview.updates.count == 1 ? "" : "s") you already have from this pack. Your personal copies stay as they are.", size: 13) }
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
                Button(preview.updates.isEmpty ? "Install" : "Update") { install(preview) }.buttonStyle(.pbPrimary)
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
            model.toast = "Installed \(preview.manifest.name)"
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
            PageTitle(eyebrow: "Theme", title: t.name)
            HStack(spacing: 4) {
                ForEach([t.dark.background, t.dark.surface, t.dark.border, t.dark.accent, t.dark.text], id: \.self) { c in
                    RoundedRectangle(cornerRadius: 4).fill(Color(hex: c)).frame(width: 36, height: 36)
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
            model.toast = "Imported \(t.name)"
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
            PageTitle(eyebrow: "Team invite", title: "Join \(i.team)")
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
                    model.save(r.command); model.selectedCommandID = r.command.id; model.screen = .library; dismiss()
                }.buttonStyle(.pbPrimary)
            }
        } else {
            PageTitle(eyebrow: "AppleScript", title: url.lastPathComponent)
            Text("Couldn't read the script. Save it as text from Script Editor and try again.").font(p.ui(14)).foregroundStyle(p.error)
            HStack { Spacer(); Button("Close") { dismiss() }.buttonStyle(.pbPrimary) }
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
                Button("Add to library") { model.save(c); model.selectedCommandID = c.id; model.screen = .library; dismiss() }.buttonStyle(.pbPrimary)
            }
        case .failure(let e):
            PageTitle(eyebrow: "Command", title: url.lastPathComponent)
            Text((e as? LocalizedError)?.errorDescription ?? "\(e)").font(p.ui(14)).foregroundStyle(p.error)
            HStack { Spacer(); Button("Close") { dismiss() }.buttonStyle(.pbPrimary) }
        }
    }
}
