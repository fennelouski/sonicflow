import SwiftUI
import AppKit
import Engine
import Sync
import Core

/// Team files that live in the team library itself, so every Mac sees the same roster, proposals and rooms.
enum Teams {
    struct Member: Codable, Hashable, Identifiable {
        var id: String { name }
        var name: String
        var role: TeamConfig.Role
        var mac: String?
        var lastSeen: Date?
        /// Set when an invite went out and the person hasn't joined yet.
        var invited: Bool = false
    }

    struct Proposal: Identifiable {
        var id: String { url.path }
        var url: URL
        var command: Command
        var author: String
    }

    static func folder(_ team: TeamConfig, _ model: AppModel) -> URL { model.library.url(for: .team(team.name)) }

    // MARK: Joining

    /// Saves the team config, cloning first for git libraries, and records this person in the roster.
    static func join(_ invite: TeamInvite, model: AppModel) throws {
        let lib = model.library
        let config = invite.config(libraryRoot: lib.root)
        if invite.method == .git {
            guard let remote = invite.gitRemote else { throw FormatError.invalid("The invite has no repository address.") }
            let dir = URL(fileURLWithPath: config.path)
            if !FileManager.default.fileExists(atPath: dir.appendingPathComponent(".git").path) {
                _ = try GitSync.clone(remote: remote, branch: invite.gitBranch ?? "main", into: dir)
            }
        } else if invite.method == .sharedFolder {
            let path = (config.path as NSString).expandingTildeInPath
            guard FileManager.default.fileExists(atPath: path) else {
                throw FormatError.invalid("The shared folder \(config.path) isn't on this Mac yet. Make sure the drive or cloud folder is synced, then try again.")
            }
        }
        var teams = lib.teams.filter { $0.name != config.name }
        teams.insert(config, at: 0)
        try lib.saveTeams(teams)
        model.reload()
        var roster = members(config, model)
        roster.removeAll { $0.name == model.prefs.userName }
        roster.append(Member(name: model.prefs.userName, role: invite.role, mac: lib.macName, lastSeen: Date()))
        try? save(roster, config, model)
        model.startSync()
        model.did("Joined \(config.name)")
    }

    static func createTeam(name: String, method: TeamConfig.Method, path: String, remote: String?, model: AppModel) throws {
        let lib = model.library
        var config = TeamConfig(name: name, path: path, method: method, role: .admin, gitRemote: remote, gitBranch: remote == nil ? nil : "main")
        if method == .git { config.path = lib.root.appendingPathComponent("teams/\(name)").path }
        let dir = URL(fileURLWithPath: (config.path as NSString).expandingTildeInPath)
        if method == .git, let remote, !FileManager.default.fileExists(atPath: dir.appendingPathComponent(".git").path) {
            _ = try GitSync.clone(remote: remote, branch: "main", into: dir)
        }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try lib.saveTeams([config] + lib.teams.filter { $0.name != name })
        model.reload()
        try save([Member(name: model.prefs.userName, role: .admin, mac: lib.macName, lastSeen: Date())], config, model)
        model.startSync()
        model.did("Made \(name)", .added)
    }

    // MARK: Roster

    static func members(_ team: TeamConfig, _ model: AppModel) -> [Member] {
        let url = folder(team, model).appendingPathComponent("members.json")
        var list = (try? JSONDecoder.iso.decode([Member].self, from: Data(contentsOf: url))) ?? []
        // Fill in Mac and last-seen from the change log, which every Mac writes to.
        for change in model.library.recentChanges(limit: 500) {
            if let i = list.firstIndex(where: { $0.name == change.author }) {
                if (list[i].lastSeen ?? .distantPast) < change.date { list[i].lastSeen = change.date; list[i].mac = change.mac }
            }
        }
        return list
    }

    static func save(_ members: [Member], _ team: TeamConfig, _ model: AppModel) throws {
        let url = folder(team, model).appendingPathComponent("members.json")
        try JSONEncoder.pretty.encode(members).write(to: url, options: .atomic)
    }

    static func invite(for team: TeamConfig, role: TeamConfig.Role, by: String) -> TeamInvite {
        TeamInvite(team: team.name, method: team.method, path: team.method == .git ? nil : team.path,
                   gitRemote: team.gitRemote, gitBranch: team.gitBranch, role: role, invitedBy: by)
    }

    // MARK: Proposals

    static func proposalsFolder(_ team: TeamConfig, _ model: AppModel) -> URL { folder(team, model).appendingPathComponent("proposals", isDirectory: true) }

    /// A member proposes a personal command; an editor or admin approves it into the team library.
    static func propose(_ command: Command, to team: TeamConfig, model: AppModel) throws {
        let dir = proposalsFolder(team, model)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var c = command
        c.extra["proposedBy"] = .string(model.prefs.userName)
        try CommandFile.serialize(c).write(to: dir.appendingPathComponent("\(c.id).json"), atomically: true, encoding: .utf8)
    }

    static func proposals(_ team: TeamConfig, _ model: AppModel) -> [Proposal] {
        Library.files(in: proposalsFolder(team, model), ext: ["json"]).compactMap { url in
            guard let c = try? CommandFile.load(url) else { return nil }
            return Proposal(url: url, command: c, author: c.extra["proposedBy"]?.stringValue ?? "Someone")
        }
    }

    static func approve(_ p: Proposal, team: TeamConfig, model: AppModel) {
        var c = p.command
        c.extra.removeValue(forKey: "proposedBy")
        model.save(c, layer: .team(team.name), saying: "Approved \(c.name)")
        try? FileManager.default.removeItem(at: p.url)
        model.reload()
    }

    // MARK: Rooms

    static func rooms(_ team: TeamConfig, _ model: AppModel) -> [RoomProfile] {
        let url = folder(team, model).appendingPathComponent("rooms.json")
        return (try? JSONDecoder().decode([RoomProfile].self, from: Data(contentsOf: url))) ?? []
    }

    static func save(rooms: [RoomProfile], _ team: TeamConfig, _ model: AppModel) throws {
        try JSONEncoder.pretty.encode(rooms).write(to: folder(team, model).appendingPathComponent("rooms.json"), options: .atomic)
    }
}

struct TeamScreen: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var teamIndex = 0
    @State private var showInvite = false
    @State private var showCreate = false
    @State private var showJoin = false
    @State private var editingRoom: RoomProfile?
    @State private var tick = 0

    var team: TeamConfig? { model.library.teams.indices.contains(teamIndex) ? model.library.teams[teamIndex] : model.library.teams.first }

    var body: some View {
        let _ = (model.libraryVersion, tick)
        if let team {
            Page(eyebrow: "Team library", title: team.name, art: .handshake) {
                if model.library.teams.count > 1 {
                    Menu {
                        ForEach(Array(model.library.teams.enumerated()), id: \.offset) { i, t in Button(t.name) { teamIndex = i } }
                    } label: { MenuLabel("Switch team") }.pbMenu()
                } else {
                    Button("Join another team") { showJoin = true }.buttonStyle(.pb)
                }
                if team.role != .member { Button("Invite someone") { showInvite = true }.buttonStyle(.pbPrimary) }
            } content: {
                roster(team)
                reviews(team)
                HStack(alignment: .top, spacing: 16) {
                    roles
                    rooms(team)
                }
            }
            .sheet(isPresented: $showInvite) { InviteSheet(team: team) { tick += 1 } }
            .sheet(isPresented: $showJoin) { JoinSheet() }
            .sheet(item: $editingRoom) { room in RoomSheet(room: room, team: team) { tick += 1 } }
        } else {
            Page(eyebrow: nil, title: model.library.teams.isEmpty ? "Studio" : "Team", art: .handshake, subtitle: Screen.team.purpose) {
                HeroCard(art: .headphones, title: "You're working solo",
                         text: "Everything here works without a team. Create a team library to share commands and decks across Macs, or join one with an invite.") {
                    Button("Create a team library") { showCreate = true }.buttonStyle(.pbPrimary)
                    Button("Join a team") { showJoin = true }.buttonStyle(.pb)
                }
                Card {
                    SectionTitle("Also for studios", art: .microphone)
                    Muted("Branding puts your studio's logo and colors in SonicFlow's windows, menu bar and phone surfaces. Sync keeps a team library up to date across Macs.", size: 13)
                    HStack {
                        Button("Branding") { model.screen = .branding }.buttonStyle(.pb)
                        Button("Sync") { model.screen = .sync }.buttonStyle(.pb)
                    }
                }
                roles
            }
            .sheet(isPresented: $showCreate) { CreateTeamSheet() }
            .sheet(isPresented: $showJoin) { JoinSheet() }
        }
    }

    func roster(_ team: TeamConfig) -> some View {
        let members = Teams.members(team, model)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                GroupLabel("Member").frame(maxWidth: .infinity, alignment: .leading)
                GroupLabel("Role").frame(width: 110, alignment: .leading)
                GroupLabel("Mac").frame(width: 170, alignment: .leading)
                GroupLabel("Sync").frame(width: 150, alignment: .leading)
            }.padding(.bottom, 8)
            ForEach(members) { m in
                Row {
                    Text(m.name).font(p.ui(14, .semibold)).foregroundStyle(p.text).frame(maxWidth: .infinity, alignment: .leading)
                    roleCell(m, team, members).frame(width: 110, alignment: .leading)
                    Text(m.mac ?? "").font(p.mono(13)).foregroundStyle(p.muted).frame(width: 170, alignment: .leading)
                    Group {
                        if m.invited {
                            HStack { Muted("Not joined yet", size: 13); LinkButton("Resend invite") { copyInvite(team, role: m.role) } }
                        } else if m.name == model.prefs.userName {
                            syncTag
                        } else if let seen = m.lastSeen, Date().timeIntervalSince(seen) < 7 * 86400 {
                            Tag("Synced", .ok)
                        } else {
                            Tag("Offline")
                        }
                    }.frame(width: 150, alignment: .leading)
                }
            }
            if members.isEmpty { EmptyRow(.handshake, "No one has joined yet. Invite someone to start.") }
        }
    }

    @ViewBuilder func roleCell(_ m: Teams.Member, _ team: TeamConfig, _ all: [Teams.Member]) -> some View {
        if team.role == .admin && m.name != model.prefs.userName {
            Menu {
                ForEach(TeamConfig.Role.allCases, id: \.self) { r in
                    Button(r.rawValue.capitalized) {
                        var list = all
                        if let i = list.firstIndex(of: m) { list[i].role = r }
                        update(list, team, saying: "\(m.name) is now \(r == .member ? "a" : "an") \(r.rawValue)")
                    }
                }
                Divider()
                Button("Remove from team", role: .destructive) {
                    update(all.filter { $0 != m }, team, saying: "Removed \(m.name)", .removed)
                }
            } label: { MenuLabel(m.role.rawValue.capitalized) }.pbMenu(.pbSmall)
        } else {
            Text(m.role.rawValue.capitalized).font(p.ui(14)).foregroundStyle(p.text)
        }
    }

    func update(_ members: [Teams.Member], _ team: TeamConfig, saying: String, _ kind: Reply.Kind = .done) {
        do { try Teams.save(members, team, model); tick += 1; model.did(saying, kind) }
        catch { model.toast = "Couldn't change the team: \(error.localizedDescription)" }
    }

    func decline(_ prop: Teams.Proposal) {
        do { try FileManager.default.removeItem(at: prop.url); tick += 1; model.did("Declined \(prop.command.name)", .removed) }
        catch { model.toast = "Couldn't decline it: \(error.localizedDescription)" }
    }

    var syncTag: some View {
        switch model.syncStatus {
        case .synced, .syncing: return Tag("Synced", .ok)
        case .conflict(let n): return Tag(n == 1 ? "1 conflict" : "\(n) conflicts", .accent)
        case .offline, .off: return Tag("Offline")
        case .error: return Tag("Sync error", .error)
        }
    }

    @ViewBuilder func reviews(_ team: TeamConfig) -> some View {
        let list = Teams.proposals(team, model)
        if !list.isEmpty {
            SectionTitle("Waiting for review", art: .memo)
            ForEach(list) { prop in
                Card(highlight: p.accent) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(prop.command.name).font(p.ui(15, .semibold)).foregroundStyle(p.text)
                            Muted("\(prop.author) wants to promote this personal command to the team.")
                        }
                        Spacer()
                        if team.role != .member {
                            Button("Approve") { Teams.approve(prop, team: team, model: model); tick += 1 }.buttonStyle(.pbPrimary)
                            Button("Compare") { compare(prop) }.buttonStyle(.pb)
                            Button("Decline") { decline(prop) }.buttonStyle(.pb)
                        }
                    }
                }
            }
        }
    }

    func compare(_ prop: Teams.Proposal) {
        // Shows the proposed file next to the team's current one, if any, in the default text editor.
        var urls = [prop.url]
        if let current = model.library.commands[prop.command.id]?.url { urls.append(current) }
        for u in urls { NSWorkspace.shared.open(u) }
    }

    var roles: some View {
        Card {
            SectionTitle("Roles", art: .key)
            roleLine("Admin", "edits the library, the brand kit and locked settings.")
            roleLine("Editor", "adds and changes team commands and decks.")
            roleLine("Member", "uses everything, keeps personal overrides and proposes changes.")
        }
    }

    func roleLine(_ r: String, _ s: String) -> some View {
        (Text(r).font(p.ui(14, .semibold)).foregroundColor(p.text) + Text(" " + s).font(p.ui(14)).foregroundColor(p.muted))
    }

    func rooms(_ team: TeamConfig) -> some View {
        let list = Teams.rooms(team, model)
        return Card {
            HStack {
                SectionTitle("Rooms", art: .microphone)
                Spacer()
                if team.role != .member { Button("Add room") { editingRoom = RoomProfile(name: "Room \(list.count + 1)") }.buttonStyle(.pbSmall) }
            }
            if list.isEmpty { Muted("Rooms hold devices, paths and default decks, so a freelancer picks the room and gets the right setup.") }
            ForEach(list) { room in
                Row {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(room.name).font(p.ui(14, .semibold)).foregroundStyle(p.text)
                        Muted(room.devices.isEmpty ? "No devices listed" : room.devices.joined(separator: ", "), size: 13)
                    }
                    Spacer()
                    if model.prefs.roomName == room.name { Tag("This Mac", .ok) }
                    else { Button("Use here") { useRoom(room) }.buttonStyle(.pbSmall) }
                    if team.role != .member { Button("Edit") { editingRoom = room }.buttonStyle(.pbSmall) }
                }
            }
        }
    }

    func useRoom(_ room: RoomProfile) {
        model.prefs.roomName = room.name
        for (k, v) in room.variables { model.prefs.machineVariables[k] = v }
        model.did("This Mac is now in \(room.name)")
    }

    func copyInvite(_ team: TeamConfig, role: TeamConfig.Role) {
        let code = Teams.invite(for: team, role: role, by: model.prefs.userName).code
        model.copy(code, saying: "Copied the invite code")
    }
}

// MARK: Sheets

struct InviteSheet: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    let team: TeamConfig
    var done: () -> Void
    @State private var name = ""
    @State private var role: TeamConfig.Role = .member

    var invite: TeamInvite { Teams.invite(for: team, role: role, by: model.prefs.userName) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageTitle(eyebrow: team.name, title: "Invite someone")
            FieldLabel("Their name")
            PBTextField("Name", text: $name).named("Their name")
            FieldLabel("Role")
            ChoiceRow(options: TeamConfig.Role.allCases, selection: $role) { $0.rawValue.capitalized }
            if team.method == .sharedFolder {
                Muted("They also need access to \(team.path) through your cloud drive or file server. The invite only tells the app where it is.", size: 13)
            } else if team.method == .git {
                Muted("Add them to the repository first. Access comes from the repo's own permissions.", size: 13)
            }
            FieldLabel("Invite code")
            Text(invite.code).font(p.mono(12)).foregroundStyle(p.text).textSelection(.enabled).lineLimit(3)
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(p.background, in: RoundedRectangle(cornerRadius: p.radius))
            HStack {
                Button("Cancel") { dismiss() }.buttonStyle(.pb)
                Spacer()
                Button("Save invite file") { saveFile() }.buttonStyle(.pb)
                Button("Copy code") { copy() }.buttonStyle(.pbPrimary)
            }
        }
        .padding(28).frame(width: 520).background(p.background)
    }

    func record() {
        guard !name.isEmpty else { return }
        var list = Teams.members(team, model)
        if !list.contains(where: { $0.name == name }) { list.append(Teams.Member(name: name, role: role, invited: true)) }
        do { try Teams.save(list, team, model); model.did("Invited \(name)", .added) }
        catch { model.toast = "Couldn't add \(name) to the team: \(error.localizedDescription)" }
        done()
    }

    func copy() {
        record()
        model.copy(invite.code, saying: "Copied the invite code")
        dismiss()
    }

    func saveFile() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(team.name) invite.\(TeamInvite.fileExtension)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try JSONEncoder.pretty.encode(invite).write(to: url); record(); dismiss(); model.did("Saved the invite") }
        catch { model.toast = "Couldn't save the invite: \(error.localizedDescription)" }
    }
}

struct JoinSheet: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    @State private var code = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageTitle(eyebrow: "Team", title: "Join a team")
            Muted("Paste the invite code you were sent, or open the invite file.")
            PBTextField("SF1-…", text: $code, mono: true).named("Invite code")
            if let error { Text(error).font(p.ui(13)).foregroundStyle(p.error) }
            HStack {
                Button("Cancel") { dismiss() }.buttonStyle(.pb)
                Spacer()
                Button("Open invite file") { openFile() }.buttonStyle(.pb)
                Button("Join") { join() }.buttonStyle(.pbPrimary).disabled(code.isEmpty)
            }
        }
        .padding(28).frame(width: 480).background(p.background)
    }

    func join() {
        do { try Teams.join(TeamInvite(code: code), model: model); dismiss() }
        catch { self.error = (error as? LocalizedError)?.errorDescription ?? "\(error)" }
    }

    func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = []
        panel.allowsOtherFileTypes = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let invite = try JSONDecoder.iso.decode(TeamInvite.self, from: Data(contentsOf: url))
            try Teams.join(invite, model: model); dismiss()
        } catch { self.error = (error as? LocalizedError)?.errorDescription ?? "That file isn't an invite." }
    }
}

struct CreateTeamSheet: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    @State private var name = ""
    @State private var method: TeamConfig.Method = .sharedFolder
    @State private var path = ""
    @State private var remote = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageTitle(eyebrow: "Team", title: "Create a team library")
            FieldLabel("Studio or team name")
            PBTextField("Name", text: $name).named("Studio or team name")
            FieldLabel("How it syncs")
            ChoiceRow(options: [TeamConfig.Method.sharedFolder, .git], selection: $method) { $0 == .git ? "Git" : "Shared folder" }
            if method == .sharedFolder {
                Muted("iCloud Drive, Dropbox, Google Drive or a studio NAS. Pick an empty folder everyone can reach.", size: 13)
                HStack {
                    PBTextField("Folder", text: $path, mono: true)
                    Button("Choose…") { choose() }.buttonStyle(.pb)
                }
            } else {
                Muted("Full history, review and rollback. Use an empty repository on GitHub, GitLab or your own server.", size: 13)
                PBTextField("git@github.com:studio/library.git", text: $remote, mono: true).named("Repository")
            }
            if let error { Text(error).font(p.ui(13)).foregroundStyle(p.error) }
            HStack {
                Button("Cancel") { dismiss() }.buttonStyle(.pb)
                Spacer()
                Button("Create") { create() }.buttonStyle(.pbPrimary)
                    .disabled(name.isEmpty || (method == .git ? remote.isEmpty : path.isEmpty))
            }
        }
        .padding(28).frame(width: 520).background(p.background)
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url { path = url.path }
    }

    func create() {
        do { try Teams.createTeam(name: name, method: method, path: path, remote: method == .git ? remote : nil, model: model); dismiss() }
        catch { self.error = (error as? LocalizedError)?.errorDescription ?? "\(error)" }
    }
}

struct RoomSheet: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    @State var room: RoomProfile
    let team: TeamConfig
    var done: () -> Void
    @State private var devices = ""
    @State private var variables = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageTitle(eyebrow: "Room", title: room.name.isEmpty ? "New room" : room.name)
            FieldLabel("Name")
            PBTextField("Room A", text: $room.name).named("Name")
            FieldLabel("Devices, one per line")
            TextEditor(text: $devices).font(p.mono(13)).frame(height: 70).scrollContentBackground(.hidden)
                .padding(6).background(p.background, in: RoundedRectangle(cornerRadius: p.radius))
            FieldLabel("Variables, name = value")
            TextEditor(text: $variables).font(p.mono(13)).frame(height: 90).scrollContentBackground(.hidden)
                .padding(6).background(p.background, in: RoundedRectangle(cornerRadius: p.radius))
            Muted("Commands read these as {{name}}, such as {{bounceFolder}}.", size: 12)
            HStack {
                Button("Delete room", role: .destructive) { write(delete: true) }.buttonStyle(.pb)
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(.pb)
                Button("Save") { write(delete: false) }.buttonStyle(.pbPrimary).disabled(room.name.isEmpty)
            }
        }
        .padding(28).frame(width: 480).background(p.background)
        .onAppear {
            devices = room.devices.joined(separator: "\n")
            variables = room.variables.sorted { $0.key < $1.key }.map { "\($0.key) = \($0.value)" }.joined(separator: "\n")
        }
    }

    func write(delete: Bool) {
        room.devices = devices.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var vars: [String: String] = [:]
        for line in variables.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, !parts[0].isEmpty { vars[parts[0]] = parts[1] }
        }
        room.variables = vars
        var list = Teams.rooms(team, model).filter { $0.id != room.id }
        if !delete { list.append(room) }
        do { try Teams.save(rooms: list.sorted { $0.name < $1.name }, team, model); done(); dismiss(); model.did(delete ? "Deleted \(room.name)" : "Saved \(room.name)", delete ? .removed : .done) }
        catch { model.toast = "Couldn't save the room: \(error.localizedDescription)" }
    }
}
