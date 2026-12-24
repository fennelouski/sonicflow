import XCTest
@testable import Engine

final class BesideTextTests: XCTestCase {
    typealias Box = BesideText.Box
    let texts = [("Output Device:", Box(x: 20, y: 10, w: 100, h: 16)), ("I/O Buffer Size:", Box(x: 20, y: 40, w: 100, h: 16)),
                 ("Samples", Box(x: 210, y: 40, w: 50, h: 16)), ("Resulting Latency:", Box(x: 20, y: 70, w: 100, h: 16)),
                 ("5 ms", Box(x: 124, y: 70, w: 30, h: 16))].map { (text: $0.0, box: $0.1) }
    let controls = [Box(x: 124, y: 8, w: 200, h: 22), Box(x: 124, y: 38, w: 80, h: 22), Box(x: 160, y: 68, w: 60, h: 22)]

    func testFindsTheControlRightOfItsCaption() {
        XCTAssertEqual(BesideText.pick("I/O Buffer Size*", texts: texts, controls: controls), 1)
        XCTAssertEqual(BesideText.pick("i/o buffer size", texts: texts, controls: controls), 1, "without the colon")
        XCTAssertEqual(BesideText.pick("Output Device:", texts: texts, controls: controls), 0)
    }

    func testStopsWhenItCouldBeAnotherControl() {
        XCTAssertNil(BesideText.pick("Resulting Latency", texts: texts, controls: controls), "a text is in between")
        XCTAssertNil(BesideText.pick("Samples", texts: texts, controls: controls), "nothing to its right")
        XCTAssertNil(BesideText.pick("*:*", texts: texts, controls: controls))
        XCTAssertNil(BesideText.pick("Output Device", texts: texts + [texts[0]], controls: controls), "two captions")
        XCTAssertNil(BesideText.pick("Input Device", texts: texts, controls: controls))
    }

    func testASearchStopsWhenItsStepHasTimedOut() async {
        let found = await Task { () -> Int in
            withUnsafeCurrentTask { $0?.cancel() }
            return TreeSearch.all(from: 0, children: { [$0 + 1] }, matches: { _ in true }).count
        }.value
        XCTAssertEqual(found, 0)
        XCTAssertEqual(TreeSearch.all(from: 0, children: { [$0 + 1] }, matches: { _ in true }).count, 500)
    }
}
