import XCTest
import Engine
@testable import Triggers
import Actions

final class TriggersTests: XCTestCase {
    let ctrlN = KeyChord("n", [.ctrl])

    func testMostSpecificScopeWins() {
        let global = Trigger(id: "G", input: .hotkey(ctrlN), commandID: "global")
        let app = Trigger(id: "A", input: .hotkey(ctrlN), commandID: "pt", scope: .app(bundleID: "com.avid.ProTools"))
        let win = Trigger(id: "W", input: .hotkey(ctrlN), commandID: "mix", scope: .window(bundleID: "com.avid.ProTools", titlePattern: "Mix:*"))
        let all = [global, app, win]
        XCTAssertEqual(TriggerResolver.resolve(.key(ctrlN), context: .init(bundleID: "com.apple.Safari"), triggers: all)?.id, "G")
        XCTAssertEqual(TriggerResolver.resolve(.key(ctrlN), context: .init(bundleID: "com.avid.ProTools", windowTitle: "Edit: Song"), triggers: all)?.id, "A")
        XCTAssertEqual(TriggerResolver.resolve(.key(ctrlN), context: .init(bundleID: "com.avid.ProTools", windowTitle: "Mix: Song"), triggers: all)?.id, "W")
        XCTAssertNil(TriggerResolver.resolve(.key(KeyChord("m", [.ctrl])), context: .init(), triggers: all))
    }

    func testAppScopedTriggerDoesNotFireElsewhere() {
        let app = Trigger(input: .hotkey(ctrlN), commandID: "pt", scope: .app(bundleID: "com.avid.ProTools"))
        XCTAssertNil(TriggerResolver.resolve(.key(ctrlN), context: .init(bundleID: "com.apple.Safari"), triggers: [app]))
    }

    func testDisabledTriggersAreIgnored() {
        let t = Trigger(input: .hotkey(ctrlN), commandID: "x", enabled: false)
        XCTAssertNil(TriggerResolver.resolve(.key(ctrlN), context: .init(), triggers: [t]))
    }

    func testMIDIMatching() {
        let t = Trigger(input: .midi(MIDIInput(kind: .note, channel: 10, number: 36)), commandID: "x")
        XCTAssertNotNil(TriggerResolver.resolve(.midi(kind: .note, channel: 10, number: 36, value: 100, source: "Pads"), context: .init(), triggers: [t]))
        XCTAssertNil(TriggerResolver.resolve(.midi(kind: .note, channel: 10, number: 36, value: 0, source: nil), context: .init(), triggers: [t]), "note off is not a press")
        XCTAssertNil(TriggerResolver.resolve(.midi(kind: .note, channel: 1, number: 36, value: 100, source: nil), context: .init(), triggers: [t]))
        let anyChannel = Trigger(input: .midi(MIDIInput(kind: .cc, number: 64)), commandID: "foot")
        XCTAssertNotNil(TriggerResolver.resolve(.midi(kind: .cc, channel: 3, number: 64, value: 127, source: nil), context: .init(), triggers: [anyChannel]))
    }

    func testMIDIParsing() {
        XCTAssertEqual(MIDIParser.event(status: 0x99, data1: 36, data2: 100, source: nil), .midi(kind: .note, channel: 10, number: 36, value: 100, source: nil))
        XCTAssertEqual(MIDIParser.event(status: 0x80, data1: 36, data2: 64, source: nil), .midi(kind: .note, channel: 1, number: 36, value: 0, source: nil))
        let w = MIDIParser.umpWord(status: 0xB0, data1: 64, data2: 127)
        XCTAssertEqual(MIDIParser.event(umpWord: w, source: "FS"), .midi(kind: .cc, channel: 1, number: 64, value: 127, source: "FS"))
        XCTAssertNil(MIDIParser.event(umpWord: 0x1000_0000, source: nil))
    }

    func testOSCWildcardAddresses() {
        let t = Trigger(input: .osc(address: "/sonicflow/run/*"), commandID: "x")
        XCTAssertNotNil(TriggerResolver.resolve(.osc(OSCMessage("/sonicflow/run/print")), context: .init(), triggers: [t]))
        XCTAssertNil(TriggerResolver.resolve(.osc(OSCMessage("/other")), context: .init(), triggers: [t]))
    }

    func testConflicts() {
        let a = Trigger(id: "A", input: .hotkey(ctrlN), commandID: "1")
        let b = Trigger(id: "B", input: .hotkey(ctrlN), commandID: "2")
        let sys = Trigger(id: "S", input: .hotkey(KeyChord("space", [.cmd])), commandID: "3")
        let pt = Trigger(id: "P", input: .hotkey(KeyChord("n", [.cmd, .shift])), commandID: "4", scope: .app(bundleID: "com.avid.ProTools"))
        let logicOnly = Trigger(id: "L", input: .hotkey(KeyChord("t", [.cmd])), commandID: "5", scope: .app(bundleID: "com.apple.logic10"))
        let c = ConflictChecker.conflicts(in: [a, b, sys, pt, logicOnly])
        XCTAssertTrue(c.contains { $0.triggerID == "A" && $0.kind == .duplicate(otherTriggerID: "B") })
        XCTAssertTrue(c.contains { $0.triggerID == "S" && $0.message == "macOS uses this shortcut for Spotlight." })
        XCTAssertTrue(c.contains { $0.triggerID == "P" && $0.message.hasPrefix("Pro Tools uses this shortcut for New Track") })
        XCTAssertFalse(c.contains { $0.triggerID == "L" }, "Ableton's Cmd+T doesn't matter for a Logic-only trigger")
    }

    func testLearnModeInput() {
        XCTAssertEqual(TriggerResolver.input(from: .midi(kind: .cc, channel: 2, number: 7, value: 99, source: "X")),
                       .midi(MIDIInput(kind: .cc, channel: 2, number: 7, source: "X")))
    }

    // MARK: Stream Deck

    func testImageReportsSplitIntoPages() {
        let xl = StreamDeckModel.model(productID: 0x006C)!
        XCTAssertEqual(xl.keyCount, 32)
        let jpeg = Data((0..<2500).map { UInt8($0 % 251) })
        let reports = xl.imageReports(key: 5, jpeg: jpeg)
        XCTAssertEqual(reports.count, 3)
        XCTAssertTrue(reports.allSatisfy { $0.count == 1024 })
        let first = [UInt8](reports[0]), last = [UInt8](reports[2])
        XCTAssertEqual(Array(first[0..<4]), [0x02, 0x07, 5, 0])
        XCTAssertEqual(Int(first[4]) | Int(first[5]) << 8, 1016)
        XCTAssertEqual(Array(last[2..<4]), [5, 1])
        XCTAssertEqual(Int(last[6]) | Int(last[7]) << 8, 2, "page number")
        XCTAssertEqual(Int(last[4]) | Int(last[5]) << 8, 2500 - 2032)
        let payload = reports.enumerated().flatMap { i, r -> [UInt8] in
            let b = [UInt8](r); let n = Int(b[4]) | Int(b[5]) << 8; return Array(b[8..<(8 + n)])
        }
        XCTAssertEqual(Data(payload), jpeg)
    }

    func testV2KeyReportsAndTracker() {
        let mk2 = StreamDeckModel.model(productID: 0x0080)!
        var report = [UInt8](repeating: 0, count: 4 + 15)
        report[0] = 0x01; report[4 + 7] = 1
        XCTAssertEqual(mk2.parse(report), .keys((0..<15).map { $0 == 7 }))
        var tracker = StreamDeckKeyTracker()
        XCTAssertEqual(tracker.pressed((0..<15).map { $0 == 7 }), [7])
        XCTAssertEqual(tracker.pressed((0..<15).map { $0 == 7 }), [], "held key doesn't repeat")
        XCTAssertEqual(tracker.pressed((0..<15).map { $0 == 7 || $0 == 2 }), [2])
    }

    func testPlusDialReports() {
        let plus = StreamDeckModel.model(productID: 0x0084)!
        XCTAssertEqual(plus.dials, 4)
        XCTAssertEqual(plus.parse([0x01, 0x03, 0x05, 0x00, 0x01, 0x00, 0xFE, 0x00, 0x00]), .dialTurn(dial: 1, delta: -2))
        XCTAssertEqual(plus.parse([0x01, 0x03, 0x05, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00]), .dialPress([false, true, false, false]))
    }

    func testNeoHasEightKeysWithImages() {
        let neo = StreamDeckModel.model(productID: 0x009A)!
        XCTAssertEqual(neo.name, "Stream Deck Neo")
        XCTAssertEqual(neo.keyCount, 8)
        XCTAssertTrue(neo.supportsImages)
        // Keys 1 and 8 down; the two touch keys after them are left out.
        XCTAssertEqual(neo.parse([0x01, 0x00, 0x0A, 0x00, 1, 0, 0, 0, 0, 0, 0, 1, 1, 1]), .keys([true, false, false, false, false, false, false, true]))
    }

    func testPedalHasThreeKeysAndNoScreens() {
        let pedal = StreamDeckModel.model(productID: 0x0086)!
        XCTAssertEqual(pedal.keyCount, 3)
        XCTAssertFalse(pedal.supportsImages)
        // Left and right pedals down.
        XCTAssertEqual(pedal.parse([0x01, 0x00, 0x03, 0x00, 1, 0, 1]), .keys([true, false, true]))
        XCTAssertNil(pedal.parse([0x01, 0x00, 0x03, 0x00, 1]))
    }

    func testBrightnessReport() {
        let xl = StreamDeckModel.model(productID: 0x008F)!
        XCTAssertEqual(Array(xl.brightnessReport(150)[0..<3]), [0x03, 0x08, 100])
    }

    func testRouterScopesLearnsAndDebounces() {
        final class Box: @unchecked Sendable { var fired: [String] = []; var learned: InputEvent?; var app = "com.avid.ProTools" }
        let box = Box()
        let chord = KeyChord("n", [.ctrl])
        let router = TriggerRouter(context: { InputContext(bundleID: box.app) }, fire: { t, _ in box.fired.append(t.commandID) })
        router.triggers = [
            Trigger(input: .hotkey(chord), commandID: "global"),
            Trigger(input: .hotkey(chord), commandID: "pt", scope: .app(bundleID: "com.avid.ProTools")),
        ]
        let t0 = Date()
        XCTAssertTrue(router.handle(.key(chord), now: t0))
        XCTAssertTrue(router.handle(.key(chord), now: t0.addingTimeInterval(0.01)), "bounce is swallowed")
        box.app = "com.apple.Finder"
        XCTAssertTrue(router.handle(.key(chord), now: t0.addingTimeInterval(1)))
        XCTAssertEqual(box.fired, ["pt", "global"])
        XCTAssertFalse(router.handle(.key(KeyChord("x"))), "unbound keys pass through")

        router.learn { box.learned = $0 }
        XCTAssertFalse(router.handle(.midi(kind: .note, channel: 1, number: 60, value: 0, source: nil)), "note off isn't learned")
        XCTAssertTrue(router.handle(.midi(kind: .note, channel: 1, number: 60, value: 100, source: "nanoKEY")))
        XCTAssertEqual(box.learned, .midi(kind: .note, channel: 1, number: 60, value: 100, source: "nanoKEY"))
        XCTAssertFalse(router.isLearning)
        XCTAssertEqual(box.fired.count, 2, "learning doesn't run anything")
    }

    func testOSCListenerReceivesMessagesAndBundles() throws {
        final class Box: @unchecked Sendable { let lock = NSLock(); var got: [String] = []
            func add(_ s: String) { lock.lock(); got.append(s); lock.unlock() }
            var all: [String] { lock.lock(); defer { lock.unlock() }; return got } }
        let box = Box()
        let listener = OSCListener(port: 0) { m, _ in box.add(m.address) }
        try listener.start(bindAddress: "127.0.0.1")
        defer { listener.stop() }
        try UDP.send(OSCMessage("/sonicflow/run", [.string("x")]).encoded(), host: "127.0.0.1", port: listener.boundPort)
        // A bundle with two messages.
        var bundle = Data("#bundle".utf8) + Data([0]) + Data(repeating: 0, count: 7) + Data([1])
        for m in [OSCMessage("/a"), OSCMessage("/b", [.int(1)])] {
            let e = m.encoded()
            bundle += Data([0, 0, UInt8(e.count >> 8), UInt8(e.count & 0xFF)]) + e
        }
        try UDP.send(bundle, host: "127.0.0.1", port: listener.boundPort)
        let deadline = Date().addingTimeInterval(2)
        while box.all.count < 3 && Date() < deadline { usleep(10_000) }
        XCTAssertEqual(box.all, ["/sonicflow/run", "/a", "/b"])
    }
}

final class StreamDeckModuleTests: XCTestCase {
    func testModulesUseTheirParentModelsProtocol() {
        let m32 = StreamDeckModel.model(productID: 0x00BA)!
        XCTAssertEqual(m32.keyCount, 32)
        XCTAssertTrue(m32.supportsImages)
        var report = [UInt8](repeating: 0, count: 4 + 32); report[0] = 0x01; report[4 + 9] = 1
        XCTAssertEqual(m32.parse(report), .keys((0..<32).map { $0 == 9 }), "keys from byte 4, as on the XL")

        let m15 = StreamDeckModel.model(productID: 0x00B9)!
        XCTAssertEqual(m15.imageSize, 72)
        XCTAssertTrue(m15.rotate180)
        XCTAssertTrue(m15.name.hasPrefix("Stream Deck"), "device triggers match Stream Deck*")

        for id in [0x00B8, 0x00B3] {
            let m6 = StreamDeckModel.model(productID: id)!
            XCTAssertEqual(m6.keyCount, 6)
            XCTAssertFalse(m6.supportsImages, "Mini protocol: no images yet")
            XCTAssertEqual(m6.parse([0x01, 0, 1, 0, 0, 0, 0]), .keys([false, true, false, false, false, false]))
        }
    }

    func testGlobalKeyWarnings() {
        XCTAssertEqual(ConflictChecker.globalKeyWarnings("ctrl+opt+cmd+p"),
                       ["Logic Pro uses this shortcut for Toggle Autopunch Mode. While SonicFlow runs, it won't reach Logic Pro."])
        XCTAssertEqual(ConflictChecker.globalKeyWarnings("cmd+space"), ["macOS uses this shortcut for Spotlight."])
        // The defaults take nothing from macOS or the DAWs SonicFlow knows.
        for key in ["ctrl+opt+space", "ctrl+opt+cmd+period", "ctrl+opt+cmd+slash"] {
            XCTAssertEqual(ConflictChecker.globalKeyWarnings(key), [], key)
        }
        XCTAssertEqual(ConflictChecker.globalKeyWarnings("not a key"), [])
    }
}
