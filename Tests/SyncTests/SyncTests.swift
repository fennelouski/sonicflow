import XCTest
import Engine
@testable import Sync

final class SyncTests: XCTestCase {
    func tmp() -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("sync-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    func testConflictNamesFromEveryProvider() {
        XCTAssertEqual(ConflictDetector.originalName(for: "C1.conflict-RoomB-20260101T1200.json")?.0, "C1.json")
        XCTAssertEqual(ConflictDetector.originalName(for: "C1.conflict-RoomB-20260101T1200.json")?.1, "RoomB")
        let dropbox = ConflictDetector.originalName(for: "C1 (Jeremy's conflicted copy 2026-01-01).json")
        XCTAssertEqual(dropbox?.0, "C1.json"); XCTAssertEqual(dropbox?.1, "Jeremy")
        XCTAssertEqual(ConflictDetector.originalName(for: "C1 (1).json")?.0, "C1.json")
        XCTAssertEqual(ConflictDetector.originalName(for: "C1 2.js")?.0, "C1.js")
        XCTAssertNil(ConflictDetector.originalName(for: "C1.json"))
        XCTAssertNil(ConflictDetector.originalName(for: "notes 2.txt"))
    }

    func testScanAndResolve() throws {
        let root = tmp()
        let cmds = root.appendingPathComponent("commands")
        try FileManager.default.createDirectory(at: cmds, withIntermediateDirectories: true)
        try "mine".write(to: cmds.appendingPathComponent("V.json"), atomically: true, encoding: .utf8)
        let copy = ConflictDetector.conflictCopyURL(for: cmds.appendingPathComponent("V.json"), mac: "Room B")
        try "theirs".write(to: copy, atomically: true, encoding: .utf8)
        try "lonely".write(to: cmds.appendingPathComponent("Orphan 2.json"), atomically: true, encoding: .utf8)
        let found = ConflictDetector.scan(root)
        XCTAssertEqual(found.count, 1)
        XCTAssertEqual(found[0].otherSource, "RoomB")
        try ConflictDetector.resolve(found[0], .keepTheirs)
        XCTAssertEqual(try String(contentsOf: cmds.appendingPathComponent("V.json"), encoding: .utf8), "theirs")
        XCTAssertTrue(ConflictDetector.scan(root).isEmpty)
    }

    func testConflictCopiesAreNotLoadedAsCommands() throws {
        let root = tmp()
        let lib = Library(root: root)
        try lib.ensureLayout()
        let url = try lib.save(Command(id: "V", name: "New vocal track"))
        try FileManager.default.copyItem(at: url, to: ConflictDetector.conflictCopyURL(for: url, mac: "B"))
        lib.reload()
        XCTAssertEqual(lib.commands.count, 1)
        XCTAssertTrue(lib.loadErrors.isEmpty)
    }

    func testFolderWatcherSeesChanges() throws {
        let root = tmp()
        let w = FolderWatcher(root: root)
        XCTAssertEqual(w.check(), [])
        try "x".write(to: root.appendingPathComponent("a.json"), atomically: true, encoding: .utf8)
        XCTAssertEqual(w.check(), ["/a.json"])
        XCTAssertEqual(w.check(), [])
    }

    func testInviteCodeRoundTrip() throws {
        let invite = TeamInvite(team: "Recording Studio Loser", method: .git, gitRemote: "git@github.com:loser/library.git", gitBranch: "main", role: .editor, invitedBy: "Nathan")
        let code = invite.code
        XCTAssertTrue(code.hasPrefix("SF1-"))
        XCTAssertFalse(code.contains("/") || code.contains("+") || code.contains("="))
        XCTAssertEqual(try TeamInvite(code: code), invite)
        XCTAssertThrowsError(try TeamInvite(code: "hello"))
        let cfg = invite.config(libraryRoot: URL(fileURLWithPath: "/lib"))
        XCTAssertEqual(cfg.path, "/lib/teams/Recording Studio Loser")
        XCTAssertEqual(cfg.role, .editor)
    }

    /// Two Macs edit the same command; both versions survive and the conflict is flagged.
    func testGitSyncKeepsBothVersions() throws {
        guard FileManager.default.fileExists(atPath: "/usr/bin/git") else { throw XCTSkip("git not installed") }
        let base = tmp()
        let remote = base.appendingPathComponent("remote.git")
        let run = { (args: [String], dir: URL) in
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/git"); p.arguments = args; p.currentDirectoryURL = dir
            p.standardOutput = Pipe(); p.standardError = Pipe(); try p.run(); p.waitUntilExit()
        }
        try run(["init", "--bare", "-b", "main", remote.path], base)
        let a = base.appendingPathComponent("a"), b = base.appendingPathComponent("b")
        try run(["clone", remote.path, a.path], base)
        try run(["checkout", "-b", "main"], a)
        let syncA = GitSync(repo: a, author: "Nathan", macName: "Room A")
        try FileManager.default.createDirectory(at: a.appendingPathComponent("commands"), withIntermediateDirectories: true)
        try "v1".write(to: a.appendingPathComponent("commands/V.json"), atomically: true, encoding: .utf8)
        try "per mac".write(to: a.appendingPathComponent("triggers.json"), atomically: true, encoding: .utf8)
        XCTAssertEqual(try syncA.sync(), 0)

        let syncB = try GitSync.clone(remote: remote.path, branch: "main", into: b)
        syncB.author = "Jeremy"; syncB.macName = "Room B"
        XCTAssertFalse(FileManager.default.fileExists(atPath: b.appendingPathComponent("triggers.json").path), "triggers never sync")

        try "from A".write(to: a.appendingPathComponent("commands/V.json"), atomically: true, encoding: .utf8)
        try syncA.sync()
        try "from B".write(to: b.appendingPathComponent("commands/V.json"), atomically: true, encoding: .utf8)
        XCTAssertEqual(try syncB.sync(), 1)

        XCTAssertEqual(try String(contentsOf: b.appendingPathComponent("commands/V.json"), encoding: .utf8), "from B")
        let conflicts = ConflictDetector.scan(b)
        XCTAssertEqual(conflicts.count, 1)
        XCTAssertEqual(try String(contentsOf: conflicts[0].other, encoding: .utf8), "from A")
        XCTAssertGreaterThanOrEqual(try syncB.history(of: "commands/V.json").count, 2)
    }
}
