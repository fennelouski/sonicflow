import XCTest
@testable import Engine

final class DeckEditingTests: XCTestCase {
    func deck() -> Deck {
        Deck(id: "d", name: "D", rows: 2, columns: 3, buttons: [
            DeckButton(position: 0, label: "Play", commandID: "play", color: "#00FF00"),
            DeckButton(position: 2, label: "Stop", commandID: "stop"),
        ])
    }

    func testCopyAndPasteMakesANewKeyInPlace() throws {
        let d = deck()
        let text = DeckEditing.encode(d.button(at: 0)!)
        let copied = try XCTUnwrap(DeckEditing.decode(text))
        XCTAssertNil(DeckEditing.decode("Play"))
        let pasted = DeckEditing.paste(copied, at: 2, into: d)
        XCTAssertEqual(pasted.button(at: 2)?.label, "Play")
        XCTAssertEqual(pasted.button(at: 2)?.color, "#00FF00")
        XCTAssertNotEqual(pasted.button(at: 2)?.id, d.button(at: 0)?.id)
        XCTAssertEqual(pasted.buttons.count, 2, "Stop was replaced")
        XCTAssertEqual(DeckEditing.paste(copied, at: 6, into: d), d, "off the grid")
    }

    func testDuplicateGoesToTheNextFreeKeyAndWrapsRound() {
        let d = deck()
        XCTAssertEqual(DeckEditing.duplicate(at: 0, in: d)?.position, 1)
        XCTAssertEqual(DeckEditing.duplicate(at: 2, in: d)?.position, 3)
        var full = d
        for p in [1, 3, 4] { full = DeckEditing.paste(d.button(at: 0)!, at: p, into: full) }
        XCTAssertEqual(DeckEditing.duplicate(at: 4, in: full)?.position, 5)
        full = DeckEditing.paste(d.button(at: 0)!, at: 5, into: full)
        XCTAssertNil(DeckEditing.duplicate(at: 0, in: full), "no free key")
        XCTAssertNil(DeckEditing.duplicate(at: 1, in: d), "no key to copy")
        var sub = d; sub.parentID = "p"
        XCTAssertNotEqual(DeckEditing.nextFree(after: 4, in: sub), sub.backPosition, "a sub-deck's Back key stays free")
    }

    func testHistoryMergesTypingAndRedoes() {
        var h = DeckHistory()
        let t0 = Date()
        var a = deck(), b = a, c = a
        b.name = "B"; c.name = "C"
        h.record(a, key: 0, at: t0)
        h.record(b, key: 0, at: t0.addingTimeInterval(0.5))
        XCTAssertEqual(h.undo(current: c), a, "two quick edits to one key are one step")
        XCTAssertFalse(h.canUndo)
        XCTAssertEqual(h.redo(current: a), c)
        XCTAssertTrue(h.canUndo)
        XCTAssertEqual(h.undo(current: c), a)
        a.name = "A2"
        h.record(c, key: 1, at: t0)
        XCTAssertFalse(h.canRedo, "a new change drops the redo")
        h.record(a, key: 1, at: t0.addingTimeInterval(2))
        XCTAssertEqual(h.undo(current: b), a)
        XCTAssertEqual(h.undo(current: a), c)
        var small = DeckHistory(limit: 2)
        for i in 0..<5 { var x = deck(); x.name = "\(i)"; small.record(x, key: nil) }
        XCTAssertEqual(small.undo(current: deck())?.name, "4")
        XCTAssertEqual(small.undo(current: deck())?.name, "3")
        XCTAssertNil(small.undo(current: deck()))
    }
}
