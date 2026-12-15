import XCTest
import Engine
import Server
@testable import Core
import Actions
import Triggers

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

    func testTheMacsOwnListenerIsLoopbackAndFollowsTheServer() throws {
        let w = try Workspace(root: tempDir(), host: NullHost())
        XCTAssertThrowsError(try w.startLocalSurfaceListener(), "nothing to serve until the server is on")
        let web = tempDir()
        try "<html>surface</html>".write(to: web.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
        let main = try w.startSurfaceServer(port: 0, webRoot: web, bindAddress: "127.0.0.1")
        let local = try w.startLocalSurfaceListener()
        XCTAssertNotEqual(local, main)
        XCTAssertEqual(try w.startLocalSurfaceListener(), local, "started once")
        w.stopSurfaceServer()
        XCTAssertNil(w.localSurfacePort, "stops with the server")

        // A preferred port is used when free; when it's taken, any free port.
        _ = try w.startSurfaceServer(port: 0, webRoot: web, bindAddress: "127.0.0.1")
        let taken = try w.startLocalSurfaceListener(preferredPort: 0)
        let other = try Workspace(root: tempDir(), host: NullHost())
        _ = try other.startSurfaceServer(port: 0, webRoot: web, bindAddress: "127.0.0.1")
        let fallback = try other.startLocalSurfaceListener(preferredPort: taken)
        XCTAssertNotEqual(fallback, taken)
        other.stopSurfaceServer()
        w.stopSurfaceServer()
        let again = try Workspace(root: tempDir(), host: NullHost())
        _ = try again.startSurfaceServer(port: 0, webRoot: web, bindAddress: "127.0.0.1")
        XCTAssertEqual(try again.startLocalSurfaceListener(preferredPort: taken), taken, "free again, so it's reused")
        again.stopSurfaceServer()
    }

    func testPacksCarrySurfacesAndTheirCommands() async throws {
        let a = try Workspace(root: tempDir(), host: NullHost())
        _ = try a.library.save(Command(id: "loop", name: "Loop", steps: [Step(action: "system.log", ["message": "x"])]))
        _ = try a.library.save(Surface(id: "booth", name: "Booth", items: [SurfaceItem(kind: .button, label: "Loop", commandID: "loop"),
                                                                          SurfaceItem(kind: .label, label: "Talkback")]))
        a.library.reload()
        let file = tempDir().appendingPathComponent("booth.\(PackIO.fileExtension)")
        try await PackIO.export(manifest: PackManifest(id: "booth-pack", name: "Booth"), commandIDs: [], deckIDs: [], surfaceIDs: ["booth"], from: a.library, to: file)

        let b = try Workspace(root: tempDir(), host: NullHost())
        let preview = try await PackIO.preview(file, library: b.library)
        XCTAssertEqual(preview.surfaces.map(\.id), ["booth"])
        XCTAssertEqual(preview.commands.map(\.id), ["loop"])
        XCTAssertTrue(preview.warnings.isEmpty, preview.warnings.joined())
        try PackIO.install(preview, into: b.library)
        b.reload()
        XCTAssertEqual(b.library.surfaces["booth"]?.value.items.count, 2)
    }

    func testPackPreviewWarnsAboutSurfaceKeysWithNoCommand() async throws {
        let a = try Workspace(root: tempDir(), host: NullHost())
        _ = try a.library.save(Command(id: "loop", name: "Loop", steps: [Step(action: "system.log", ["message": "x"])]))
        _ = try a.library.save(Surface(id: "booth", name: "Booth", items: [SurfaceItem(kind: .button, label: "Loop", commandID: "loop")]))
        a.library.reload()
        let file = tempDir().appendingPathComponent("booth.\(PackIO.fileExtension)")
        try await PackIO.export(manifest: PackManifest(id: "booth-pack", name: "Booth"), commandIDs: [], deckIDs: [], surfaceIDs: ["booth"], from: a.library, to: file)
        // Take the command out of the file's folder by previewing, deleting it, and previewing the folder again.
        let b = try Workspace(root: tempDir(), host: NullHost())
        let first = try await PackIO.preview(file, library: b.library)
        try FileManager.default.removeItem(at: first.folder.appendingPathComponent("commands"))
        let second = try await PackIO.preview(first.folder, library: b.library)
        XCTAssertTrue(second.warnings.contains { $0.contains("Booth surface") && $0.contains("loop") }, second.warnings.joined())
    }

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

    func testPacksCarryLabelFixes() async throws {
        let a = try Workspace(root: tempDir(), host: NullHost())
        var c = Command(id: "join", name: "Join", steps: [Step(action: "menu.click", ["path": ["Edit", "Bounce or Join", "Join"]])])
        c.app = "com.apple.logic10"
        _ = try a.library.save(c)
        try #"[{"app":"com.apple.logic10","versions":"<12","from":"Bounce or Join","to":"Bounce and Join"},{"app":"com.avid.ProTools","from":"x","to":"y"}]"#
            .write(to: a.library.personalURL.appendingPathComponent("fixes.json"), atomically: true, encoding: .utf8)
        a.library.reload()

        let file = tempDir().appendingPathComponent("logic.\(PackIO.fileExtension)")
        try await PackIO.export(manifest: PackManifest(id: "logic", name: "Logic"), commandIDs: ["join"], deckIDs: [], from: a.library, to: file)
        let b = try Workspace(root: tempDir(), host: NullHost())
        let preview = try await PackIO.preview(file, library: b.library)
        XCTAssertEqual(preview.fixes.map(\.to), ["Bounce and Join"], "only fixes for the exported commands' apps")
        try PackIO.install(preview, into: b.library)
        XCTAssertEqual(b.engine.labelFixes().map(\.from), ["Bounce or Join"])
    }

    func testSnapshotIconsStayInsideTheLibraryAndFailedKeysAreMarked() throws {
        let root = try tempDir()
        let w = try Workspace(root: root, host: NullHost())
        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")!
        try FileManager.default.createDirectory(at: root.appendingPathComponent("personal/icons"), withIntermediateDirectories: true)
        try png.write(to: root.appendingPathComponent("personal/icons/logo.png"))
        let outside = try tempDir().appendingPathComponent("x.png")
        try png.write(to: outside)
        XCTAssertNotNil(Workspace.iconFile("personal/icons/logo.png", libraryRoot: root))
        XCTAssertNil(Workspace.iconFile(outside.path, libraryRoot: root), "absolute paths outside the library")
        XCTAssertNil(Workspace.iconFile("../" + outside.lastPathComponent, libraryRoot: root.appendingPathComponent("personal")))
        XCTAssertNil(Workspace.iconFile("personal/triggers.json", libraryRoot: root), "only images")

        w.renderSymbol = { $0 == "sf:play.fill" ? png : nil }
        let deck = Deck(id: "d", name: "D", buttons: [DeckButton(position: 0, label: "Logo", commandID: "c#p", icon: "personal/icons/logo.png"),
                                                      DeckButton(position: 1, label: "Play", icon: "sf:play.fill"),
                                                      DeckButton(position: 2, label: "Nope", icon: "sf:no.such.symbol"),
                                                      DeckButton(position: 3, label: "Out", icon: outside.path)])
        _ = try w.library.save(deck)
        w.reload()
        w.engine.setState("command.c.failed", true)
        let snap = w.snapshot()
        XCTAssertEqual(Set((snap.icons ?? [:]).keys), ["personal/icons/logo.png", "sf:play.fill"])
        XCTAssertTrue(snap.icons?["personal/icons/logo.png"]?.hasPrefix("data:image/png;base64,") ?? false)
        let keys = try XCTUnwrap(snap.decks.first { $0.id == "d" }).buttons
        XCTAssertEqual(keys.first { $0.position == 0 }?.failed, true)
        XCTAssertNil(keys.first { $0.position == 0 }?.color, "a failed key keeps its own color; phones outline it")
        XCTAssertNil(keys.first { $0.position == 1 }?.failed)
    }

    func testPhonesGetDeckAppsTheWorkingAppAndRunningByCommandID() throws {
        let w = try Workspace(root: tempDir(), host: NullHost())
        _ = try w.library.save(Deck(id: "pt", name: "Tracking", app: "com.avid.ProTools",
                                    buttons: [DeckButton(position: 0, label: "Go", commandID: "go#fast"), DeckButton(position: 1, label: "Go", commandID: "other")]))
        _ = try w.library.save(Deck(id: "any", name: "Utilities"))
        var hidden = Deck(id: "mac", name: "Mac only"); hidden.showOnPhones = false
        _ = try w.library.save(hidden)
        _ = try w.library.save(Deck(id: "mac-sub", name: "Under it", parentID: "mac"))
        w.reload()
        w.engine.setState("command.go.running", true)
        var snap = w.snapshot()
        XCTAssertEqual(Set(snap.decks.map(\.id)), ["pt", "any"], "a deck set not to show on phones, and its sub-decks, stay on the Mac")
        let pt = try XCTUnwrap(snap.decks.first { $0.id == "pt" })
        XCTAssertEqual(pt.app, "com.avid.ProTools")
        XCTAssertEqual(pt.appName, "Pro Tools")
        XCTAssertNil(snap.decks.first { $0.id == "any" }?.app)
        XCTAssertEqual(pt.buttons.map(\.running), [true, nil], "a preset key lights; another key with the same label doesn't")
        XCTAssertNil(snap.workingApp)
        w.workingApp = "com.avid.ProTools"
        snap = w.snapshot()
        XCTAssertEqual(snap.workingApp, "com.avid.ProTools")
        w.workingApp = "com.apple.logic10"
        XCTAssertNil(w.snapshot().workingApp, "an app with no decks on phones leaves every deck a tab")
    }

    func testDesignedSurfacesReachPhonesAndFadersRunTheirCommand() async throws {
        let w = try Workspace(root: tempDir(), host: NullHost())
        _ = try w.library.save(Command(id: "level", name: "Level", steps: [Step(action: "state.set", ["key": "level", "value": "{{surfaceValue127}}"])]))
        _ = try w.library.save(Command(id: "rec", name: "Rec", steps: [Step(action: "state.set", ["key": "pressed", "value": "yes"])]))
        var s = Surface(id: "s", name: "Mix")
        s.items = [
            SurfaceItem(id: "g", kind: .group, x: 8, y: 8, width: 200, height: 300, label: "Strip"),
            SurfaceItem(id: "f", kind: .fader, x: 16, y: 40, width: 72, height: 256, label: "Vol", commandID: "level"),
            SurfaceItem(id: "b", kind: .button, x: 104, y: 40, width: 88, height: 88, label: "Rec", commandID: "rec",
                        stateRules: [StateRule(key: "armed", equals: true, color: "#FF0000")]),
        ]
        _ = try w.library.save(s)
        _ = try w.library.save(Surface(id: "tabs", name: "Tabs only", deckIDs: []))
        w.reload()
        w.engine.setState("armed", true)
        var snap = w.snapshot()
        XCTAssertEqual(snap.surfaces?.map(\.id), ["s"], "a surface without a layout stays as deck tabs")
        let view = try XCTUnwrap(snap.surfaces?.first)
        XCTAssertEqual(view.items.map(\.id), ["g", "f", "b"], "groups first, so they're drawn behind")
        XCTAssertEqual(view.items.first { $0.id == "b" }?.color, "#FF0000")
        XCTAssertEqual(view.items.first { $0.id == "b" }?.active, true)
        XCTAssertEqual(view.width, SurfaceDevice.phone.size.width)

        let phone = PairedDevice(id: "p", name: "iPhone", tokenHash: "", pairedAt: Date())
        w.moveFader(surfaceID: "s", itemID: "f", value: 0.5, device: phone)
        w.pressItem(surfaceID: "s", itemID: "b", device: phone)
        w.moveFader(surfaceID: "s", itemID: "nope", value: 1, device: phone)
        for _ in 0..<100 where w.engine.state["level"] == nil || w.engine.state["pressed"] == nil { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(w.engine.state["level"]?.doubleValue ?? w.engine.state["level"].flatMap { Double($0.stringValue ?? "") }, 64)
        XCTAssertEqual(w.engine.state["pressed"]?.stringValue, "yes")
        snap = w.snapshot()
        XCTAssertEqual(snap.surfaces?.first?.items.first { $0.id == "f" }?.value, 0.5, "every phone sees the fader where it was left")
    }

    func testFaderValueKeyAndReleaseCommand() async throws {
        let w = try Workspace(root: tempDir(), host: NullHost())
        _ = try w.library.save(Command(id: "level", name: "Level", steps: [Step(action: "state.set", ["key": "moving", "value": "{{surfaceValue127}}"])]))
        _ = try w.library.save(Command(id: "write", name: "Write", steps: [Step(action: "state.set", ["key": "written", "value": "{{surfaceValue127}}"])]))
        _ = try w.library.save(Command(id: "jogged", name: "Jogged", steps: [Step(action: "state.set", ["key": "total", "value": "{{surfaceDelta127}}"])]))
        var s = Surface(id: "s", name: "Mix")
        s.items = [
            SurfaceItem(id: "f", kind: .fader, x: 16, y: 40, width: 72, height: 256, label: "Vox", commandID: "level",
                        releaseCommandID: "write", valueKey: "mix.vox"),
            SurfaceItem(id: "j", kind: .fader, x: 100, y: 40, width: 200, height: 64, label: "Jog", commandID: "level",
                        relative: true, releaseCommandID: "jogged"),
        ]
        _ = try w.library.save(s)
        w.reload()
        XCTAssertTrue(s.problems(commandExists: { ["level", "write", "jogged"].contains($0) }).isEmpty)

        // A script that sets the value key moves the fader on every phone; out-of-range values are clamped.
        w.engine.setState("mix.vox", .number(0.25))
        var f = try XCTUnwrap(w.snapshot().surfaces?.first?.items.first { $0.id == "f" })
        XCTAssertEqual(f.value, 0.25)
        XCTAssertEqual(f.release, true)
        w.engine.setState("mix.vox", .number(4))
        f = try XCTUnwrap(w.snapshot().surfaces?.first?.items.first { $0.id == "f" })
        XCTAssertEqual(f.value, 1)

        // A move writes the value key, not surface.s.f; letting go runs the release command with the final value.
        let phone = PairedDevice(id: "p", name: "iPhone", tokenHash: "", pairedAt: Date())
        w.moveFader(surfaceID: "s", itemID: "f", value: 0.5, device: phone)
        XCTAssertEqual(w.engine.state["mix.vox"]?.doubleValue, 0.5)
        XCTAssertNil(w.engine.state["surface.s.f"])
        w.releaseFader(surfaceID: "s", itemID: "f", total: nil, device: phone)
        w.releaseFader(surfaceID: "s", itemID: "j", total: -0.5, device: phone)
        for _ in 0..<100 where w.engine.state["written"] == nil || w.engine.state["total"] == nil { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(w.engine.state["written"]?.doubleValue, 64)
        XCTAssertEqual(w.engine.state["total"]?.doubleValue, -63, "a relative fader's release gets how far the whole drag went")

        // Lint flags a release command that isn't there and a value key with spaces.
        var bad = s
        bad.items[0].releaseCommandID = "gone"
        bad.items[0].valueKey = "mix vox"
        let problems = bad.problems(commandExists: { $0 != "gone" })
        XCTAssertTrue(problems.contains("\"Vox\" runs gone when let go, which isn't in the library."), "\(problems)")
        XCTAssertTrue(problems.contains { $0.contains("isn't a usable state key") }, "\(problems)")
    }

    func testRelativeFaderWaitsForItsRunAndAddsUpSteps() async throws {
        let w = try Workspace(root: tempDir(), host: NullHost())
        // A slow command: each run takes 400 ms, far longer than the gate window.
        _ = try w.library.save(Command(id: "nudge", name: "Nudge", steps: [Step(action: "wait.time", ["ms": .number(400)]),
                                                                         Step(action: "state.set", ["key": "last", "value": "{{surfaceSteps}}"])]))
        var s = Surface(id: "s", name: "Edit")
        s.items = [SurfaceItem(id: "j", kind: .fader, x: 16, y: 40, width: 300, height: 64, label: "Nudge", commandID: "nudge", relative: true)]
        s.items[0].stepsPerTravel = 16
        _ = try w.library.save(s)
        w.reload()
        let phone = PairedDevice(id: "p", name: "iPhone", tokenHash: "", pairedAt: Date())
        // Ten moves of 1/16 over 200 ms: the first runs at once, the other nine wait for it and run as one.
        for _ in 0..<10 {
            w.nudgeFader(surfaceID: "s", itemID: "j", delta: 0.0625, device: phone)
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        for _ in 0..<150 where w.engine.state["last"]?.doubleValue != 9 { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(w.engine.state["last"]?.doubleValue, 9, "the second run gets all nine waiting moves as 9 steps")
        try await Task.sleep(nanoseconds: 600_000_000)
        XCTAssertEqual(w.engine.state["last"]?.doubleValue, 9, "and no third run follows")
    }

    func testTextFieldRunsItsCommandWithWhatWasTyped() async throws {
        let w = try Workspace(root: tempDir(), host: NullHost())
        _ = try w.library.save(Command(id: "bar", name: "Go to bar", steps: [Step(action: "state.set", ["key": "went", "value": "{{surfaceText}}"])]))
        var s = Surface(id: "s", name: "Edit")
        s.items = [SurfaceItem(id: "t", kind: .textField, x: 16, y: 40, label: "Bar", commandID: "bar"),
                   SurfaceItem(id: "f", kind: .fader, x: 16, y: 120, label: "Vol", commandID: "bar")]
        s.items[0].keyboard = .number
        _ = try w.library.save(s)
        w.reload()
        XCTAssertEqual(w.snapshot().surfaces?.first?.items.first { $0.id == "t" }?.keyboard, "number")
        let phone = PairedDevice(id: "p", name: "iPhone", tokenHash: "", pairedAt: Date())
        w.submitText(surfaceID: "s", itemID: "t", text: "   ", device: phone)
        w.submitText(surfaceID: "s", itemID: "f", text: "not a text field", device: phone)
        w.submitText(surfaceID: "s", itemID: "t", text: "  12\n", device: phone)
        for _ in 0..<100 where w.engine.state["went"] == nil { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(w.engine.state["went"]?.stringValue, "12", "trimmed, and blank text or other items ran nothing")
        XCTAssertEqual(w.engine.state["surface.s.t"]?.stringValue, "12", "kept for a label to show")
        w.submitText(surfaceID: "s", itemID: "t", text: String(repeating: "x", count: 500), device: phone)
        for _ in 0..<100 where w.engine.state["went"]?.stringValue == "12" { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(w.engine.state["went"]?.stringValue?.count, SurfaceItem.maxTextLength)
        XCTAssertTrue(s.problems(commandExists: { _ in true }).isEmpty, "\(s.problems(commandExists: { _ in true }))")
    }

    func testSurfaceListRowsAndTaps() async throws {
        let w = try Workspace(root: tempDir(), host: NullHost())
        _ = try w.library.save(Command(id: "go", name: "Go to marker", steps: [Step(action: "state.set", ["key": "went", "value": "{{number}}/{{itemTitle}}"])]))
        var s = Surface(id: "s", name: "Markers")
        var list = DeckList(stateKey: "markers", commandID: "go", emptyLabel: "Press Refresh")
        list.selectedKey = "marker"; list.selectedValue = "{{number}}"
        var item = SurfaceItem(id: "m", kind: .list, x: 16, y: 40, label: "Markers")
        item.list = list
        s.items = [item]
        _ = try w.library.save(s)
        w.reload()
        XCTAssertEqual(w.snapshot().surfaces?.first?.items.first?.label, "Press Refresh", "empty, it says what to do")
        w.engine.setState("markers", .array([.object(["title": "Verse", "number": 1]), .object(["title": "Chorus", "number": 2])]))
        w.engine.setState("marker", 2)
        let rows = w.snapshot().surfaces?.first?.items.first?.rows
        XCTAssertEqual(rows?.map(\.title), ["Verse", "Chorus"])
        XCTAssertEqual(rows?.map { $0.selected == true }, [false, true])
        let phone = PairedDevice(id: "p", name: "iPhone", tokenHash: "", pairedAt: Date())
        w.pickRow(surfaceID: "s", itemID: "m", row: 9, device: phone)
        w.pickRow(surfaceID: "s", itemID: "m", row: 1, device: phone)
        for _ in 0..<100 where w.engine.state["went"] == nil { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(w.engine.state["went"]?.stringValue, "2/Chorus", "a row past the end runs nothing")
        XCTAssertTrue(s.problems(commandExists: { _ in true }).isEmpty, "\(s.problems(commandExists: { _ in true }))")
        var broken = s
        broken.items[0].list = DeckList(stateKey: "", commandID: "")
        XCTAssertEqual(broken.problems(commandExists: { _ in true }), ["\"Markers\" has no state key to take its rows from.", "\"Markers\" doesn't run a command yet."])
        // Saved and read back as the library does.
        let data = try JSONEncoder().encode(s)
        XCTAssertEqual(try JSONDecoder().decode(Surface.self, from: data).items.first?.list?.stateKey, "markers")
    }

    func testSurfacePresetsFeedCommandsAndLabels() async throws {
        let w = try Workspace(root: tempDir(), host: NullHost())
        _ = try w.library.save(Command(id: "byp", name: "Bypass", inputs: [CommandInput(key: "insert", type: .number, prompt: "Insert")],
                                       steps: [Step(action: "state.set", ["key": "bypassed", "value": "{{insert}}/{{slot}}"])]))
        var s = Surface(id: "s", name: "Inserts")
        s.items = [SurfaceItem(id: "b", kind: .button, x: 16, y: 40, label: "Bypass {{slot}}", commandID: "byp"),
                   SurfaceItem(id: "l", kind: .label, x: 16, y: 120, label: "On insert {{slot}}")]
        s.presets = [SurfacePreset(name: "Insert A", values: ["insert": .number(1), "slot": "A"]),
                     SurfacePreset(name: "Insert B", values: ["insert": .number(2), "slot": "B"])]
        _ = try w.library.save(s)
        w.reload()
        let view = { w.snapshot().surfaces?.first { $0.id == "s" } }
        XCTAssertEqual(view()?.presets, ["Insert A", "Insert B"])
        XCTAssertEqual(view()?.preset, "Insert A", "the first preset until one is chosen")
        XCTAssertEqual(view()?.items.first { $0.id == "b" }?.label, "Bypass A")
        XCTAssertEqual(view()?.items.first { $0.id == "l" }?.label, "On insert A")

        let phone = PairedDevice(id: "p", name: "iPhone", tokenHash: "", pairedAt: Date())
        w.choosePreset(surfaceID: "s", name: "Insert C", device: phone)
        XCTAssertEqual(view()?.preset, "Insert A", "a name the surface doesn't have is ignored")
        w.choosePreset(surfaceID: "s", name: "Insert B", device: phone)
        XCTAssertEqual(view()?.preset, "Insert B")
        XCTAssertEqual(view()?.items.first { $0.id == "b" }?.label, "Bypass B")

        w.pressItem(surfaceID: "s", itemID: "b", device: phone)
        for _ in 0..<100 where w.engine.state["bypassed"] == nil { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(w.engine.state["bypassed"]?.stringValue, "2/B", "the chosen preset's values are the command's inputs")

        // A surface file with presets reads back the same, and one without stays without.
        let back = try JSONDecoder().decode(Surface.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.presets, s.presets)
        let plain = String(data: try JSONEncoder().encode(Surface(id: "x", name: "X")), encoding: .utf8)!
        XCTAssertFalse(plain.contains("presets"))
    }

    func testListDeckKeysRunWithTheirItemAndMorePagesOn() async throws {
        let w = try Workspace(root: tempDir(), host: NullHost())
        _ = try w.library.save(Command(id: "go", name: "Go to marker", inputs: [CommandInput(key: "item", type: .text, prompt: "Marker")],
                                       steps: [Step(action: "state.set", ["key": "went", "value": "{{item}} #{{itemIndex}}"])]))
        var d = Deck(id: "m", name: "Markers", rows: 1, columns: 3)
        d.list = DeckList(stateKey: "pt.markers", commandID: "go")
        _ = try w.library.save(d)
        w.reload()
        w.engine.setState("pt.markers", .array(["Intro", "Verse", "Chorus", "Bridge"]))
        let view = { w.snapshot().decks.first { $0.id == "m" } }
        XCTAssertEqual(view()?.buttons.map(\.label), ["Intro", "Verse", "More 1/2"])

        let phone = PairedDevice(id: "p", name: "iPhone", tokenHash: "", pairedAt: Date())
        w.press(deckID: "m", position: 1, device: phone)
        for _ in 0..<100 where w.engine.state["went"] == nil { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(w.engine.state["went"]?.stringValue, "Verse #2")

        w.press(deckID: "m", position: 2, device: phone)
        XCTAssertEqual(view()?.buttons.map(\.label), ["Chorus", "Bridge", "More 2/2"])
        w.engine.setState("went", .null)
        w.press(deckID: "m", position: 0, device: phone)
        for _ in 0..<100 where w.engine.state["went"] == .null { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(w.engine.state["went"]?.stringValue, "Chorus #3")
    }

    func testProbesRecordWhatStandInActionsReport() async throws {
        let w = try Workspace(root: tempDir(), host: NullHost())
        // Stand-ins for the Mac's actions: a Playback Engine window and a Window > Configurations menu.
        let engineWindow = UIDumpNode(role: "AXWindow", title: "Playback Engine", children: [
            UIDumpNode(role: "AXPopUpButton", label: "H/W Buffer Size", value: "1024 Samples"),
            UIDumpNode(role: "AXButton", title: "Cancel"), UIDumpNode(role: "AXButton", title: "OK", enabled: false)])
        for name in ["app.activate", "menu.click", "wait.window", "ui.click", "ui.rightClick", "keys.press", "keys.type", "wait.time"] {
            w.registry.register(name) { _, _ in .bool(true) }
        }
        w.registry.register("ui.dump") { step, _ in
            step["window"]?.stringValue == "*" ? .array([engineWindow.json]) : engineWindow.json
        }
        w.registry.register("menu.list") { step, _ in
            let path = step["path"]?.arrayValue?.compactMap(\.stringValue) ?? []
            if path.isEmpty { return .array(["Window > Pro Tools Search", "Setup > Playback Engine..."]) }
            return .array([MenuListing(title: "New Configuration..."), MenuListing(title: "1: Mix", checked: true)].compactMap { try? JSONBridge.toJSON($0) })
        }
        func report(_ id: String) async -> ProbeReport {
            let probe = Probe.named(id)!
            let r = await w.engine.run(probe.command, options: RunOptions(trigger: "Probe", reviewed: true, returnVariables: true))
            XCTAssertEqual(r.status, .passed, "\(id): \(r.failure?.message ?? "")")
            return ProbeReport(probe: probe, variables: r.variables ?? [:])
        }

        let engine = await report("pt-playback-engine")
        XCTAssertEqual(engine.captures.map(\.name), ["playbackEngine"])
        let md = engine.markdown()
        XCTAssertTrue(md.contains("- Window \"Playback Engine\""), md)
        XCTAssertTrue(md.contains("  - PopUpButton desc \"H/W Buffer Size\" = \"1024 Samples\""), md)
        XCTAssertTrue(md.contains("  - Button \"OK\" (disabled)"), md)

        let menus = await report("pt-menus").markdown()
        XCTAssertTrue(menus.contains("- Window > Pro Tools Search"), menus)
        XCTAssertTrue(menus.contains("- ✓ 1: Mix"), menus)

        // Freeze and Commit: the Track menu, the Commit window, and two context menus read as "@menu".
        let commit = await report("pt-freeze-commit")
        XCTAssertEqual(commit.captures.map(\.name), ["trackMenu", "commitWindow", "trackNameMenu", "insertMenu"])

        // Live's track header: the window, then the header's right-click menu.
        let live = await report("live-track-context")
        XCTAssertEqual(live.captures.map(\.name), ["liveWindow", "trackContextMenu"])

        let logic = await report("logic-inspector")
        XCTAssertEqual(logic.captures.map(\.name), ["mainWindow", "trackHeaderMenu"])

        let search = await report("pt-search")
        XCTAssertTrue(search.markdown().contains("### Window 1"), "every window is listed")
        XCTAssertEqual(search.json["captures"]?["searchWindows"]?.arrayValue?.count, 1)

        for p in Probe.all {
            XCTAssertFalse(p.steps.isEmpty, "\(p.id)'s steps read")
            XCTAssertTrue(p.steps.allSatisfy { ActionCatalog.spec($0.action) != nil }, "\(p.id) uses only catalogued actions")
            XCTAssertFalse(p.steps.contains { ["menu.click", "keys.press"].contains($0.action) && ($0["path"]?.arrayValue?.contains("Save") ?? false) })
        }
    }

    func testOSCFeedbackSetsStateKeys() async throws {
        let w = try Workspace(root: tempDir(), host: NullHost())
        let port = Int.random(in: 41000...48000)
        let dir = tempDir().appendingPathComponent("osc-pack")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // A stand-in for Live: counts the subscribe messages it gets.
        final class Count: @unchecked Sendable { let lock = NSLock(); var n = 0
            func add() { lock.lock(); n += 1; lock.unlock() }
            var value: Int { lock.lock(); defer { lock.unlock() }; return n } }
        let subscribed = Count()
        let live = OSCListener(port: 0) { m, _ in if m.address == "/live/song/start_listen/is_playing" { subscribed.add() } }
        try live.start(bindAddress: "127.0.0.1")
        defer { live.stop() }
        var m = PackManifest(id: "osc-pack", name: "OSC pack")
        m.oscFeedback = OSCFeedback(port: port, rules: [.init(address: "/live/song/get/is_playing", key: "live.playing"),
                                                         .init(address: "/live/track/get/volume", key: "live.track.$1.volume")],
                                    subscribe: .init(port: Int(live.boundPort), messages: [.init(address: "/live/song/start_listen/is_playing")],
                                                     resendOn: ["/live/startup"]))
        try JSONEncoder().encode(m).write(to: dir.appendingPathComponent("pack.json"))
        try PackIO.install(try await PackIO.preview(dir, library: w.library), into: w.library)
        w.reload()
        XCTAssertEqual(w.startOSCFeedback(), [])
        defer { w.stopOSCFeedback() }
        XCTAssertEqual(w.oscFeedbackPorts, [UInt16(port)])
        try UDP.send(OSCMessage("/live/song/get/is_playing", [.bool(true)]).encoded(), host: "127.0.0.1", port: UInt16(port))
        try UDP.send(OSCMessage("/live/track/get/volume", [.int(3), .float(0.5)]).encoded(), host: "127.0.0.1", port: UInt16(port))
        let deadline = Date().addingTimeInterval(2)
        while w.engine.state["live.track.3.volume"] == nil && Date() < deadline { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertEqual(w.engine.state["live.playing"], .bool(true))
        XCTAssertEqual(w.engine.state["live.track.3.volume"], .number(0.5))
        XCTAssertEqual(subscribed.value, 1, "listening starts by asking Live for its state")
        try UDP.send(OSCMessage("/live/startup").encoded(), host: "127.0.0.1", port: UInt16(port))
        let again = Date().addingTimeInterval(2)
        while subscribed.value < 2 && Date() < again { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertEqual(subscribed.value, 2, "Live starting its script asks again")
    }

    func testLiveOverOSCTogglesFromWhatLiveReported() async throws {
        let packs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Packs").standardized
        let w = try Workspace(root: tempDir(), host: NullHost())
        try PackIO.install(try await PackIO.preview(packs.appendingPathComponent("ableton-live-osc"), library: w.library), into: w.library)
        w.reload()
        final class Sent: @unchecked Sendable { let lock = NSLock(); var all: [OSCMessage] = []
            func add(_ m: OSCMessage) { lock.lock(); all.append(m); lock.unlock() }
            var last: OSCMessage? { lock.lock(); defer { lock.unlock() }; return all.last } }
        let sent = Sent()
        w.registry.register("osc.send") { step, _ in
            sent.add(OSCMessage(step["address"]?.stringValue ?? "", OSCMessage.arguments(from: step["args"], types: step["types"]?.stringValue)))
            return .null
        }
        w.engine.setState("live.track.0.arm", true)
        var r = await w.run(commandID: "aosc-arm#1", trigger: "test", inputs: [:]).value
        XCTAssertEqual(r.status, .passed, "\(r.failure?.message ?? "")")
        XCTAssertEqual(sent.last, OSCMessage("/live/track/set/arm", [.int(0), .int(0)]), "armed, so it disarms")
        w.engine.setState("live.track.0.arm", false)
        _ = await w.run(commandID: "aosc-arm#1", trigger: "test", inputs: [:]).value
        XCTAssertEqual(sent.last, OSCMessage("/live/track/set/arm", [.int(0), .int(1)]))
        r = await w.run(commandID: "aosc-metronome", trigger: "test", inputs: [:]).value
        XCTAssertEqual(sent.last, OSCMessage("/live/song/set/metronome", [.int(1)]), "nothing reported yet counts as off")
        _ = await w.run(commandID: "aosc-volume#2", trigger: "test", inputs: ["surfaceValue": 1]).value
        XCTAssertEqual(sent.last, OSCMessage("/live/track/set/volume", [.int(1), .float(1)]), "a fader at the top still sends a float")
        let feedback = try XCTUnwrap(w.oscFeedback.first)
        XCTAssertEqual(feedback.port, 11001)
        let listen = try XCTUnwrap(w.library.command("aosc-listen"))
        XCTAssertEqual(listen.steps.filter { $0.action == "osc.send" }.count, feedback.subscribe?.messages.count, "Listen to Live sends the same messages")
    }

    func testOSCCheckSaysWhetherTheAppAnswers() async throws {
        let w = try Workspace(root: tempDir(), host: NullHost())
        let port = Int.random(in: 41000...48000)
        // A stand-in for Live that answers /live/test on the feedback port, as AbletonOSC does.
        let live = OSCListener(port: 0) { m, _ in
            if m.address == "/live/test" { try? UDP.send(OSCMessage("/live/test", [.string("ok")]).encoded(), host: "127.0.0.1", port: UInt16(port)) }
        }
        try live.start(bindAddress: "127.0.0.1")
        let dir = tempDir().appendingPathComponent("osc-check")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var m = PackManifest(id: "osc-check", name: "Live over OSC", app: "com.ableton.live")
        m.oscFeedback = OSCFeedback(port: port, rules: [.init(address: "/live/song/get/is_playing", key: "live.playing")],
                                    subscribe: .init(port: Int(live.boundPort), messages: []),
                                    test: .init(name: "AbletonOSC", address: "/live/test", reply: "/live/test", fix: "Install it."))
        try JSONEncoder().encode(m).write(to: dir.appendingPathComponent("pack.json"))
        try PackIO.install(try await PackIO.preview(dir, library: w.library), into: w.library)
        w.reload()
        var checks = await w.checkOSCFeedback(app: "com.ableton.live", timeout: 2)
        XCTAssertEqual(checks, [.init(pack: "Live over OSC", name: "AbletonOSC", answering: true, message: "AbletonOSC is answering.")],
                       "with nothing listening on the feedback port yet, the check listens for itself")
        let none = await w.checkOSCFeedback(app: "com.avid.ProTools")
        XCTAssertTrue(none.isEmpty, "only packs for that app")
        w.startOSCFeedback()
        defer { w.stopOSCFeedback() }
        checks = await w.checkOSCFeedback(app: nil, timeout: 2)
        XCTAssertEqual(checks.first?.answering, true, "and through the running feedback listener")
        live.stop()
        // The stand-in's socket closes at its next wake-up, within a quarter of a second.
        try await Task.sleep(nanoseconds: 400_000_000)
        checks = await w.checkOSCFeedback(timeout: 0.3)
        XCTAssertEqual(checks.first?.message, "AbletonOSC didn't answer. Install it.")
    }

    func testUpdatePreviewShowsWhatChanges() async throws {
        let packs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Packs").standardized
        let w = try Workspace(root: tempDir(), host: NullHost())
        let first = try await PackIO.preview(packs.appendingPathComponent("logic-pro-starter"), library: w.library)
        XCTAssertNil(first.diff, "nothing installed yet, so nothing to compare")
        try PackIO.install(first, into: w.library)

        // A new version without one command, and a trigger of the user's that runs it.
        let next = try tempDir().appendingPathComponent("logic-pro-starter")
        try FileManager.default.copyItem(at: packs.appendingPathComponent("logic-pro-starter"), to: next)
        let gone = try XCTUnwrap(Library.files(in: next.appendingPathComponent("commands"), ext: ["json", "js"]).first)
        let goneCommand = try CommandFile.load(gone)
        try FileManager.default.removeItem(at: gone)
        var m = first.manifest
        m.version = "9.0.0"
        m.changes = [PackManifest.Change(version: "9.0.0", notes: ["Removed one."])] + (m.changes ?? [])
        try JSONEncoder().encode(m).write(to: next.appendingPathComponent("pack.json"))
        try w.library.saveTriggers([Trigger(input: .hotkey(KeyChord("f9")), commandID: goneCommand.id)])

        let update = try await PackIO.preview(next, library: w.library)
        let d = try XCTUnwrap(update.diff)
        XCTAssertEqual(d.fromVersion, first.manifest.version)
        XCTAssertEqual(d.removed.map(\.id), [goneCommand.id])
        XCTAssertTrue(d.added.isEmpty && d.changed.isEmpty, "\(d.lines)")
        XCTAssertEqual(d.notes.map(\.version), ["9.0.0"])
        XCTAssertEqual(d.brokenReferences, ["Trigger F9 runs \(goneCommand.name), which this update removes."])
    }

    func testBundledPacksLoadAndLint() async throws {
        let packs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Packs").standardized
        let w = try Workspace(root: tempDir(), host: NullHost())
        for id in ["pro-tools-starter", "studio-utilities", "logic-pro-starter", "ableton-live-starter", "ableton-live-osc"] {
            let preview = try await PackIO.preview(packs.appendingPathComponent(id), library: w.library)
            XCTAssertTrue(preview.warnings.isEmpty, "\(id): \(preview.warnings)")
            XCTAssertFalse(preview.commands.isEmpty, id)
            let byID = Dictionary(uniqueKeysWithValues: preview.commands.map { ($0.id, $0) })
            for d in preview.decks {
                for b in d.buttons {
                    guard let ref = b.commandID else { continue }
                    // "pt-window-config#1" runs a command with one of its presets.
                    let parts = ref.split(separator: "#", maxSplits: 1).map(String.init)
                    let c = byID[parts[0]]
                    XCTAssertNotNil(c, "\(id): \(d.id) uses \(ref)")
                    if parts.count == 2, let c { XCTAssertTrue(c.presets.contains { $0.id == parts[1] }, "\(id): \(d.id) uses preset \(ref)") }
                }
            }
            for f in preview.fixes { XCTAssertTrue(VersionRequirement.isValid(f.versions ?? "0"), "\(id): \(f)") }
        }
    }

    func testPackIndexBuildFetchDownloadAndVerify() async throws {
        let packs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Packs").standardized
        let w = try Workspace(root: tempDir(), host: NullHost())
        let out = tempDir().appendingPathComponent("index", isDirectory: true)
        let index = try await PackIndexClient.build(packs: [packs.appendingPathComponent("studio-utilities"), packs.appendingPathComponent("logic-pro-starter")],
                                                    outDir: out, name: "Test index", library: w.library)
        XCTAssertEqual(index.packs.map(\.id), ["logic-pro-starter", "studio-utilities"])
        XCTAssertEqual(index.packs[1].permissions, ["shell"])
        let logicFiles = try FileManager.default.contentsOfDirectory(atPath: packs.appendingPathComponent("logic-pro-starter/commands").path)
        XCTAssertEqual(index.packs[0].commands, logicFiles.count)
        XCTAssertTrue(index.problems().isEmpty, "\(index.problems())")
        let indexURL = out.appendingPathComponent("index.json")
        try JSONEncoder().encode(index).write(to: indexURL)

        let fetched = try await PackIndexClient.fetch(indexURL)
        XCTAssertEqual(fetched, index)
        XCTAssertEqual(fetched.search("logic").first?.id, "logic-pro-starter")
        XCTAssertEqual(fetched.packs[0].tags, ["tracking", "editing", "bounce"], "tags carry from pack.json into the index")
        let file = try await PackIndexClient.download(fetched.packs[0], indexURL: indexURL)
        let preview = try await PackIO.preview(file, library: w.library)
        XCTAssertEqual(preview.manifest.id, "logic-pro-starter")
        XCTAssertEqual(preview.fixes.count, 1)
        try PackIO.install(preview, into: w.library)
        let installed = w.library.packs.mapValues(\.manifest.version)
        XCTAssertEqual(PackIndex.status(of: fetched.packs[0], installed: installed), .installed)
        var newer = fetched.packs[0]; newer.version = "9.0.0"
        XCTAssertEqual(PackIndex.status(of: newer, installed: installed), .update(from: installed["logic-pro-starter"]!))
        XCTAssertEqual(PackIndex.status(of: fetched.packs[1], installed: installed), .notInstalled)

        // A changed file is refused.
        try Data("not the pack".utf8).write(to: out.appendingPathComponent(fetched.packs[1].url))
        do { _ = try await PackIndexClient.download(fetched.packs[1], indexURL: indexURL); XCTFail("should refuse") }
        catch let e as PackIndexClient.IndexError { XCTAssertEqual(e, .mismatch(pack: "Studio utilities")) }
        // Only https, local files and http to this Mac.
        XCTAssertFalse(PackIndex.isAllowed(URL(string: "http://example.com/index.json")!))
        XCTAssertTrue(PackIndex.isAllowed(URL(string: "http://localhost:8000/index.json")!))
        do { _ = try await PackIndexClient.fetch(URL(string: "ftp://example.com/i.json")!); XCTFail() }
        catch let e as PackIndexClient.IndexError { if case .notAllowed = e {} else { XCTFail("\(e)") } }
    }

    func testPackIndexProblems() {
        let bad = PackIndex(packs: [PackIndex.Entry(id: "a b", name: "A", version: "1", url: "", sha256: "XYZ"),
                                    PackIndex.Entry(id: "ok", name: "B", version: "1", url: "b.sonicflowpack", sha256: String(repeating: "a", count: 64)),
                                    PackIndex.Entry(id: "ok", name: "C", version: "1", url: "c.sonicflowpack", sha256: String(repeating: "b", count: 64))])
        XCTAssertEqual(bad.problems().count, 4, "\(bad.problems())")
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
