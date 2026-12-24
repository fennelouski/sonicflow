import XCTest
@testable import Engine

final class BounceQueueTests: XCTestCase {
    func testSessionsLeaveOutBackupsAndOlderVersions() {
        let day = { (n: Double) in Date(timeIntervalSince1970: n * 86_400) }
        let files: [(path: String, modified: Date)] = [
            ("/A/Song v1.ptx", day(1)), ("/A/Song v10.ptx", day(3)), ("/A/Song v2.ptx", day(2)),
            ("/A/Session File Backups/Song v2.bak.001.ptx", day(9)), ("/A/Song v2.bak.003.ptx", day(9)),
            ("/A/._Song v2.ptx", day(9)), ("/B/Tune.PTX", day(1)), ("/B/notes.txt", day(1)),
        ]
        XCTAssertEqual(BounceQueue.sessions(files, newestPerFolder: false), ["/A/Song v1.ptx", "/A/Song v2.ptx", "/A/Song v10.ptx", "/B/Tune.PTX"])
        XCTAssertEqual(BounceQueue.sessions(files, newestPerFolder: true), ["/A/Song v10.ptx", "/B/Tune.PTX"])
    }

    func testPlanNamesNeverReplace() {
        let there: Set = ["/A/Bounced Files/Song Mix.wav", "/A/Bounced Files/Song Mix 2.aif"]
        let one = BounceQueue.plan(sessions: ["/A/Song.ptx"], outputs: ["Out 1-2"], buses: [], fileType: "WAV") { there.contains($0) }
        XCTAssertEqual(one.items.map(\.fileName), ["Song Mix 3"])
        let many = BounceQueue.plan(sessions: ["/A/Song.ptx", "/B/Song.ptx"], outputs: ["Out 1-2"], buses: ["FX/Verb", "FX:Verb"], fileType: "AIFF") { _ in false }
        XCTAssertEqual(many.items.map(\.fileName), ["Song Out 1-2", "Song FX-Verb", "Song FX-Verb 2", "Song Out 1-2", "Song FX-Verb", "Song FX-Verb 2"])
        XCTAssertEqual(many.items[1].sourceType, "Bus")
        XCTAssertEqual(many.items[1].source, "FX/Verb", "the bus keeps its own name")
        XCTAssertEqual(BounceQueue(json: many.json), many)
        XCTAssertEqual(BounceQueue(json: .string(PTSL.json(many.json))), many)
        XCTAssertNil(BounceQueue(json: .string("")))
    }

    func testWords() {
        let q = BounceQueue.plan(sessions: (1...15).map { "/S/Song \($0).ptx" }, outputs: ["Out 1-2"], buses: [], fileType: "WAV") { _ in false }
        let s = q.summary(openSession: "Demo", skipped: 1)
        XCTAssertTrue(s.hasPrefix("15 sessions, 15 bounces\n• Song 1 Mix.wav"), s)
        XCTAssertTrue(s.contains("and 3 more\n1 older session file left out."), s)
        XCTAssertTrue(s.contains("Demo is open. It's saved and closed first."), s)
        XCTAssertEqual(BounceQueue.progress([.printed, .failed("x"), .notStarted], total: 3), "2 of 3, 1 failed")
        XCTAssertEqual(BounceQueue.progress([.notStarted], total: 1), "0 of 1")
    }
}
