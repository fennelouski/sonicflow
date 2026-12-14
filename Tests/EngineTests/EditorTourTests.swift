import XCTest
@testable import Engine

final class EditorTourTests: XCTestCase {
    func testWaitingStopsMoveOnOnlyForTheirEvent() {
        var t = EditorTour()
        XCTAssertEqual(t.current?.spot, .addStep)
        t.handle(.next)
        XCTAssertEqual(t.index, 0, "Next doesn't skip a stop that waits for a step")
        t.handle(.dryRunFinished)
        XCTAssertEqual(t.index, 0)
        t.handle(.stepAdded)
        XCTAssertEqual(t.current?.spot, .inspector)
        t.handle(.stepAdded)
        XCTAssertEqual(t.current?.spot, .inspector, "adding another step doesn't skip the inspector")
        t.handle(.next); t.handle(.next)
        XCTAssertEqual(t.current?.spot, .runMenu)
        t.handle(.back)
        XCTAssertEqual(t.current?.spot, .steps)
        t.handle(.next)
        t.handle(.dryRunFinished)
        XCTAssertEqual(t.progress, "5 of 6")
        t.handle(.next); t.handle(.next)
        XCTAssertTrue(t.finished)
        XCTAssertNil(t.current)
        t.handle(.back)
        XCTAssertTrue(t.finished, "a finished tour stays finished")
    }

    func testSkipAndEnd() {
        var t = EditorTour()
        t.skip()
        XCTAssertEqual(t.index, 1)
        t.end()
        XCTAssertNil(t.current)
    }

    func testStopsReadWellAndNameRealThings() throws {
        for s in EditorTour.stops {
            XCTAssertFalse(s.title.isEmpty); XCTAssertGreaterThan(s.body.count, 40)
            XCTAssertEqual(s.waitsFor == nil, s.hint == nil, "\(s.title): a waiting stop says what it waits for")
        }
        let notify = try XCTUnwrap(ActionCatalog.spec(EditorTour.suggestedAction))
        XCTAssertTrue(EditorTour.stops[0].body.contains("\(notify.group) > \(notify.title)"), "the tour names the action as the picker shows it")
        XCTAssertFalse(notify.macOnly)
    }
}
