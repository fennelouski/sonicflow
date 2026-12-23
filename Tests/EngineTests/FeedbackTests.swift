import XCTest
@testable import Engine

final class FeedbackTests: XCTestCase {
    var dir: URL!
    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("feedback-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    // MARK: Session log

    func testSessionSurvivesACrashAndSaysItEndedEarly() {
        let opened = Date(timeIntervalSince1970: 1_800_000_000)
        let a = SessionLog(directory: dir)
        a.start("SonicFlow 0.1.0", at: opened)
        a.record("Ran Bounce mix\nfrom a deck")
        // No end(): the app crashed.
        let b = SessionLog(directory: dir)
        b.start("SonicFlow 0.1.0")
        XCTAssertEqual(b.previousEndedEarly, opened)
        XCTAssertTrue(b.previousText?.contains("  Ran Bounce mix from a deck") == true, b.previousText ?? "nil")
        XCTAssertFalse(b.text.contains("Bounce"))
        b.end()
        let c = SessionLog(directory: dir)
        c.start("SonicFlow 0.1.0")
        XCTAssertNil(c.previousEndedEarly)
        c.clear()
        XCTAssertNil(c.previousText)
        XCTAssertEqual(c.text, "")
    }

    func testSessionLogKeepsTheOpeningLineAndTheLatestEvents() throws {
        let log = SessionLog(directory: dir, limit: 20)
        log.start("here")
        for i in 1...100 { log.record("Event \(i)") }
        let lines = log.text.split(separator: "\n")
        XCTAssertLessThanOrEqual(lines.count, 20)
        XCTAssertTrue(lines.first!.hasSuffix("Opened: here"))
        XCTAssertTrue(lines.last!.hasSuffix("Event 100"))
        XCTAssertEqual(try String(contentsOf: log.currentURL, encoding: .utf8), log.text + "\n")
    }

    func testFirstLaunchHasNoPreviousSession() {
        let log = SessionLog(directory: dir)
        log.start("first")
        XCTAssertNil(log.previousText)
        XCTAssertNil(log.previousEndedEarly)
    }

    // MARK: Crash reports

    static let ips = #"""
    {"app_name":"SonicFlow","timestamp":"2026-12-23 10:14:59.00 -0500","incident_id":"AAAA-1111"}
    {
      "captureTime" : "2026-12-23 10:14:58.1234 -0500",
      "procPath" : "\/Users\/dana\/Applications\/SonicFlow.app\/Contents\/MacOS\/SonicFlow",
      "crashReporterKey" : "BBBB-2222",
      "exception" : {"type":"EXC_BREAKPOINT","signal":"SIGTRAP"},
      "termination" : {"indicator":"Trace\/BPT trap: 5"},
      "asi" : {"libswiftCore.dylib":["Fatal error: Index out of range"]},
      "faultingThread" : 1,
      "threads" : [
        {"id":1,"frames":[{"imageOffset":4,"imageIndex":1,"symbol":"mach_msg2_trap","symbolLocation":8}]},
        {"id":2,"triggered":true,"queue":"com.apple.main-thread","frames":[
          {"imageOffset":100,"imageIndex":1,"symbol":"_assertionFailure","symbolLocation":12},
          {"imageOffset":2048,"imageIndex":0,"symbol":"DeckScreen.press(_:)","symbolLocation":40,"sourceFile":"DecksScreen.swift","sourceLine":88},
          {"imageOffset":4096,"imageIndex":0},
          {"imageOffset":1,"imageIndex":9}]}
      ],
      "usedImages" : [{"name":"SonicFlow"},{"name":"libswiftCore.dylib"}]
    }
    """#

    func testCrashSummaryShowsTheReasonAndTheCrashedThread() throws {
        let s = try XCTUnwrap(CrashReport.summary(ofIPS: Self.ips))
        XCTAssertTrue(s.contains("Exception: EXC_BREAKPOINT, SIGTRAP"), s)
        XCTAssertTrue(s.contains("Message: Fatal error: Index out of range"), s)
        XCTAssertTrue(s.contains("Stack trace of thread 1 (com.apple.main-thread), which crashed"), s)
        XCTAssertTrue(s.contains("1  SonicFlow  DeckScreen.press(_:) + 40 (DecksScreen.swift:88)"), s)
        XCTAssertTrue(s.contains("2  SonicFlow  offset 4096"), s)
        XCTAssertTrue(s.contains("3  ?  offset 1"), s)
        XCTAssertFalse(s.contains("mach_msg2_trap"), s)
        XCTAssertNil(CrashReport.summary(ofIPS: "Process: SonicFlow [1]\nnot json"))
        XCTAssertNil(CrashReport.summary(ofIPS: ""))
    }

    func testLatestCrashIsThisAppsAndNewEnough() throws {
        func file(_ name: String, _ seconds: TimeInterval) throws {
            let u = dir.appendingPathComponent(name)
            try Data("x".utf8).write(to: u)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: seconds)], ofItemAtPath: u.path)
        }
        try file("SonicFlow-2026-12-23-101500.ips", 2000)
        try file("SonicFlow-2026-12-22-101500.ips", 1000)
        try file("SonicFlowHelper-2026-12-23-101500.ips", 3000)
        try file("Pro Tools-2026-12-23-101500.ips", 3000)
        try file("SonicFlow-notes.txt", 3000)
        XCTAssertEqual(CrashReport.latest(in: dir, since: Date(timeIntervalSince1970: 500))?.url.lastPathComponent, "SonicFlow-2026-12-23-101500.ips")
        XCTAssertNil(CrashReport.latest(in: dir, since: Date(timeIntervalSince1970: 2500)))
        XCTAssertNil(CrashReport.latest(in: dir.appendingPathComponent("missing"), since: .distantPast))
    }

    // MARK: Report

    func testRedactTakesOutTheHomeFolderNamesAndIDs() {
        let t = Feedback.redact(#"/Users/dana/Music/a.wav /Users/dana2/b "\/Users\/dana\/x" /Users/Shared/c "#, home: "/Users/dana")
        XCTAssertEqual(t, #"~/Music/a.wav /Users/USER/b "~\/x" /Users/Shared/c "#)
        let crash = Feedback.redact(Self.ips, home: "/Users/someone")
        for gone in ["dana", "AAAA-1111", "BBBB-2222"] { XCTAssertFalse(crash.contains(gone), gone) }
        XCTAssertEqual(CrashReport.summary(ofIPS: crash), CrashReport.summary(ofIPS: Self.ips))
        XCTAssertEqual(Feedback.redact("a/b", home: "/"), "a/b")
    }

    func testReportLeadsWithTheMessageAndListsWhatIsIncluded() {
        let f = Feedback(kind: .problem, message: "\n  The deck froze\nwhen I pressed Record", parts: [.init(.system, "macOS 15"), .init(.crash, Self.ips)],
                         attachments: ["Screenshot.png"])
        XCTAssertTrue(f.markdown.hasPrefix("# Problem\n\nThe deck froze\nwhen I pressed Record\n"), f.markdown)
        XCTAssertTrue(f.markdown.contains("- attachments/Screenshot.png"))
        XCTAssertTrue(f.markdown.contains("- setup.txt: This Mac and your setup"))
        XCTAssertTrue(f.markdown.contains("Fatal error: Index out of range"))
        XCTAssertFalse(f.markdown.contains("session.txt"))
        XCTAssertEqual(f.subject, "SonicFlow problem: The deck froze")
        XCTAssertFalse(f.folderName.contains(":") || f.folderName.contains("/"))
        XCTAssertTrue(Feedback(kind: .idea, message: " ").markdown.contains("Nothing written"))
        XCTAssertEqual(Feedback(kind: .idea, message: "").subject, "SonicFlow idea")
    }

    func testIssueLinkHoldsOnlyTheMessageAndVersion() throws {
        let f = Feedback(message: "A & B + C?", parts: [.init(.session, "secret screen")])
        let u = try XCTUnwrap(f.issueURL(project: "https://github.com/o/r/", macOS: "15.2"))
        XCTAssertTrue(u.absoluteString.hasPrefix("https://github.com/o/r/issues/new?title="), u.absoluteString)
        XCTAssertFalse(u.absoluteString.contains("+"))
        let q = try XCTUnwrap(URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(q[0].value, "Problem: A & B + C?")
        XCTAssertEqual(q[1].value, "A & B + C?\n\nSonicFlow \(AppInfo.version) · macOS 15.2")
        XCTAssertNil(f.issueURL(project: "", macOS: "15"))
    }

    func testFreeNames() {
        XCTAssertEqual(Feedback.freeName("take.wav", taken: []), "take.wav")
        XCTAssertEqual(Feedback.freeName("Take.wav", taken: ["take.wav", "take 2.wav"]), "Take 3.wav")
        XCTAssertEqual(Feedback.freeName("folder", taken: ["folder"]), "folder 2")
    }
}
