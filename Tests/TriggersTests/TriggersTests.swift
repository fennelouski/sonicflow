import XCTest
import Engine
@testable import Triggers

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
        let t = Trigger(input: .osc(address: "/patchbay/run/*"), commandID: "x")
        XCTAssertNotNil(TriggerResolver.resolve(.osc(OSCMessage("/patchbay/run/print")), context: .init(), triggers: [t]))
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

    func testBrightnessReport() {
        let xl = StreamDeckModel.model(productID: 0x008F)!
        XCTAssertEqual(Array(xl.brightnessReport(150)[0..<3]), [0x03, 0x08, 100])
    }
}
