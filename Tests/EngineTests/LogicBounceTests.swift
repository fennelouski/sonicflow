import XCTest
@testable import Engine
@testable import Actions

/// Logic as the queue sees it, with real project folders on disk and pretend windows.
private final class PretendLogic: LogicControl, @unchecked Sendable {
    typealias Panel = LogicScreen.Panel
    var projects: [String] = []
    var panels: [Panel] = []
    var log: [String] = []
    var folder = "Elsewhere", restored = false
    /// What a project does out of the ordinary, by name.
    var onOpen: [String: Panel] = [:]
    var changed: Set<String> = []
    var writesNothing: Set<String> = []
    var checked = ["Uncompressed"]
    var goToFinds: String?
    var saveQuestionNames: String?
    var openBesides: String?
    var missingAudio: Set<String> = []
    /// A menu that was left open: a project only opens once it's gone.
    var menuOpen = false
    /// Called once a bounce is running.
    var onBounce: @Sendable () -> Void = {}

    private var name: String { projects.first.map(BounceQueue.name(ofSession:)) ?? "" }
    private var waiting: [String] = [], typed = ""

    func screen() async throws -> LogicScreen {
        let s = LogicScreen(projects: projects, panel: panels.last)
        if panels.last?.isProgress == true { panels.removeLast() }
        return s
    }
    func open(_ p: String) async throws {
        log.append("open \(BounceQueue.name(ofSession: p))")
        if let q = onOpen[BounceQueue.name(ofSession: p)] { panels = [q] }
        let all = [p] + (openBesides.map { [$0] } ?? [])
        guard !missingAudio.contains(BounceQueue.name(ofSession: p)) else {
            waiting = all
            panels = [Panel(title: "Audio file not found", texts: ["The audio file “Kick.wav” was not found in its expected location:"], buttons: ["Locate", "Search", "Skip", "Skip All"])]
            return
        }
        if menuOpen { waiting = all } else { projects = all }
    }
    func dismissMenu() async throws { log.append("Escape"); if menuOpen { menuOpen = false; projects = waiting } }
    func choose(_ menu: [String]) async throws {
        log.append(menu.last!)
        if menu.last == "Close Project" {
            if changed.contains(name) { panels = [Panel(texts: ["Do you want to save the changes made to the document “\(saveQuestionNames ?? name + ".logicx")”?"], buttons: ["Save", "Don’t Save", "Cancel"])] }
            else { projects = [] }
        } else { panels = [Panel(title: "Bounce “\(name)”", buttons: ["Cancel", "OK"], checked: checked)] }
    }
    func press(_ button: String, in panel: Panel) async throws {
        XCTAssertEqual(panels.last, panel)
        log.append(button)
        switch button {
        case "OK": panels = [Panel(title: "Bounce “\(name)”", identifier: "save-panel", buttons: ["Cancel", "Bounce"], folder: folder, fileName: name)]
        case "Bounce":
            panels = [Panel(title: "Logic Pro", texts: ["Bouncing"], isProgress: true)]
            onBounce()
            if !writesNothing.contains(name) { try Data("sound".utf8).write(to: URL(fileURLWithPath: typed + "/" + panel.fileName! + ".aif")) }
        case "Skip All": panels = []; projects = waiting
        case "Don't Save": panels = []; projects = []
        default: panels = []
        }
    }
    func showGoTo() async throws { panels[0].goTo = "" }
    func fillGoTo(_ f: String) async throws { typed = f; panels[0].goTo = f; panels[0].goToFound = goToFinds ?? f }
    func acceptGoTo() async throws { panels[0].goTo = nil; panels[0].goToFound = nil; panels[0].folder = (typed as NSString).lastPathComponent }
    func closeGoTo() async throws { log.append("Escape"); panels[0].goTo = nil; panels[0].goToFound = nil }
    func setFileName(_ n: String) async throws { panels[0].fileName = n }
    func rememberFolder() { folder = "Elsewhere" }
    func putBackFolder() { restored = true }
}

final class LogicBounceTests: XCTestCase {
    private var root = URL(fileURLWithPath: "/")
    private let fm = FileManager.default
    private let logic = PretendLogic()

    override func setUpWithError() throws { root = tempDir() }
    override func tearDown() { try? fm.removeItem(at: root) }

    @discardableResult private func project(_ path: String, saved: Double = 1, autosave: Bool = false) throws -> String {
        let alternative = root.appendingPathComponent(path).appendingPathComponent("Alternatives/000")
        try fm.createDirectory(at: alternative.appendingPathComponent("Autosave"), withIntermediateDirectories: true)
        let data = alternative.appendingPathComponent("ProjectData")
        try Data("x".utf8).write(to: data)
        // Far ahead, so the project folder's own date, which is now, doesn't count.
        try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: saved * 86_400)], ofItemAtPath: data.path)
        try Data().write(to: alternative.appendingPathComponent("Autosave/.dummy"))
        if autosave { try Data("x".utf8).write(to: alternative.appendingPathComponent("Autosave/2026.songData")) }
        return root.appendingPathComponent(path).path
    }
    private func run(_ paths: [String]) async throws -> BounceQueueRunner.Result {
        var r = LogicBounceRunner(logic: logic)
        r.tickMs = 1; r.openTimeoutMs = 300; r.windowTimeoutMs = 100; r.settleMs = 20; r.steadyMs = 5; r.nothingMs = 30
        return try await r.run(BounceQueue.plan(logicProjects: paths) { self.fm.fileExists(atPath: $0) })
    }
    private func failed(_ o: BounceQueue.Outcome, _ words: String, line: UInt = #line) {
        guard case .failed(let why) = o else { return XCTFail("\(o)", line: line) }
        XCTAssertTrue(why.contains(words), why, line: line)
    }

    // MARK: Planning

    func testProjectsAreFoundWithoutLookingInside() throws {
        try project("Set/Song/Song v1.logicx", saved: 1); try project("Set/Song/Song v2.logicx", saved: 3); try project("Set/Song/Song v3.logicx", saved: 2)
        try project("Set/Song/Song v2.logicx/Inside.logicx"); try project("Set/Tune.logicx"); try project("Set/Done/Old.logicx"); try project("Set/Kept.logicx")
        try project("Set/.hidden/No.logicx"); try project("Set/Song/Project File Backups/Song v2.logicx", saved: 9)
        try Data("x".utf8).write(to: root.appendingPathComponent("Set/Song.ptx"))
        try fm.createSymbolicLink(at: root.appendingPathComponent("Set/Link.logicx"), withDestinationURL: root.appendingPathComponent("Set/Tune.logicx"))
        let files = try SessionFolders.sessions(in: root.appendingPathComponent("Set").path, for: .logic) { ["Done", "Kept.logicx"].contains($0.lastPathComponent) }
        XCTAssertEqual(Set(files.compactMap(\.skippedFolder)).map { ($0 as NSString).lastPathComponent }.sorted(), ["Done", "Kept.logicx"])
        let left = files.filter { $0.skippedFolder == nil }.map { (path: $0.path, modified: $0.modified) }
        let names = { (newest: Bool) in BounceQueue.sessions(left, newestPerFolder: newest, app: .logic).map(BounceQueue.name(ofSession:)) }
        XCTAssertEqual(names(false), ["Song v1", "Song v2", "Song v3", "Tune"])
        XCTAssertEqual(names(true), ["Song v2", "Tune"])
        XCTAssertEqual(try SessionFolders.sessions(in: root.appendingPathComponent("Set").path).count, 1, "a Pro Tools search still finds only sessions")
    }

    func testPlanNeverTakesANameThatIsThere() {
        let there: Set = ["/A/Bounces/Song.mp3", "/A/Bounces/Song 2.L.aif"]
        let q = BounceQueue.plan(logicProjects: ["/A/Song.logicx", "/B/Song.logicx"]) { there.contains($0) }
        XCTAssertEqual(q.items.map(\.fileName), ["Song 3", "Song"])
        XCTAssertEqual(q.items.map(\.folder), ["/A/Bounces", "/B/Bounces"])
        XCTAssertEqual(BounceQueue(json: q.json), q)
        let s = q.summary(openSession: "Demo", skipped: 1, autosaved: ["Tune"])
        XCTAssertTrue(s.hasPrefix("2 projects, 2 bounces\n• Song 3\n• Song\n1 older project left out."), s)
        XCTAssertTrue(s.contains("Left out: Tune."), s); XCTAssertTrue(s.contains("Demo is open in Logic. Save and close it first"), s)
        XCTAssertFalse(s.contains("Pro Tools"), s)
    }

    func testAutosaveIsSeenOnDisk() throws {
        XCTAssertFalse(LogicProject.hasAutosave(try project("A.logicx")), "Logic leaves an empty hidden file there")
        XCTAssertTrue(LogicProject.hasAutosave(try project("B.logicx", autosave: true)))
        XCTAssertFalse(LogicProject.hasAutosave("/nowhere.logicx"))
    }

    // MARK: Windows

    func testPanelsAreToldApart() {
        typealias P = LogicScreen.Panel
        XCTAssertEqual(LogicScreen.kind(P(texts: ["File “A.aif” exists."], buttons: ["Save", "Replace", "Cancel"])), .fileExists)
        XCTAssertEqual(LogicScreen.kind(P(buttons: ["Save", "Don’t Save", "Cancel"])), .saveChanges)
        XCTAssertEqual(LogicScreen.kind(P(buttons: ["Saved", "Auto-saved"])), .autosave)
        XCTAssertEqual(LogicScreen.kind(P(title: "Bounce “A”", buttons: ["Cancel", "OK"])), .bounce)
        XCTAssertEqual(LogicScreen.kind(P(title: "Bounce “A”", identifier: "save-panel", buttons: ["Cancel", "Bounce"])), .save)
        XCTAssertEqual(LogicScreen.kind(P(texts: ["Audio files are missing"], buttons: ["OK"])), .other)
        XCTAssertEqual(LogicScreen.kind(P(title: "Audio file not found", buttons: ["Locate", "Search", "Skip", "Skip All"])), .missingFile)
        let p = P(texts: ["changes made to the document “Song.logicx”?"])
        XCTAssertTrue(LogicScreen.names(p, project: "/A/Song.logicx")); XCTAssertFalse(LogicScreen.names(p, project: "/A/My Song.logicx"))
        XCTAssertFalse(LogicScreen.names(p, project: "/A/So.logicx"))
    }

    // MARK: Running

    func testPrintsEachAndClosesWithoutSaving() async throws {
        logic.changed = ["B"]
        let r = try await run([try project("A.logicx"), try project("B.logicx")])
        XCTAssertEqual(r.outcomes, [.printed, .printed]); XCTAssertNil(r.stopped); XCTAssertTrue(logic.restored)
        XCTAssertEqual(logic.log, ["open A", "Project or Section...", "OK", "Bounce", "Close Project", "open B", "Project or Section...", "OK", "Bounce", "Close Project", "Don't Save"])
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: root.appendingPathComponent("Bounces").path).sorted(), ["A.aif", "B.aif"])
    }

    func testWontStartWithAProjectOpen() async throws {
        for open in ["/Mine/Unsaved.logicx", "Untitled - Tracks"] {
            logic.projects = [open]
            do { _ = try await run([try project("A.logicx")]); XCTFail("started") } catch { XCTAssertTrue(BounceQueueRunner.words(error).contains("open in Logic")) }
            XCTAssertEqual(logic.projects, [open])
        }
        XCTAssertEqual(logic.log, []); XCTAssertFalse(logic.restored)
    }

    func testAQuestionIsCancelledAndTheQueueGoesOn() async throws {
        logic.onOpen = ["A": .init(texts: ["Audio file “Kick.wav” not found."], buttons: ["Search", "Cancel"])]
        let r = try await run([try project("A.logicx"), try project("B.logicx")])
        failed(r.outcomes[0], "Kick.wav"); XCTAssertEqual(r.outcomes[1], .printed); XCTAssertNil(r.stopped)
        XCTAssertEqual(Array(logic.log.prefix(3)), ["open A", "Cancel", "Close Project"])
    }

    func testMissingAudioIsSkippedNotBounced() async throws {
        logic.missingAudio = ["B"]
        let r = try await run([try project("A.logicx"), try project("B.logicx"), try project("C.logicx")])
        XCTAssertEqual([r.outcomes[0], r.outcomes[2]], [.printed, .printed]); failed(r.outcomes[1], "“Kick.wav”"); XCTAssertNil(r.stopped)
        XCTAssertEqual(logic.log.drop { $0 != "open B" }.prefix(4), ["open B", "Skip All", "Close Project", "open C"])
    }

    func testStopLeavesLogicAsItIs() async throws {
        let said = Recorder()
        var r = LogicBounceRunner(logic: logic)
        r.tickMs = 1; r.openTimeoutMs = 300; r.windowTimeoutMs = 100; r.settleMs = 5_000; r.steadyMs = 5; r.log = { said.add($0) }
        let queue = BounceQueue.plan(logicProjects: [try project("A.logicx"), try project("B.logicx")]) { _ in false }, runner = r
        let task = Task { try await runner.run(queue) }
        logic.onBounce = { task.cancel() }
        do { _ = try await task.value; XCTFail("went on") } catch { XCTAssertTrue(BounceQueueRunner.isCancel(error)) }
        XCTAssertEqual(logic.log.last, "Bounce", "nothing is pressed after Stop"); XCTAssertTrue(logic.restored)
        XCTAssertTrue(said.all.last?.hasPrefix("Stopped during A, with 0 of 2 done.") == true, said.all.last ?? "")
    }

    func testAMenuInTheWayIsClosed() async throws {
        logic.menuOpen = true
        let r = try await run([try project("A.logicx"), try project("B.logicx")])
        XCTAssertEqual(r.outcomes, [.printed, .printed]); XCTAssertEqual(Array(logic.log.prefix(3)), ["open A", "Escape", "Project or Section..."])
        XCTAssertEqual(logic.log.filter { $0 == "Escape" }.count, 1, "only when nothing opens")
    }

    func testAPlanStartsTheCountAgain() async throws {
        try project("Set/A.logicx"); try project("Set/B.logicx")
        let c = Command(id: "q", name: "q", steps: [Step(action: "logic.bouncePlan", ["projects": .string(root.appendingPathComponent("Set").path), "which": "All"])])
        let (engine, _, _) = makeEngine([c])
        engine.setState("bounce.progress", "9 of 9")
        _ = await engine.run(c)
        XCTAssertEqual(engine.state["bounce.progress"], "0 of 2")
    }

    func testAQuestionWithoutCancelStopsTheQueue() async throws {
        logic.onOpen = ["A": .init(texts: ["Which version?"], buttons: ["Saved", "Auto-saved"])]
        let r = try await run([try project("A.logicx"), try project("B.logicx")])
        failed(r.outcomes[0], "which version"); XCTAssertEqual(r.outcomes[1], .notStarted)
        XCTAssertTrue(r.stopped?.contains("Stopped at A.") == true, r.stopped ?? ""); XCTAssertEqual(logic.log, ["open A"]); XCTAssertTrue(logic.restored)
    }

    func testAutosaveSinceThePlanIsNeverOpened() async throws {
        let r = try await run([try project("A.logicx", autosave: true), try project("B.logicx")])
        failed(r.outcomes[0], "autosaved"); XCTAssertEqual(r.outcomes[1], .printed); XCTAssertEqual(logic.log.first, "open B")
    }

    func testNothingIsPressedOnceAnotherProjectIsOpen() async throws {
        logic.openBesides = "/Mine/Unsaved.logicx"
        let r = try await run([try project("A.logicx"), try project("B.logicx")])
        XCTAssertTrue(r.stopped?.contains("Another project is open: Unsaved") == true, r.stopped ?? "")
        XCTAssertEqual(logic.log, ["open A"]); XCTAssertEqual(logic.projects.last, "/Mine/Unsaved.logicx")
    }

    func testDontSaveNeedsTheProjectsOwnName() async throws {
        logic.changed = ["A"]; logic.saveQuestionNames = "Unsaved.logicx"
        let r = try await run([try project("A.logicx")])
        XCTAssertNotNil(r.stopped); XCTAssertEqual(r.outcomes, [.printed]); XCTAssertFalse(logic.log.contains("Don't Save"))
    }

    func testBouncePressedOnlyInTheRightFolder() async throws {
        logic.goToFinds = "/Users/someone/Music"
        let r = try await run([try project("A.logicx")])
        failed(r.outcomes[0], "didn't go to"); XCTAssertNil(r.stopped); XCTAssertFalse(logic.log.contains("Bounce")); XCTAssertEqual(logic.projects, [])
    }

    func testAMissingFileFailsOneProject() async throws {
        logic.writesNothing = ["A"]
        let r = try await run([try project("A.logicx"), try project("B.logicx")])
        failed(r.outcomes[0], "isn't in"); XCTAssertEqual(r.outcomes[1], .printed)
    }

    func testBurningOrNoFormatStopsBeforeOK() async throws {
        for checked in [["Uncompressed", "Burn to CD / DVD"], []] {
            logic.checked = checked; logic.log = []; logic.projects = []; logic.panels = []
            let r = try await run([try project("A.logicx")])
            XCTAssertNotNil(r.stopped); XCTAssertFalse(logic.log.contains("OK"))
        }
    }
}
