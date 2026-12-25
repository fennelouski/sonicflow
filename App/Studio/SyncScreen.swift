import SwiftUI
import AppKit
import Engine
import Sync

struct SyncScreen: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var remote = ""
    @State private var branch = "main"
    @State private var showCreate = false
    @State private var showJoin = false
    @State private var comparing: SyncConflict?

    var team: TeamConfig? { model.library.teams.first }

    var body: some View {
        @Bindable var model = model
        if let team {
            Page(eyebrow: "Syncing", title: "\(team.name) library", art: .sync) {
                statusTag
                Button("Sync now") { model.syncNow(asked: true); model.conflicts = ConflictDetector.scan(model.library.url(for: .team(team.name))) }
                    .buttonStyle(.pbPrimary)
            } content: {
                methods(team)
                if team.method == .git { gitSettings(team) }
                if case .sharedFolder = team.method {
                    Card {
                        SectionTitle("Shared folder", art: .folder)
                        Text(team.path).font(p.mono(13)).foregroundStyle(p.text).textSelection(.enabled)
                        HStack {
                            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: (team.path as NSString).expandingTildeInPath)]) }.buttonStyle(.pbSmall)
                            CheckRow("Keep triggers and secrets on this Mac only", isOn: .constant(true), locked: true)
                        }
                    }
                }
                conflicts
                recent(team)
            }
            .onAppear { remote = team.gitRemote ?? ""; branch = team.gitBranch ?? "main" }
            .sheet(item: $comparing) { c in CompareSheet(conflict: c) }
        } else {
            Page(eyebrow: nil, title: "Sync", art: .sync) {
                Card {
                    SectionTitle("Nothing to sync yet", art: .cloud)
                    Muted("Your personal library stays on this Mac. Create or join a team library to share commands and decks between Macs.")
                    HStack {
                        Button("Create a team library") { showCreate = true }.buttonStyle(.pbPrimary)
                        Button("Join a team") { showJoin = true }.buttonStyle(.pb)
                    }
                }
                methodCards(selected: nil)
            }
            .sheet(isPresented: $showCreate) { CreateTeamSheet() }
            .sheet(isPresented: $showJoin) { JoinSheet() }
        }
    }

    var statusTag: some View {
        let s = model.syncStatus
        let kind: TagKind
        switch s {
        case .synced: kind = .ok
        case .conflict: kind = .accent
        case .error: kind = .error
        default: kind = .plain
        }
        return HStack(spacing: 6) {
            GroupLabel("Sync")
            Tag(model.conflicts.isEmpty ? s.label : SyncStatus.conflict(model.conflicts.count).label, model.conflicts.isEmpty ? kind : .accent)
        }
        .help(detail(s))
    }

    func detail(_ s: SyncStatus) -> String {
        switch s {
        case .synced(let d): return d.map { "Last synced \($0.formatted(date: .omitted, time: .shortened))" } ?? "Synced"
        case .offline(let why), .error(let why): return why
        default: return s.label
        }
    }

    func methods(_ team: TeamConfig) -> some View { methodCards(selected: team.method) }

    func methodCards(selected: TeamConfig.Method?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            method(.sharedFolder, "Shared folder", "iCloud Drive, Dropbox, Google Drive or a studio NAS. No setup beyond picking the folder.", selected)
            method(.git, "Git", "Full history, review and rollback. Works with GitHub, GitLab or your own server.", selected)
            method(.localNetwork, "Local network", "Macs in the building sync directly. Nothing leaves the facility.", selected, later: true)
        }
    }

    func method(_ m: TeamConfig.Method, _ title: String, _ text: String, _ selected: TeamConfig.Method?, later: Bool = false) -> some View {
        Card(highlight: selected == m ? p.accent : nil) {
            let name = Text(title).font(p.ui(15, .semibold)).foregroundStyle(p.text).fixedSize()
            let tag = Group { if selected == m { Tag("In use", .ok) } else if later { Tag("Later version") } }.fixedSize()
            let art = ArtIcon(m == .git ? .history : m == .sharedFolder ? .folder : .antenna, size: 28)
            ViewThatFits(in: .horizontal) {
                HStack { art; name; Spacer(); tag }
                VStack(alignment: .leading, spacing: 4) { HStack { art; name }; tag }
            }
            Muted(text, size: 13)
        }
        .opacity(later ? 0.6 : 1)
    }

    func gitSettings(_ team: TeamConfig) -> some View {
        @Bindable var model = model
        return Card {
            SectionTitle("Git settings", art: .history)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) { FieldLabel("Repository"); PBTextField("git@github.com:studio/library.git", text: $remote, mono: true) }
                VStack(alignment: .leading, spacing: 6) { FieldLabel("Branch"); PBTextField("main", text: $branch, mono: true) }.frame(width: 160)
            }
            if remote != (team.gitRemote ?? "") || branch != (team.gitBranch ?? "main") {
                Button("Save repository") { saveGit(team) }.buttonStyle(.pbSmall)
            }
            FieldLabel("Pull")
            ChoiceRow(options: [5, 1, 0], selection: $model.prefs.syncPullMinutes) { $0 == 0 ? "On launch only" : ($0 == 1 ? "Every minute" : "Every \($0) minutes") }
            CheckRow("Push when I save a team command", isOn: $model.prefs.pushOnSave)
            CheckRow("Keep triggers and secrets on this Mac only", isOn: $model.prefs.keepTriggersLocal, locked: true)
            Muted("Access comes from the repo's own permissions. Credentials stay in the Keychain.", size: 13)
        }
    }

    func saveGit(_ team: TeamConfig) {
        var t = team
        t.gitRemote = remote; t.gitBranch = branch.isEmpty ? "main" : branch
        let teams = [t] + model.library.teams.dropFirst()
        do {
            try model.library.saveTeams(Array(teams))
            let repo = model.library.url(for: .team(t.name))
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            p.arguments = ["-C", repo.path, "remote", "set-url", "origin", remote]
            try? p.run(); p.waitUntilExit()
            model.reload(); model.startSync()
            model.did("Saved the repository")
        } catch { model.toast = "Couldn't save: \(error.localizedDescription)" }
    }

    @ViewBuilder var conflicts: some View {
        if !model.conflicts.isEmpty {
            let n = model.conflicts.count
            HStack { SectionTitle(n == 1 ? "1 conflict needs you" : "\(n) conflicts need you"); Tag("Conflict", .accent) }
            ForEach(model.conflicts) { c in
                Card(highlight: p.accent) {
                    Text("\(name(of: c.original)) was changed on two Macs. Both versions are kept until you choose.")
                        .font(p.ui(14)).foregroundStyle(p.text)
                    if let who = c.otherSource { Muted("The other version came from \(who).", size: 13) }
                    HStack {
                        Button("Compare side by side") { comparing = c }.buttonStyle(.pb)
                        Spacer()
                        Button("Keep mine") { resolve(c, .keepMine) }.buttonStyle(.pb)
                        Button("Keep theirs") { resolve(c, .keepTheirs) }.buttonStyle(.pbPrimary)
                    }
                }
            }
        }
    }

    func name(of url: URL) -> String {
        if let c = try? CommandFile.load(url) { return c.name }
        if let d = try? JSONDecoder().decode(Deck.self, from: Data(contentsOf: url)) { return d.name }
        return url.deletingPathExtension().lastPathComponent
    }

    func resolve(_ c: SyncConflict, _ choice: ConflictDetector.Choice) {
        do {
            try ConflictDetector.resolve(c, choice)
            model.reload()
            if model.library.teams.first?.method == .git { model.syncNow() }
            model.did(choice == .keepMine ? "Kept your version" : "Kept the other version")
        } catch { model.toast = "Couldn't resolve: \(error.localizedDescription)" }
    }

    func recent(_ team: TeamConfig) -> some View {
        let changes = model.library.recentChanges(limit: 12)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                SectionTitle("Recent changes", art: .clock)
                Spacer()
                LinkButton("Full history") { NSWorkspace.shared.open(model.library.historyURL) }
            }.padding(.bottom, 8)
            if changes.isEmpty { Row { ArtIcon(.clock, size: 26); Muted("No changes yet.") } }
            ForEach(Array(changes.enumerated()), id: \.offset) { _, ch in
                Row {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title(ch)).font(p.ui(14, .semibold)).foregroundStyle(p.text)
                        Muted("\(ch.author) \(ch.action) · \(ch.mac) · \(ch.date.formatted(.relative(presentation: .named)))", size: 13)
                    }
                    Spacer()
                    if let id = commandID(ch), !model.library.history(forCommand: id).isEmpty {
                        Button("Restore") { restore(id) }.buttonStyle(.pbSmall)
                    }
                }
            }
        }
    }

    func title(_ ch: ChangeRecord) -> String {
        if let id = commandID(ch), let c = model.library.command(id) { return c.name }
        if let d = model.library.decks.values.first(where: { $0.url.lastPathComponent == ch.file }) { return d.value.name }
        return ch.file
    }

    func commandID(_ ch: ChangeRecord) -> String? {
        model.library.commands.values.first { $0.url.lastPathComponent == ch.file }?.value.id
    }

    func restore(_ id: String) {
        guard let last = model.library.history(forCommand: id).first else { return }
        do { try model.library.restore(commandID: id, from: last); model.reload(); model.did("Restored the previous version", .undone) }
        catch { model.toast = "Couldn't restore: \(error.localizedDescription)" }
    }
}

/// Mine and theirs next to each other, line by line.
struct CompareSheet: View {
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    let conflict: SyncConflict

    var body: some View {
        let mine = (try? String(contentsOf: conflict.original, encoding: .utf8)) ?? ""
        let theirs = (try? String(contentsOf: conflict.other, encoding: .utf8)) ?? ""
        let a = mine.components(separatedBy: "\n"), b = theirs.components(separatedBy: "\n")
        VStack(alignment: .leading, spacing: 12) {
            PageTitle(eyebrow: "Conflict", title: conflict.original.lastPathComponent)
            HStack(alignment: .top, spacing: 12) {
                column("Mine", a, other: Set(b))
                column(conflict.otherSource.map { "Theirs (\($0))" } ?? "Theirs", b, other: Set(a))
            }
            HStack { Spacer(); Button("Done") { dismiss() }.buttonStyle(.pbPrimary) }
        }
        .padding(24).frame(width: 900, height: 600).background(p.background)
    }

    func column(_ title: String, _ lines: [String], other: Set<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            GroupLabel(title)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(line.isEmpty ? " " : line).font(p.mono(12))
                            .foregroundStyle(p.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(other.contains(line) ? Color.clear : p.accent.opacity(0.18))
                    }
                }.padding(8)
            }
            .background(p.surface, in: RoundedRectangle(cornerRadius: 8))
        }
    }
}
