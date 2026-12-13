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
}
