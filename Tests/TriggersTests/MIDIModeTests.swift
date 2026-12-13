import XCTest
@testable import Triggers
import Engine

final class MIDIModeTests: XCTestCase {
    func testEncoderDecoding() {
        XCTAssertEqual([1, 3, 127, 125, 0, 64].map { MIDIInput.decode($0, .twosComplement) }, [1, 3, -1, -3, 0, 0])
        XCTAssertEqual([65, 67, 63, 61, 64].map { MIDIInput.decode($0, .offset64) }, [1, 3, -1, -3, 0])
        XCTAssertEqual([1, 3, 65, 67, 0, 64].map { MIDIInput.decode($0, .signBit) }, [1, 3, -1, -3, 0, 0])
    }

    func midi(_ kind: MIDIInput.Kind, _ number: Int, _ value: Int) -> InputEvent {
        .midi(kind: kind, channel: 1, number: number, value: value, source: nil)
    }
    func midi(_ value: Int) -> InputEvent { midi(.note, 36, value)
    }

    func testModesMatch() {
        let press = TriggerInput.midi(MIDIInput(kind: .note, number: 36))
        let release = TriggerInput.midi(MIDIInput(kind: .note, number: 36, mode: .release))
        let value = TriggerInput.midi(MIDIInput(kind: .cc, number: 7, mode: .value))
        let enc = TriggerInput.midi(MIDIInput(kind: .cc, number: 16, mode: .relative, encoding: .offset64))
        XCTAssertTrue(TriggerResolver.matches(press, midi(100)))
        XCTAssertFalse(TriggerResolver.matches(press, midi(0)))
        XCTAssertTrue(TriggerResolver.matches(release, midi(0)))
        XCTAssertFalse(TriggerResolver.matches(release, midi(100)))
        XCTAssertTrue(TriggerResolver.matches(value, midi(.cc, 7, 0)), "a fader at zero still counts")
        XCTAssertTrue(TriggerResolver.matches(enc, midi(.cc, 16, 65)))
        XCTAssertFalse(TriggerResolver.matches(enc, midi(.cc, 16, 64)), "64 is no turn for offset encoders")
        XCTAssertEqual(MIDIInput(kind: .cc, number: 16, mode: .relative).display, "CC 16 (endless encoder)")
        XCTAssertNil(MIDIInput(kind: .cc, number: 1, mode: .press).mode, "press is stored as nothing, so files stay the same")
    }

    func testPressAndReleaseOnOnePadRunDifferentCommands() {
        let fired = Locked<[String]>([])
        let router = TriggerRouter(fire: { t, _ in fired.mutate { $0.append(t.commandID) } })
        router.triggers = [Trigger(input: .midi(MIDIInput(kind: .note, number: 36)), commandID: "talk on"),
                           Trigger(input: .midi(MIDIInput(kind: .note, number: 36, mode: .release)), commandID: "talk off")]
        let t0 = Date()
        router.handle(midi(90), now: t0)
        router.handle(midi(0), now: t0.addingTimeInterval(0.01))
        XCTAssertEqual(fired.value, ["talk on", "talk off"], "a release right after a press isn't debounced away")
    }

    func testEncoderTurnsAreCombinedNotDropped() {
        let fired = Locked<[[String: JSONValue]]>([])
        let router = TriggerRouter(fireWithInputs: { _, _, inputs in fired.mutate { $0.append(inputs) } })
        router.debounce = 0.05
        router.triggers = [Trigger(input: .midi(MIDIInput(kind: .cc, number: 16, mode: .relative)), commandID: "nudge")]
        let t0 = Date()
        router.handle(midi(.cc, 16, 1), now: t0)
        for i in 1...5 { router.handle(midi(.cc, 16, 2), now: t0.addingTimeInterval(Double(i) * 0.005)) }
        let done = expectation(description: "flush")
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { done.fulfill() }
        wait(for: [done], timeout: 1)
        XCTAssertEqual(fired.value.count, 2)
        XCTAssertEqual(fired.value.first?["dialDelta"], .number(1))
        XCTAssertEqual(fired.value.last?["dialDelta"], .number(10), "five turns of 2 in one window run once with all ten steps")
        XCTAssertEqual(fired.value.last?["dialSteps"], .number(10))
    }

    func testFaderSendsItsLastValue() {
        let fired = Locked<[[String: JSONValue]]>([])
        let router = TriggerRouter(fireWithInputs: { _, _, inputs in fired.mutate { $0.append(inputs) } })
        router.triggers = [Trigger(input: .midi(MIDIInput(kind: .cc, number: 7, mode: .value)), commandID: "level")]
        let t0 = Date()
        router.handle(midi(.cc, 7, 10), now: t0)
        router.handle(midi(.cc, 7, 60), now: t0.addingTimeInterval(0.01))
        router.handle(midi(.cc, 7, 127), now: t0.addingTimeInterval(0.02))
        let done = expectation(description: "flush")
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { done.fulfill() }
        wait(for: [done], timeout: 1)
        XCTAssertEqual(fired.value.map { $0["midiValue"] }, [.number(10), .number(127)])
        XCTAssertEqual(fired.value.last?["midiValue01"], .number(1))
    }

    func testOldTriggerFilesStillRead() throws {
        let old = #"{"kind":"cc","channel":1,"number":7}"#
        let m = try JSONDecoder().decode(MIDIInput.self, from: Data(old.utf8))
        XCTAssertEqual(m.effectiveMode, .press)
        let t = try JSONDecoder().decode(Trigger.self, from: JSONEncoder().encode(Trigger(id: "x", input: .midi(m), commandID: "c")))
        XCTAssertNil(t.leftCommandID)
    }

    func testLearnGuessesTheKindOfControl() {
        func g(_ v: [Int]) -> String { MIDIInput.guessMode(values: v).map { "\($0.mode)" + ($0.encoding.map { " \($0)" } ?? "") } ?? "nil" }
        XCTAssertEqual(g([127, 0]), "nil", "too little to tell")
        XCTAssertEqual(g([127, 0, 127, 0]), "press")
        XCTAssertEqual(g([1, 1, 1, 2, 1, 1]), "relative twosComplement")
        XCTAssertEqual(g([127, 127, 126, 127]), "relative twosComplement")
        XCTAssertEqual(g([65, 65, 66, 65]), "relative offset64")
        XCTAssertEqual(g([63, 63, 62, 63, 65]), "relative offset64")
        XCTAssertEqual(g([1, 1, 65, 65, 66, 65]), "relative signBit")
        XCTAssertEqual(g(Array(20...60)), "value", "a fader sweep")
        XCTAssertEqual(g([10, 11, 12, 13, 14]), "value", "a slow knob turn isn't an encoder: no repeats")
    }
}
