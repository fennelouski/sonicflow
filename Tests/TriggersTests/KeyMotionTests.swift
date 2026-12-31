import XCTest
@testable import Triggers

final class KeyMotionTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_000)
    func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

    func testAQuickPressStillDipsThenSpringsPastItsSizeAndSettles() {
        var m = KeyMotion()
        m.press(at: t0); m.release(at: at(0.01))
        XCTAssertEqual(m.frame(at: at(0.08)).scale, KeyMotion.dip, accuracy: 0.001, "a tap shorter than the dip still shows it")
        XCTAssertGreaterThan(m.frame(at: t0).light, 0, "it lights in the first picture")
        let after = stride(from: 0.08, to: 0.7, by: 0.01).map { m.frame(at: at($0)).scale }
        XCTAssertGreaterThan(after.max()!, 1.01, "springs past its size")
        XCTAssertFalse(m.isOver(at: at(0.3)))
        XCTAssertTrue(m.isOver(at: at(0.8)))
        XCTAssertEqual(m.frame(at: at(0.8)).scale, 1, accuracy: 0.01)
    }

    func testAHeldKeyStaysDown() {
        var m = KeyMotion()
        m.press(at: t0)
        XCTAssertEqual(m.frame(at: at(5)).scale, KeyMotion.dip, accuracy: 0.001)
        XCTAssertTrue(m.isOver(at: at(5)), "and needs no more pictures until it's let go")
        m.release(at: at(5))
        XCTAssertFalse(m.isOver(at: at(5.1)))
    }

    func testTheRingWaitsAndGoesOnUntilTheCommandEnds() {
        var m = KeyMotion()
        m.start(at: t0)
        XCTAssertEqual(m.frame(at: at(0.1)).ring, 0)
        XCTAssertEqual(m.frame(at: at(1)).ring, 1)
        XCTAssertNotEqual(m.frame(at: at(1)).turn, m.frame(at: at(1.3)).turn)
        XCTAssertFalse(m.isOver(at: at(600)))
        m.press(at: at(2))
        XCTAssertEqual(m.frame(at: at(3)).ring, 1, "another press doesn't hide that it's running")
        m.end(.done, at: at(4)); m.release(at: at(4))
        XCTAssertEqual(m.frame(at: at(4.3)).ring, 0)
        XCTAssertEqual(m.frame(at: at(4.3)).mark, .done)
        XCTAssertTrue(m.isOver(at: at(5.1)))
        XCTAssertNil(m.frame(at: at(5.1)).mark)
    }

    func testACommandOverAtOnceShowsThePressAndThenTheMark() {
        var m = KeyMotion()
        m.press(at: t0); m.start(at: at(0.005)); m.end(.failed, at: at(0.01)); m.release(at: at(0.05))
        XCTAssertNil(m.frame(at: at(0.1)).mark)
        XCTAssertEqual(m.frame(at: at(0.4)).mark, .failed)
        XCTAssertNotEqual(m.frame(at: at(0.25)).shift, 0, "a failure shakes")
        XCTAssertFalse(m.isOver(at: at(1.4)), "and stays longer than a check")
    }

    func testReducedMotionKeepsTheLightAndTheMarksAndMovesNothing() {
        var m = KeyMotion(calm: true)
        m.press(at: t0); m.start(at: t0); m.release(at: at(0.05)); m.nudge(1, at: t0)
        var frames = stride(from: 0.0, to: 2, by: 0.05).map { m.frame(at: at($0)) }
        m.end(.failed, at: at(2))
        frames += stride(from: 2.0, to: 4, by: 0.05).map { m.frame(at: at($0)) }
        for f in frames { XCTAssertEqual(f.scale, 1); XCTAssertEqual(f.shift, 0); XCTAssertEqual(f.turn, 0); XCTAssertEqual(f.markScale, 1) }
        XCTAssertTrue(frames.contains { $0.light > 0 }); XCTAssertTrue(frames.contains { $0.ring > 0 }); XCTAssertTrue(frames.contains { $0.mark == .failed })
    }

    func testANewDeckSpreadsFromThePressedKey() {
        XCTAssertEqual(KeyMotion.delay(for: 7, from: 7, columns: 5), 0)
        XCTAssertLessThan(KeyMotion.delay(for: 8, from: 7, columns: 5), KeyMotion.delay(for: 14, from: 7, columns: 5))
        XCTAssertEqual(KeyMotion.delay(for: 0, from: nil, columns: 5), 0)
        var m = KeyMotion()
        m.press(at: t0); m.start(at: t0); m.arrive(at: at(1), delay: 0.1)
        XCTAssertEqual(m.frame(at: at(1.05)).opacity, 0)
        XCTAssertEqual(m.frame(at: at(1.05)).ring, 0, "the old key's command isn't this key's")
        XCTAssertTrue(m.isOver(at: at(2)))
        XCTAssertEqual(m.frame(at: at(2)).opacity, 1)
    }

    func testTheTrackerTellsWhichKeysCameUp() {
        var k = StreamDeckKeyTracker()
        XCTAssertEqual(k.update([true, false]).down, [0])
        let next = k.update([false, true])
        XCTAssertEqual(next.down, [1]); XCTAssertEqual(next.up, [0])
    }
}
