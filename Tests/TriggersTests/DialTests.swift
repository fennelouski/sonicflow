import XCTest
@testable import Triggers
import Engine

final class DialTests: XCTestCase {
    func deck() -> Deck {
        var d = Deck(id: "D", name: "Mix", rows: 2, columns: 4)
        d.set(DeckDial(index: 0, label: "Vocal", left: "vol-down", right: "vol-up", press: "mute"))
        d.set(DeckDial(index: 2, label: "Zoom", left: "zoom-out", right: "zoom-in", touch: "zoom-fit"))
        return d
    }

    func testTurnsRunLeftOrRightWithSteps() {
        let a = deck().action(for: .turn(dial: 0, delta: -3), dialCount: 4)
        XCTAssertEqual(a?.commandRef, "vol-down")
        XCTAssertEqual(a?.inputs["dialSteps"], .number(3))
        XCTAssertEqual(a?.inputs["dialDelta"], .number(-3))
        XCTAssertEqual(a?.description, "Dial 1 left")
        XCTAssertEqual(deck().action(for: .turn(dial: 0, delta: 1), dialCount: 4)?.commandRef, "vol-up")
        XCTAssertNil(deck().action(for: .turn(dial: 0, delta: 0), dialCount: 4))
        XCTAssertNil(deck().action(for: .turn(dial: 1, delta: 1), dialCount: 4), "dial 2 has nothing set")
    }

    func testPressAndTouch() {
        XCTAssertEqual(deck().action(for: .press(dial: 0), dialCount: 4)?.commandRef, "mute")
        XCTAssertNil(deck().action(for: .press(dial: 2), dialCount: 4))
        // The strip is 800 px across four dials: 0–199 is dial 1, 400–599 is dial 3.
        XCTAssertEqual(deck().action(for: .touch(x: 10), dialCount: 4)?.commandRef, "mute", "touch falls back to press")
        XCTAssertEqual(deck().action(for: .touch(x: 450), dialCount: 4)?.commandRef, "zoom-fit")
        XCTAssertEqual(deck().action(for: .touch(x: 9999), dialCount: 4)?.description, nil, "dial 4 has nothing set")
    }

    func testDeckFilesWithAndWithoutDials() throws {
        let old = #"{"schemaVersion":1,"id":"A","name":"Old","rows":3,"columns":5,"buttons":[]}"#
        let a = try JSONDecoder().decode(Deck.self, from: Data(old.utf8))
        XCTAssertNil(a.dials)
        let data = try JSONEncoder().encode(a)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("dials"), "decks without dials don't grow a dials key")
        let d = deck()
        XCTAssertEqual(try JSONDecoder().decode(Deck.self, from: JSONEncoder().encode(d)), d)
        XCTAssertEqual(d.dials?.map(\.index), [0, 2])
    }

    func testTouchStripReports() {
        let plus = StreamDeckModel.all.first { $0.dials == 4 }!
        XCTAssertEqual(plus.touchStripSize?.width, 800)
        XCTAssertNil(StreamDeckModel.all.first { $0.dials == 0 }!.touchStripSize)
        let jpeg = Data((0..<2500).map { UInt8($0 % 256) })
        let reports = plus.touchStripReports(jpeg: jpeg, width: 800, height: 100)
        XCTAssertEqual(reports.count, 3)
        XCTAssertTrue(reports.allSatisfy { $0.count == 1024 })
        let first = [UInt8](reports[0]), last = [UInt8](reports[2])
        XCTAssertEqual(Array(first[0..<16]), [0x02, 0x0C, 0, 0, 0, 0, 0x20, 0x03, 100, 0, 0, 0, 0, 0xF0, 0x03, 0])
        XCTAssertEqual(last[10], 1, "last page flagged")
        XCTAssertEqual(Int(last[11]) | Int(last[12]) << 8, 2, "page number")
        XCTAssertEqual(Int(last[13]) | Int(last[14]) << 8, 2500 - 2 * 1008)
        XCTAssertEqual(Array(first[16..<20]), [0, 1, 2, 3])
    }

    func testDialPressesFireOnceOnPressDown() {
        let plus = StreamDeckModel.all.first { $0.dials == 4 }!
        var t = StreamDeckKeyTracker()
        guard case .dialPress(let down)? = plus.parse([0x01, 0x03, 0x05, 0x00, 0x00, 1, 0, 0, 0]) else { return XCTFail() }
        XCTAssertEqual(t.pressed(down), [0])
        XCTAssertEqual(t.pressed(down), [], "held, not pressed again")
        guard case .dialPress(let up)? = plus.parse([0x01, 0x03, 0x05, 0x00, 0x00, 0, 0, 0, 0]) else { return XCTFail() }
        XCTAssertEqual(t.pressed(up), [])
        guard case .dialTurn(let dial, let delta)? = plus.parse([0x01, 0x03, 0x05, 0x00, 0x01, 0, 0xFE, 0, 0]) else { return XCTFail() }
        XCTAssertEqual(dial, 1); XCTAssertEqual(delta, -2)
    }

    func testHoldAndPressOnTheSameDial() {
        var d = Deck(id: "d", name: "D", rows: 2, columns: 4)
        d.set(DeckDial(index: 0, label: "Vox", press: "mute", hold: "solo"))
        d.set(DeckDial(index: 1, label: "Fx", press: "bypass"))
        XCTAssertNil(d.action(for: .press(dial: 0), dialCount: 4), "with a hold command, a press waits for the release")
        XCTAssertEqual(d.action(for: .release(dial: 0, heldFor: 0.2), dialCount: 4)?.commandRef, "mute")
        XCTAssertEqual(d.action(for: .release(dial: 0, heldFor: 0.8), dialCount: 4)?.commandRef, "solo")
        XCTAssertEqual(d.action(for: .release(dial: 0, heldFor: 0.8), dialCount: 4)?.description, "Dial 1 hold")
        XCTAssertEqual(d.action(for: .press(dial: 1), dialCount: 4)?.commandRef, "bypass", "without one, press runs on the way down")
        XCTAssertNil(d.action(for: .release(dial: 1, heldFor: 2), dialCount: 4))
        XCTAssertEqual(d.action(for: .longTouch(x: 50), dialCount: 4)?.commandRef, "solo")
        XCTAssertEqual(d.action(for: .longTouch(x: 250), dialCount: 4)?.commandRef, "bypass", "a long touch falls back to touch, then press")
    }

    func testDialPagesAndSwipes() {
        var d = Deck(id: "d", name: "D", rows: 2, columns: 4)
        d.set(DeckDial(index: 0, label: "Vox", right: "vox-up"))
        XCTAssertEqual(d.dialPageCount(dialCount: 4), 1)
        XCTAssertNil(d.dialPage(afterSwipeFrom: 700, to: 100, page: 0, dialCount: 4), "one page: a swipe does nothing")
        d.set(DeckDial(index: 9, label: "Reverb", right: "verb-up", touch: "verb-solo"))
        XCTAssertEqual(d.dialPageCount(dialCount: 4), 3)
        XCTAssertEqual(d.dialPage(afterSwipeFrom: 700, to: 100, page: 0, dialCount: 4), 1, "right to left: next page")
        XCTAssertEqual(d.dialPage(afterSwipeFrom: 100, to: 700, page: 0, dialCount: 4), 2, "left to right wraps to the last")
        XCTAssertEqual(d.dialPage(afterSwipeFrom: 700, to: 100, page: 2, dialCount: 4), 0)
        XCTAssertNil(d.dialPage(afterSwipeFrom: 400, to: 380, page: 0, dialCount: 4), "a wobble isn't a swipe")
        XCTAssertEqual(d.action(for: .turn(dial: 1, delta: 2), dialCount: 4, page: 2)?.commandRef, "verb-up")
        XCTAssertEqual(d.action(for: .turn(dial: 1, delta: 2), dialCount: 4, page: 2)?.description, "Dial 2 on page 3 right")
        XCTAssertNil(d.action(for: .turn(dial: 0, delta: 2), dialCount: 4, page: 2))
        XCTAssertEqual(d.action(for: .touch(x: 300), dialCount: 4, page: 2)?.commandRef, "verb-solo")
        XCTAssertEqual(d.action(for: .turn(dial: 0, delta: 1), dialCount: 4)?.commandRef, "vox-up")
    }

    func testTouchStripReportsAndDialTiming() {
        let plus = StreamDeckModel.all.first { $0.dials == 4 }!
        XCTAssertEqual(plus.parse([0x01, 0x02, 0x0E, 0x00, 0x01, 0x00, 0x2C, 0x01, 0x32, 0x00, 0, 0, 0, 0]), .touch(x: 300, y: 50))
        XCTAssertEqual(plus.parse([0x01, 0x02, 0x0E, 0x00, 0x02, 0x00, 0x2C, 0x01, 0x32, 0x00, 0, 0, 0, 0]), .longTouch(x: 300, y: 50))
        XCTAssertEqual(plus.parse([0x01, 0x02, 0x0E, 0x00, 0x03, 0x00, 0xBC, 0x02, 0x32, 0x00, 0x64, 0x00, 0x32, 0x00]), .swipe(fromX: 700, toX: 100))
        var t = DialPressTracker()
        let start = Date(timeIntervalSince1970: 1000)
        XCTAssertEqual(t.update([true, false, false, false], now: start), [.down(0)])
        XCTAssertEqual(t.update([true, true, false, false], now: start.addingTimeInterval(0.1)), [.down(1)])
        guard case .up(0, let a)? = t.update([false, true, false, false], now: start.addingTimeInterval(0.7)).first else { return XCTFail() }
        XCTAssertEqual(a, 0.7, accuracy: 0.001)
        guard case .up(1, let b)? = t.update([false, false, false, false], now: start.addingTimeInterval(0.9)).first else { return XCTFail() }
        XCTAssertEqual(b, 0.8, accuracy: 0.001)
    }
}
