import XCTest
import Engine
import Server
@testable import Core

final class NullHost: AutomationHost, @unchecked Sendable {
    func prompt(_ input: CommandInput, commandName: String) async throws -> JSONValue { input.defaultValue ?? "" }
}

final class CoreTests: XCTestCase {
    var dirs: [URL] = []
    func tempDir() -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("core-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        dirs.append(u); return u
    }
    override func tearDown() { dirs.forEach { try? FileManager.default.removeItem(at: $0) } }

    func testPackRoundTripIncludesDependenciesAndFlagsReview() async throws {
        let a = try Workspace(root: tempDir(), host: NullHost())
        let cleanup = Command(id: "cleanup", name: "Cleanup", steps: [Step(action: "system.log", ["message": "x"])])
        let helper = Command(id: "helper", name: "Helper", steps: [Step(action: "system.shell", ["command": "echo hi"])])
        let main = Command(id: "main", name: "Main", steps: [Step(action: "flow.runCommand", ["command": "helper"])], onError: .cleanup(commandID: "cleanup"))
        for c in [cleanup, helper, main] { _ = try a.library.save(c) }
        _ = try a.library.save(Deck(id: "d1", name: "Mix", rows: 1, columns: 2, buttons: [DeckButton(position: 0, label: "Main", commandID: "main")]))
        a.library.reload()

        let file = tempDir().appendingPathComponent("mix.\(PackIO.fileExtension)")
        try await PackIO.export(manifest: PackManifest(id: "mix-pack", name: "Mix pack"), commandIDs: [], deckIDs: ["d1"], from: a.library, to: file)

        let b = try Workspace(root: tempDir(), host: NullHost())
        let preview = try await PackIO.preview(file, library: b.library)
        XCTAssertEqual(Set(preview.commands.map(\.id)), ["main", "helper", "cleanup"])
        XCTAssertEqual(preview.decks.map(\.id), ["d1"])
        XCTAssertEqual(preview.manifest.permissions, ["shell"])
        XCTAssertEqual(preview.permissions, ["shell"])
        XCTAssertTrue(preview.warnings.isEmpty)
        try PackIO.install(preview, into: b.library)
        XCTAssertNotNil(b.library.deck("d1"))
        XCTAssertTrue(b.library.needsReview(b.library.command("helper")!), "shell commands from packs need review")
        XCTAssertFalse(b.library.needsReview(b.library.command("cleanup")!))

        // Running an unreviewed shell command stops before doing anything.
        let r = await b.engine.run(commandID: "helper")
        XCTAssertEqual(r.status, .failed)
        XCTAssertEqual(r.headline, "Didn't start")
        try b.library.approve(b.library.command("helper")!)
        let r2 = await b.engine.run(commandID: "helper")
        XCTAssertEqual(r2.status, .passed)

        // Re-import is an update.
        let again = try await PackIO.preview(file, library: b.library)
        XCTAssertEqual(Set(again.updates), ["main", "helper", "cleanup"])
    }

    func testSnapshotOrdersDecksAndShowsRunningState() throws {
        let w = try Workspace(root: tempDir(), host: NullHost())
        _ = try w.library.save(Deck(id: "b", name: "Zed", rows: 1, columns: 1, buttons: []))
        _ = try w.library.save(Deck(id: "a", name: "Alpha", rows: 1, columns: 1, buttons: [DeckButton(position: 0, label: "Go", commandID: "c")]))
        _ = try w.library.save(Deck(id: "s", name: "Sub", rows: 1, columns: 1, buttons: [], parentID: "a"))
        w.reload()
        var snap = w.snapshot()
        XCTAssertEqual(snap.decks.map(\.id), ["a", "b", "s"], "top level first, sub-decks last")
        XCTAssertEqual(snap.activeDeckID, "a")
        XCTAssertEqual(snap.theme["accent"], "#F2A93B")
        w.engine.setState("command.c.running", true)
        snap = w.snapshot()
        XCTAssertEqual(snap.decks[0].buttons[0].active, true)
    }
}
