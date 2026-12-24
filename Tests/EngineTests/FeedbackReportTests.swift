import XCTest
@testable import Engine

final class FeedbackReportTests: XCTestCase {
    let at = Date(timeIntervalSince1970: 1_798_000_000)

    func run(_ name: String = "Bounce mix") -> RunRecord {
        let step = StepRecord(index: "2", action: "menu.click", summary: "Click Bounce Mix…", status: .failed, durationMs: 5000, attempts: 1, message: "No such menu in \(NSHomeDirectory())/Sessions")
        return RunRecord(id: "r1", commandID: "c1", commandName: name, app: "com.avid.ProTools", trigger: nil, dryRun: false, startedAt: at, finishedAt: at.addingTimeInterval(5), status: .failed,
                         steps: [step], totalSteps: 4, failure: .init(stepIndex: "2", message: "No such menu", suggestion: ""), messages: [])
    }
    var facts: FeedbackReport.Facts {
        var f = FeedbackReport.Facts()
        f.macos = "26.1.0"; f.mac = "Mac14,13"; f.design = "slate"
        f.daws = [.init(name: "Pro Tools", version: "2026.6")]
        f.health = [.init(name: "Accessibility", status: "OK")]
        f.events = [.init(.app, "Opened", at: at), .init(.failed, "Bounce mix: stopped", at: at.addingTimeInterval(5))]
        f.runs = [run("Other"), run()]
        return f
    }
    let everything = Feedback.Part.ID.allCases.filter { $0 != .crash }.map { Feedback.Part($0, "text") }

    func object(_ r: FeedbackReport) throws -> [String: Any] { try XCTUnwrap(JSONSerialization.jsonObject(with: r.json()) as? [String: Any]) }

    func testHeadlineOfAScriptHasNoTotal() {
        func run(_ status: RunRecord.Status, steps: Int, total: Int) -> String {
            let step = StepRecord(index: "1", action: "wait.time", summary: "", status: .passed, durationMs: 0, attempts: 1,
                                  matchedTarget: nil, message: nil, suggestion: nil, screenshot: nil)
            return RunRecord(id: "R", commandID: "C", commandName: "C", trigger: "", dryRun: false, startedAt: Date(), finishedAt: Date(), status: status,
                             steps: Array(repeating: step, count: steps), totalSteps: total, failure: .init(stepIndex: "1", message: "", suggestion: ""), messages: []).headline
        }
        XCTAssertEqual(run(.failed, steps: 0, total: 0), "Stopped")
        XCTAssertEqual(run(.failed, steps: 12, total: 0), "Stopped after 12 steps")
        XCTAssertEqual(run(.failed, steps: 1, total: 4), "Stopped at step 1 of 4")
        XCTAssertEqual(run(.passed, steps: 1, total: 0), "1 step")
        XCTAssertEqual(run(.passed, steps: 0, total: 0), "Done")
    }

    func testAFailedCommandIsFoundFromTheMomentPicked() throws {
        let f = Feedback(message: " It stopped\n", moment: facts.events[1], parts: everything)
        let ticket = FeedbackReport.Ticket()
        let r = FeedbackReport(f, facts: facts, files: [.init(name: "Recording.m4a", kind: .recording, bytes: 10, seconds: 3)], ticket: ticket)
        let o = try object(r)
        XCTAssertEqual(o["id"] as? String, ticket.id.uuidString)
        XCTAssertEqual(o["kind"] as? String, "failed_command")
        XCTAssertEqual(o["message"] as? String, "It stopped")
        XCTAssertEqual(o["app_version"] as? String, AppInfo.version)
        XCTAssertEqual(o["macos"] as? String, "26.1.0")
        XCTAssertEqual(o["stack_trace"] as? String, "text")
        XCTAssertEqual(o["command"] as? [String: String], ["name": "Bounce mix", "app": "Pro Tools", "step": "2", "failure": "No such menu"])
        XCTAssertEqual((o["events"] as? [[String: Any]])?.count, 2)
        let failed = try XCTUnwrap((o["failed_runs"] as? [[String: Any]])?.last)
        XCTAssertEqual(((failed["steps"] as? [[String: Any]])?.first)?["message"] as? String, "No such menu in ~/Sessions")
        let file = try XCTUnwrap((o["files"] as? [[String: Any]])?.first)
        XCTAssertEqual(file["mime"] as? String, "audio/mp4")
        // Writes one out for trying the service on.
        if let out = ProcessInfo.processInfo.environment["FEEDBACK_JSON"] { try r.json().write(to: URL(fileURLWithPath: out)) }
    }

    func testWhatWasLeftOutIsNotInIt() throws {
        let f = Feedback(message: "Idea", parts: [.init(.trace, "trace")])
        let r = FeedbackReport(f, facts: facts, leftOut: [.system, .session, .runs])
        XCTAssertEqual(r.kind, .note)
        XCTAssertNil(r.macos); XCTAssertNil(r.mac); XCTAssertNil(r.command)
        XCTAssertTrue(r.daws.isEmpty && r.health.isEmpty && r.events.isEmpty && r.failedRuns.isEmpty)
        XCTAssertEqual(r.leftOut, ["runs", "session", "system"])
        XCTAssertFalse(String(decoding: try r.json(), as: UTF8.self).contains("Pro Tools"))
    }

    func testKinds() {
        let quit = SessionLog.Event(.screen, "Decks", at: at)
        XCTAssertEqual(FeedbackReport(Feedback(message: "", moment: quit, parts: everything), facts: facts).kind, .moment)
        let crash = FeedbackReport(Feedback(message: "", parts: everything + [.init(.crash, FeedbackTests.ips)]), facts: facts)
        XCTAssertEqual(crash.kind, .crash)
        XCTAssertTrue(crash.crash?.summary?.contains("EXC_BREAKPOINT") == true)
        var from = facts; from.about = run("Other")
        XCTAssertEqual(FeedbackReport(Feedback(message: "", parts: everything), facts: from).command?.name, "Other")
    }

    func testOnlyPicturesAndSoundKeepTheirKind() {
        XCTAssertEqual(FeedbackReport.mime("Shot.PNG"), "image/png")
        XCTAssertEqual(FeedbackReport.mime("page.html"), "application/octet-stream")
        XCTAssertEqual(FeedbackReport.mime("drawing.svg"), "application/octet-stream")
        XCTAssertEqual(FeedbackReport.mime("session"), "application/octet-stream")
    }
}
