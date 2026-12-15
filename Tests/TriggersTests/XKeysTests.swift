import XCTest
@testable import Triggers
@testable import Engine

final class XKeysTests: XCTestCase {
    func testModelsByProductID() {
        XCTAssertEqual(XKeysModel.model(productID: 0x0405)?.model.name, "X-keys XK-24")
        XCTAssertEqual(XKeysModel.model(productID: 0x0405)?.hardwareMode, false, "the XK-24's factory default sends key reports")
        XCTAssertEqual(XKeysModel.model(productID: 0x0404)?.hardwareMode, true)
        XCTAssertEqual(XKeysModel.model(productID: 0x0441)?.model.name, "X-keys XK-80")
        XCTAssertEqual(XKeysModel.model(productID: 0x0438)?.model.isPedal, true)
        XCTAssertNil(XKeysModel.model(productID: 0x0060), "a Stream Deck's ID isn't an X-keys")
        XCTAssertEqual(Set(XKeysModel.all.flatMap { $0.dataPIDs + $0.hardwareModePIDs }).count, 16, "no ID belongs to two models")
    }

    func testXK24ReportsByColumn() {
        let xk24 = XKeysModel.model(named: "X-keys XK-24")!
        // With the report ID: 0, unit ID 0, program switch 0, then columns 1 to 4.
        var r = [UInt8](repeating: 0, count: 33)
        r[3] = 0b0000_0011   // column 1, keys 0 and 1
        r[5] = 0b0010_0000   // column 3, row 6: key 21
        XCTAssertEqual(xk24.pressedKeys(r), [0, 1, 21])
        XCTAssertEqual(xk24.pressedKeys(Array(r.dropFirst())), [0, 1, 21], "macOS may leave out the report ID")
        r[2] = 214
        XCTAssertNil(xk24.pressedKeys(r), "a descriptor reply isn't key data")
        r[2] = 2
        XCTAssertEqual(xk24.pressedKeys(r), [0, 1, 21], "the state that Generate Data asked for")
        r[5] = 0b1100_0000
        XCTAssertEqual(xk24.pressedKeys(r), [0, 1], "rows 7 and 8 don't exist on an XK-24")
        XCTAssertEqual(xk24.keyIndexes.count, 24)
        XCTAssertEqual(xk24.keyIndexes.prefix(7), [0, 1, 2, 3, 4, 5, 8])
        XCTAssertNil(xk24.pressedKeys([0, 0, 0]), "too short")
    }

    func testXK80AndPedal() {
        let xk80 = XKeysModel.model(named: "X-keys XK-80")!
        var r = [UInt8](repeating: 0, count: 32)
        r[2 + 9] = 0b1000_0000
        XCTAssertEqual(xk80.pressedKeys(r), [79], "column 10, row 8 is the last key")
        XCTAssertEqual(xk80.keyName(79), "Column 10, row 8")
        let pedal = XKeysModel.model(named: "X-keys foot pedal")!
        var p = [UInt8](repeating: 0, count: 32)
        p[2] = 0x02 | 0x08
        XCTAssertEqual(pedal.pressedKeys(p), [0, 2], "left and right")
        XCTAssertEqual(pedal.keyName(1), "Middle pedal")
        XCTAssertNil(pedal.backlightReport(key: 0, .on), "the pedal has no lights")
    }

    /// macOS hands over reports without the report ID byte, 32 bytes, with a time stamp after the key bytes
    /// (an XK-16 log quoted on SoundFlow's forum). A report where only the time stamp moved is no press.
    func testTimeStampAloneIsNoPress() {
        let xk24 = XKeysModel.model(named: "X-keys XK-24")!
        var a = [UInt8](repeating: 0, count: 32)
        a[1] = 1; a[2] = 0x01
        var b = a
        b[6] = 0x67; b[7] = 0x78; b[8] = 0x01; b[9] = 0x02
        var t = XKeysKeyTracker()
        XCTAssertEqual(t.update(xk24.pressedKeys(a)!).pressed, [0])
        let again = t.update(xk24.pressedKeys(b)!)
        XCTAssertEqual(again.pressed, []); XCTAssertEqual(again.released, [])
    }

    func testTrackerAndOutputReports() {
        var t = XKeysKeyTracker()
        XCTAssertEqual(t.update([3]).pressed, [3])
        let next = t.update([3, 9])
        XCTAssertEqual(next.pressed, [9]); XCTAssertEqual(next.released, [])
        XCTAssertEqual(t.update([]).released, [3, 9])
        let xk24 = XKeysModel.model(named: "X-keys XK-24")!
        XCTAssertEqual(Array(xk24.backlightReport(key: 9, .flash, secondColor: true)!.prefix(4)), [0, 181, 41, 2])
        XCTAssertEqual(xk24.backlightReport(key: 9, .on)!.count, 36)
        XCTAssertNil(xk24.backlightReport(key: 6, .on), "row 7 isn't a key")
        XCTAssertEqual(Array(XKeysModel.generateDataReport.prefix(2)), [0, 177])
    }

    func testKeypadTriggers() {
        let any = Trigger(input: .keypad(KeypadInput(key: 8)), commandID: "a")
        let xk24 = Trigger(input: .keypad(KeypadInput(device: "X-keys XK-24", key: 8)), commandID: "b", scope: .app(bundleID: "com.avid.ProTools"))
        XCTAssertTrue(TriggerResolver.matches(any.input, .keypad(device: "X-keys XK-80", key: 8)))
        XCTAssertFalse(TriggerResolver.matches(xk24.input, .keypad(device: "X-keys XK-80", key: 8)))
        XCTAssertFalse(TriggerResolver.matches(any.input, .keypad(device: "X-keys XK-80", key: 9)))
        let hit = TriggerResolver.resolve(.keypad(device: "X-keys XK-24", key: 8), context: InputContext(bundleID: "com.avid.ProTools"), triggers: [any, xk24])
        XCTAssertEqual(hit?.commandID, "b", "the app-scoped trigger wins in its app")
        XCTAssertEqual(TriggerResolver.input(from: .keypad(device: "X-keys XK-24", key: 8)), .keypad(KeypadInput(device: "X-keys XK-24", key: 8)))
        XCTAssertEqual(xk24.input.displayName, "X-keys XK-24, column 2, row 1")
        XCTAssertEqual(TriggerInput.keypad(KeypadInput(device: "X-keys foot pedal", key: 2)).displayName, "X-keys foot pedal, right pedal")
        XCTAssertEqual(xk24.input.kindName, "Keypad")
        // Saved and read back as JSON, like the library does.
        let data = try! JSONEncoder().encode(xk24)
        XCTAssertEqual(try! JSONDecoder().decode(Trigger.self, from: data), xk24)
    }

    func testBacklightsFollowTriggersAndRuns() {
        let xk24 = XKeysModel.model(named: "X-keys XK-24")!
        let triggers = [
            Trigger(input: .keypad(KeypadInput(key: 0)), commandID: "save"),
            Trigger(input: .keypad(KeypadInput(device: "X-keys XK-80", key: 1)), commandID: "other-model"),
            Trigger(input: .keypad(KeypadInput(device: "X-keys XK-24", key: 8)), commandID: "bounce"),
            Trigger(input: .keypad(KeypadInput(key: 8)), commandID: "any-keypad"),
            Trigger(input: .keypad(KeypadInput(key: 9)), commandID: "off", enabled: false),
            Trigger(input: .hotkey(KeyChord(parsing: "cmd+s")!), commandID: "save"),
        ]
        let bound = XKeysLights.bound(triggers, model: xk24)
        XCTAssertEqual(bound, [0: "save", 8: "bounce"], "this model's trigger wins; other models and turned-off triggers don't light")

        let idle = XKeysLights(model: xk24, bound: bound)
        XCTAssertEqual(idle.keys[0], .init(first: .on, second: .off))
        XCTAssertEqual(idle.keys[1], .dark)
        let first = idle.reports(from: nil)
        XCTAssertEqual(first.count, 48, "every key's two lights when the keypad connects")
        XCTAssertEqual(Array(first[0].prefix(4)), [0, 181, 0, 1])
        XCTAssertEqual(Array(first[1].prefix(4)), [0, 181, 32, 0], "the second colour is 32 keys on")
        XCTAssertTrue(first.allSatisfy { $0.count == 36 })

        let running = XKeysLights(model: xk24, bound: bound, running: ["bounce"])
        XCTAssertEqual(running.reports(from: idle).map { Array($0.prefix(4)) }, [[0, 181, 8, 0], [0, 181, 40, 2]], "only the running key changes: blue off, red flashing")
        let failed = XKeysLights(model: xk24, bound: bound, failed: ["bounce"])
        XCTAssertEqual(failed.reports(from: running).map { Array($0.prefix(4)) }, [[0, 181, 40, 1]], "red stays on after a failure")
        XCTAssertEqual(idle.reports(from: idle), [])

        // A key whose deck key a state rule lights shows both colours; the running rule alone doesn't count.
        var loop = DeckButton(id: "loop", position: 0, label: "Loop", commandID: "save",
                              stateRules: [StateRule(key: "app.loop", equals: .bool(true), color: "#333333")])
        loop.stateRules.append(StateRule(key: "command.bounce.running", equals: .bool(true), color: "#1F3B35"))
        let decks = [Deck(id: "d", name: "D", buttons: [loop, DeckButton(id: "b", position: 1, label: "Bounce", commandID: "bounce",
                                                                         stateRules: [StateRule(key: "command.bounce.running", equals: .bool(true), color: "#1F3B35")])])]
        XCTAssertEqual(XKeysLights.lit(decks, state: ["app.loop": .bool(true), "command.bounce.running": .bool(true)]), ["save"])
        XCTAssertEqual(XKeysLights.lit(decks, state: ["app.loop": .bool(false)]), [])
        let looping = XKeysLights(model: xk24, bound: bound, lit: ["save", "bounce"])
        XCTAssertEqual(looping.keys[0], .init(first: .on, second: .on))
        XCTAssertEqual(looping.reports(from: idle).map { Array($0.prefix(4)) }, [[0, 181, 32, 1], [0, 181, 40, 1]], "only the red lights change")
        XCTAssertEqual(XKeysLights(model: xk24, bound: bound, running: ["bounce"], lit: ["bounce"]).keys[8], .init(first: .off, second: .flash), "running wins")

        let pedal = XKeysModel.model(named: "X-keys foot pedal")!
        XCTAssertEqual(XKeysLights(model: pedal, bound: [0: "play"]).reports(from: nil), [], "the pedal has no lights")
    }
}
