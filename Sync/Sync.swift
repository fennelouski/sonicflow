import Foundation
import Engine

/// The sync status shown in the menu bar: synced, syncing, offline or conflict.
public enum SyncStatus: Equatable, Sendable {
    case synced(Date?)
    case syncing
    case offline(String)
    case conflict(Int)
    case error(String)
    case off

    public var label: String {
        switch self {
        case .synced: return "Synced"
        case .syncing: return "Syncing"
        case .offline: return "Offline"
        case .conflict(let n): return n == 1 ? "1 conflict" : "\(n) conflicts"
        case .error: return "Sync error"
        case .off: return "Off"
        }
    }
}

// MARK: Conflicts

/// Two edits to the same file. Both versions are kept until someone chooses.
public struct SyncConflict: Hashable, Sendable, Identifiable {
    public var id: String { other.path }
    public var original: URL
    public var other: URL
    /// Who made the other version, when the file name says (Dropbox does).
    public var otherSource: String?
}

public enum ConflictDetector {
    /// Finds conflict copies made by this app, git sync, iCloud Drive, Dropbox and Google Drive.
    public static func scan(_ root: URL) -> [SyncConflict] {
        var out: [SyncConflict] = []
        for sub in ["commands", "decks", "surfaces", "themes"] {
            let dir = root.appendingPathComponent(sub)
            let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            let names = Set(files.map(\.lastPathComponent))
            for f in files {
                if let (base, source) = originalName(for: f.lastPathComponent), names.contains(base) {
                    out.append(SyncConflict(original: dir.appendingPathComponent(base), other: f, otherSource: source))
                }
            }
        }
        return out.sorted { $0.other.path < $1.other.path }
    }

    /// Maps a conflict copy's file name back to the original's. Returns nil for ordinary files.
    public static func originalName(for name: String) -> (String, String?)? {
        let ns = name as NSString
        let ext = ns.pathExtension
        guard ["json", "js"].contains(ext) else { return nil }
        let stem = ns.deletingPathExtension
        // Ours and git sync: C1.conflict-RoomB-20260101T120000.json
        if let r = stem.range(of: ".conflict-") {
            let source = stem[r.upperBound...].split(separator: "-").first.map(String.init)
            return ("\(stem[..<r.lowerBound]).\(ext)", source)
        }
        // Dropbox: C1 (Sam's conflicted copy 2026-01-01).json
        if let r = stem.range(of: " ("), stem.hasSuffix(")"), stem.contains("conflicted copy") {
            let inner = stem[r.upperBound..<stem.index(before: stem.endIndex)]
            let who = inner.components(separatedBy: "'s conflicted copy").first
            return ("\(stem[..<r.lowerBound]).\(ext)", who.map { String($0) })
        }
        // Google Drive: C1 (1).json
        if let r = stem.range(of: #" \(\d+\)$"#, options: .regularExpression) {
            return ("\(stem[..<r.lowerBound]).\(ext)", nil)
        }
        // iCloud Drive: C1 2.json
        if let r = stem.range(of: #" \d+$"#, options: .regularExpression) {
            return ("\(stem[..<r.lowerBound]).\(ext)", nil)
        }
        return nil
    }

    public enum Choice: Sendable { case keepMine, keepTheirs }

    public static func resolve(_ c: SyncConflict, _ choice: Choice) throws {
        switch choice {
        case .keepMine:
            try FileManager.default.removeItem(at: c.other)
        case .keepTheirs:
            let backup = c.original.appendingPathExtension("replaced")
            try FileManager.default.moveItem(at: c.original, to: backup)
            do { try FileManager.default.moveItem(at: c.other, to: c.original) }
            catch { try? FileManager.default.moveItem(at: backup, to: c.original); throw error }
            try? FileManager.default.removeItem(at: backup)
        }
    }

    /// Writes our version next to theirs when a file changed under us.
    public static func conflictCopyURL(for file: URL, mac: String, date: Date = Date()) -> URL {
        let safeMac = mac.filter { $0.isLetter || $0.isNumber }
        let stamp = ISO8601DateFormatter().string(from: date).filter { $0.isNumber || $0 == "T" }
        return file.deletingPathExtension().appendingPathExtension("conflict-\(safeMac)-\(stamp)").appendingPathExtension(file.pathExtension)
    }
}

// MARK: Shared folder

/// Watches a library folder by polling file sizes and dates. Polling works the same on iCloud Drive,
/// Dropbox, Google Drive and network shares, where file events are unreliable.
public final class FolderWatcher: @unchecked Sendable {
    public let root: URL
    public var interval: TimeInterval
    private var snapshot: [String: String] = [:]
    private var timer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "sonicflow.folderwatcher")
    public var onChange: (@Sendable ([String]) -> Void)?

    public init(root: URL, interval: TimeInterval = 2) {
        self.root = root
        self.interval = interval
        snapshot = Self.fingerprint(root)
    }

    public func start() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + interval, repeating: interval)
        t.setEventHandler { [weak self] in self?.check() }
        t.resume()
        timer = t
    }

    public func stop() { timer?.cancel(); timer = nil }

    /// Compares the folder with the last look and reports changed paths. Public for tests and "Sync now".
    @discardableResult
    public func check() -> [String] {
        let now = Self.fingerprint(root)
        let changed = Set(now.keys).union(snapshot.keys).filter { now[$0] != snapshot[$0] }.sorted()
        snapshot = now
        if !changed.isEmpty { onChange?(changed) }
        return changed
    }

    /// Takes the folder as it is now as the last look, without reporting anything, so the app's own
    /// saves don't come back as changes. Runs on the watcher's queue, after any check in progress.
    public func resync() {
        queue.async { [weak self] in
            guard let self else { return }
            self.snapshot = Self.fingerprint(self.root)
        }
    }

    public var isReachable: Bool { FileManager.default.fileExists(atPath: root.path) }

    /// The changed paths that the library loads: commands, decks, surfaces, themes, packs, triggers and
    /// label fixes. Other files there, such as pinned presets or the trust list, are left out.
    public static func libraryChanges(_ changed: [String]) -> [String] {
        let folders: Set<String> = ["commands", "decks", "surfaces", "themes", "packs"]
        let files: Set<String> = ["triggers.json", "fixes.json"]
        return changed.filter { path in
            let parts = path.split(separator: "/").map(String.init)
            guard let first = parts.first else { return false }
            return parts.count == 1 ? files.contains(first) : folders.contains(first)
        }
    }

    /// A short line for a change found on disk: the one file's name, or how many files.
    public static func describe(_ changed: [String]) -> String {
        if changed.count == 1, let one = changed.first {
            return "Reloaded \((one as NSString).lastPathComponent), changed outside SonicFlow."
        }
        return "Reloaded \(changed.count) files changed outside SonicFlow."
    }

    static func fingerprint(_ input: URL) -> [String: String] {
        let root = input.resolvingSymlinksInPath()
        var out: [String: String] = [:]
        guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey], options: [.skipsHiddenFiles]) else { return out }
        for case let url as URL in e {
            let v = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isDirectoryKey])
            if v?.isDirectory == true { continue }
            let rel = String(url.resolvingSymlinksInPath().path.dropFirst(root.path.count))
            out[rel] = "\(v?.fileSize ?? 0)-\(v?.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        }
        return out
    }
}

// MARK: Git

/// Git sync: pull on a timer, push on save. Uses the git command line, so the user's existing credentials,
/// SSH keys and credential helpers work. Conflicting edits keep both versions.
public final class GitSync: @unchecked Sendable {
    public let repo: URL
    public var branch: String
    public var author: String
    public var macName: String
    public var gitPath: String

    public init(repo: URL, branch: String = "main", author: String, macName: String, gitPath: String = "/usr/bin/git") {
        self.repo = repo; self.branch = branch; self.author = author; self.macName = macName; self.gitPath = gitPath
    }

    @discardableResult
    func git(_ args: [String], allowFailure: Bool = false) throws -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: gitPath)
        p.arguments = ["-C", repo.path] + args
        var env = ProcessInfo.processInfo.environment
        env["GIT_TERMINAL_PROMPT"] = "0"
        env["GIT_AUTHOR_NAME"] = author; env["GIT_COMMITTER_NAME"] = author
        env["GIT_AUTHOR_EMAIL"] = env["GIT_AUTHOR_EMAIL"] ?? "\(macName.filter { $0.isLetter || $0.isNumber })@sonicflow.local"
        env["GIT_COMMITTER_EMAIL"] = env["GIT_AUTHOR_EMAIL"]
        p.environment = env
        let out = Pipe(); p.standardOutput = out; p.standardError = out
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let text = String(decoding: data, as: UTF8.self)
        if p.terminationStatus != 0 && !allowFailure { throw GitError.failed(args.first ?? "git", text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return text
    }

    public enum GitError: Error, LocalizedError, Equatable {
        case failed(String, String)
        case offline(String)
        public var errorDescription: String? {
            switch self {
            case .failed(let cmd, let out): return "git \(cmd) failed: \(out)"
            case .offline(let out): return "Can't reach the repository. Changes will sync when the connection returns. (\(out))"
            }
        }
    }

    public static func clone(remote: String, branch: String, into dir: URL, gitPath: String = "/usr/bin/git") throws -> GitSync {
        try FileManager.default.createDirectory(at: dir.deletingLastPathComponent(), withIntermediateDirectories: true)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: gitPath)
        p.arguments = ["clone", "--branch", branch, remote, dir.path]
        p.environment = ProcessInfo.processInfo.environment.merging(["GIT_TERMINAL_PROMPT": "0"]) { _, b in b }
        let pipe = Pipe(); p.standardOutput = pipe; p.standardError = pipe
        try p.run(); p.waitUntilExit()
        if p.terminationStatus != 0 {
            throw GitError.failed("clone", String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
        }
        return GitSync(repo: dir, branch: branch, author: NSUserName(), macName: ProcessInfo.processInfo.hostName, gitPath: gitPath)
    }

    /// Triggers and secrets never sync.
    public func ensureIgnoreFile() throws {
        let url = repo.appendingPathComponent(".gitignore")
        let needed = ["triggers.json", "*.local.json", "trust.json", ".DS_Store"]
        var lines = ((try? String(contentsOf: url, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
        let missing = needed.filter { !lines.contains($0) }
        guard !missing.isEmpty else { return }
        lines += missing
        try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    /// Commits local changes, pulls, keeps both sides of any conflict, then pushes.
    /// Returns the number of files that conflicted.
    @discardableResult
    public func sync(message: String? = nil) throws -> Int {
        try ensureIgnoreFile()
        try commitLocal(message: message)
        var conflicts = 0
        let fetch = try git(["fetch", "origin", branch], allowFailure: true)
        if fetch.contains("Could not resolve host") || fetch.contains("unable to access") || fetch.contains("Could not read from remote") {
            throw GitError.offline(fetch.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let hasRemoteBranch = !(try git(["rev-parse", "--verify", "--quiet", "origin/\(branch)"], allowFailure: true)).isEmpty
        if hasRemoteBranch {
            let merge = try git(["merge", "--no-edit", "origin/\(branch)"], allowFailure: true)
            if merge.contains("CONFLICT") {
                let files = try git(["diff", "--name-only", "--diff-filter=U"]).split(separator: "\n").map(String.init)
                for f in files {
                    let path = repo.appendingPathComponent(f)
                    let ours = try git(["show", ":2:\(f)"], allowFailure: true)
                    let theirs = try git(["show", ":3:\(f)"], allowFailure: true)
                    try ours.write(to: path, atomically: true, encoding: .utf8)
                    if !theirs.isEmpty {
                        let copy = ConflictDetector.conflictCopyURL(for: path, mac: "remote")
                        try theirs.write(to: copy, atomically: true, encoding: .utf8)
                    }
                    conflicts += 1
                }
                try git(["add", "-A"])
                try git(["commit", "--no-edit", "-m", "Keep both versions of \(conflicts) conflicting file(s) from \(macName)"])
            }
        }
        let push = try git(["push", "origin", "HEAD:\(branch)"], allowFailure: true)
        if push.contains("Could not resolve host") || push.contains("unable to access") { throw GitError.offline(push) }
        if push.contains("rejected") || push.contains("error:") { throw GitError.failed("push", push) }
        return conflicts
    }

    public func commitLocal(message: String? = nil) throws {
        let status = try git(["status", "--porcelain"])
        guard !status.isEmpty else { return }
        try git(["add", "-A"])
        try git(["commit", "-m", message ?? "Changes from \(author) on \(macName)"])
    }

    /// Full history of one file, newest first, for one-click restore.
    public func history(of relativePath: String, limit: Int = 50) throws -> [(hash: String, author: String, date: String, subject: String)] {
        try git(["log", "-n", "\(limit)", "--format=%H%x1f%an%x1f%aI%x1f%s", "--", relativePath])
            .split(separator: "\n").map { l in
                let p = l.split(separator: "\u{1f}", omittingEmptySubsequences: false).map(String.init)
                return (p[0], p.count > 1 ? p[1] : "", p.count > 2 ? p[2] : "", p.count > 3 ? p[3] : "")
            }
    }

    public func restore(_ relativePath: String, to hash: String) throws {
        try git(["checkout", hash, "--", relativePath])
        try commitLocal(message: "Restore \(relativePath) to \(hash.prefix(7))")
    }
}

// MARK: Invites

/// Joining a team: open an invite file or scan a QR code that carries the library location.
public struct TeamInvite: Codable, Hashable, Sendable {
    public var team: String
    public var method: TeamConfig.Method
    /// Shared folder path (may use ~), or nil for git.
    public var path: String?
    public var gitRemote: String?
    public var gitBranch: String?
    public var role: TeamConfig.Role
    public var invitedBy: String?

    public init(team: String, method: TeamConfig.Method, path: String? = nil, gitRemote: String? = nil, gitBranch: String? = nil,
                role: TeamConfig.Role = .member, invitedBy: String? = nil) {
        self.team = team; self.method = method; self.path = path; self.gitRemote = gitRemote; self.gitBranch = gitBranch
        self.role = role; self.invitedBy = invitedBy
    }

    public static let fileExtension = "sonicflowinvite"
    static let codePrefix = "SF1-"

    /// A paste-able code: SF1- then base64url JSON.
    public var code: String {
        let data = (try? JSONEncoder.iso.encode(self)) ?? Data()
        return Self.codePrefix + data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    public init(code: String) throws {
        var s = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.hasPrefix(Self.codePrefix) else { throw FormatError.invalid("That isn't an invite code. Codes start with \(Self.codePrefix)") }
        s = String(s.dropFirst(Self.codePrefix.count)).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s += "=" }
        guard let data = Data(base64Encoded: s) else { throw FormatError.invalid("The invite code is damaged. Ask for a new one.") }
        self = try JSONDecoder.iso.decode(TeamInvite.self, from: data)
    }

    /// The team config this Mac saves after joining. Git libraries clone under the app's teams folder.
    public func config(libraryRoot: URL) -> TeamConfig {
        let path = method == .git ? libraryRoot.appendingPathComponent("teams/\(team)").path : (path ?? "")
        return TeamConfig(name: team, path: path, method: method, role: role, gitRemote: gitRemote, gitBranch: gitBranch)
    }
}
