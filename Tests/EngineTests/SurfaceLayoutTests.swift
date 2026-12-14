import XCTest
@testable import Engine

final class SurfaceLayoutTests: XCTestCase {
    func testOldSurfaceFilesStillRead() throws {
        let json = #"{"id":"s1","name":"Old","deckIDs":["d1"],"showTransport":false,"showMixer":true}"#
        let s = try JSONDecoder().decode(Surface.self, from: Data(json.utf8))
        XCTAssertEqual(s.device, .phone)
        XCTAssertTrue(s.items.isEmpty)
        XCTAssertFalse(s.hasLayout)
        XCTAssertFalse(s.showTransport)
        let bare = try JSONDecoder().decode(Surface.self, from: Data(#"{"id":"s2","name":"Bare"}"#.utf8))
        XCTAssertEqual(bare.deckIDs, [])
    }

    func testAddingPlacesItemsWithoutOverlap() {
        var s = Surface(name: "Mix")
        let a = s.add(.button, label: "Play", commandID: "play")
        let b = s.add(.button, label: "Stop", commandID: "stop")
        let f = s.add(.fader, label: "Volume", commandID: "vol")
        let items = [a, b, f].compactMap { s.item($0) }
        XCTAssertEqual(items.count, 3)
        for (i, x) in items.enumerated() { for y in items[(i + 1)...] { XCTAssertFalse(x.overlaps(y), "\(x.label) overlaps \(y.label)") } }
        for it in items { XCTAssertEqual(it.x % Surface.grid, 0); XCTAssertEqual(it.y % Surface.grid, 0) }
        XCTAssertTrue(s.problems(commandExists: { _ in true }).isEmpty, "\(s.problems(commandExists: { _ in true }))")
    }

    func testMovingSnapsAndStaysOnScreen() {
        var s = Surface(name: "T")
        let id = s.add(.button, label: "A", commandID: "a")
        s.move(id, x: 101, y: 13)
        XCTAssertEqual(s.item(id)?.x, 104)
        XCTAssertEqual(s.item(id)?.y, 16)
        s.move(id, x: 5000, y: -40)
        XCTAssertEqual(s.item(id)?.maxX, s.size.width)
        XCTAssertEqual(s.item(id)?.y, 0)
    }

    func testMovingAGroupBringsWhatsInside() {
        var s = Surface(name: "T")
        s.items = [
            SurfaceItem(id: "g", kind: .group, x: 16, y: 16, width: 200, height: 200, label: "Transport"),
            SurfaceItem(id: "in", kind: .button, x: 32, y: 48, width: 64, height: 64, label: "Play", commandID: "p"),
            SurfaceItem(id: "out", kind: .button, x: 300, y: 48, width: 64, height: 64, label: "Stop", commandID: "s"),
        ]
        s.move("g", x: 16, y: 256)
        XCTAssertEqual(s.item("g")?.y, 256)
        XCTAssertEqual(s.item("in")?.y, 288)
        XCTAssertEqual(s.item("out")?.y, 48)
        XCTAssertEqual(s.drawOrder.first?.id, "g")
    }

    func testResizeKeepsATouchTarget() {
        var s = Surface(name: "T")
        let id = s.add(.fader, label: "F", commandID: "f")
        s.resize(id, width: 10, height: 20)
        XCTAssertEqual(s.item(id)?.width, 48)
        XCTAssertEqual(s.item(id)?.height, 96)
        s.resize(id, width: 9000, height: 9000)
        XCTAssertEqual(s.item(id)?.maxX, s.size.width)
        XCTAssertEqual(s.item(id)?.maxY, s.size.height)
    }

    func testChangingDeviceScalesTheLayoutOnScreen() {
        var s = Surface(name: "T", device: .phone)
        s.items = [SurfaceItem(id: "b", kind: .button, x: 296, y: 624, width: 88, height: 88, label: "Corner", commandID: "c")]
        s.changeDevice(to: .phoneLandscape)
        let b = s.item("b")!
        XCTAssertLessThanOrEqual(b.maxX, s.size.width)
        XCTAssertLessThanOrEqual(b.maxY, s.size.height)
        XCTAssertGreaterThanOrEqual(b.width, 48)
        XCTAssertTrue(s.problems(commandExists: { _ in true }).isEmpty)
    }

    func testProblemsNameWhatIsWrong() {
        var s = Surface(name: "T")
        s.items = [
            SurfaceItem(id: "a", kind: .button, x: 0, y: 0, width: 88, height: 88, label: "Rec", commandID: "missing"),
            SurfaceItem(id: "b", kind: .button, x: 40, y: 40, width: 40, height: 40, label: "Tiny"),
            SurfaceItem(id: "c", kind: .label, x: 380, y: 0, width: 100, height: 40, label: "Off"),
        ]
        let p = s.problems(commandExists: { $0 == "known" })
        XCTAssertTrue(p.contains { $0.contains("\"Rec\" runs missing, which isn't in the library") }, "\(p)")
        XCTAssertTrue(p.contains { $0.contains("\"Tiny\" doesn't run a command") })
        XCTAssertTrue(p.contains { $0.contains("\"Tiny\" is smaller than 44 points") })
        XCTAssertTrue(p.contains { $0.contains("\"Off\" is partly off the phone screen") })
        XCTAssertTrue(p.contains { $0.contains("\"Rec\" overlaps \"Tiny\"") })
    }

    func testADeckBecomesAStartingLayout() {
        let deck = Deck(id: "d", name: "Edit", rows: 2, columns: 3, buttons: [
            DeckButton(position: 0, label: "Cut", commandID: "cut", color: "#333333"),
            DeckButton(position: 4, label: "Paste", commandID: "paste"),
        ])
        let s = Surface.fromDeck(deck)
        XCTAssertEqual(s.items.filter { $0.kind == .button }.map(\.label), ["Cut", "Paste"])
        XCTAssertEqual(s.items.first?.kind, .label)
        XCTAssertTrue(s.problems(commandExists: { _ in true }).isEmpty, "\(s.problems(commandExists: { _ in true }))")
        let cut = s.item(s.items[1].id)!, paste = s.item(s.items[2].id)!
        XCTAssertEqual(paste.y > cut.y, true)
        XCTAssertEqual(paste.x > cut.x, true)
    }

    func testFaderInputs() {
        XCTAssertEqual(SurfaceItem.faderInputs(0.5)["surfaceValue127"], .number(64))
        XCTAssertEqual(SurfaceItem.faderInputs(2)["surfaceValue"], .number(1))
        XCTAssertEqual(SurfaceItem.faderInputs(0.12345)["surfaceValue"], .number(0.123))
    }

    func testLatestValueGateRunsTheFirstAndTheLast() {
        let gate = LatestValueGate<Double>(window: 0.1)
        let t0 = Date()
        XCTAssertEqual(gate.submit("f", 0.1, now: t0), .runNow)
        guard case .wait = gate.submit("f", 0.2, now: t0.addingTimeInterval(0.01)) else { return XCTFail("should wait") }
        XCTAssertEqual(gate.submit("f", 0.3, now: t0.addingTimeInterval(0.02)), .merged)
        XCTAssertEqual(gate.flush("f", now: t0.addingTimeInterval(0.1)), 0.3)
        XCTAssertNil(gate.flush("f"))
        XCTAssertEqual(gate.submit("other", 1, now: t0), .runNow)
        XCTAssertEqual(gate.submit("f", 0.4, now: t0.addingTimeInterval(0.5)), .runNow)
    }
}

final class LiveTextTests: XCTestCase {
    let state: [String: JSONValue] = ["pt.tempo": .number(120), "pt.gain": .number(-3.5), "pt.loop": .bool(true), "pt.track": .string("Vox")]

    func testValuesFill() {
        XCTAssertEqual(SurfaceItem.liveText("Tempo {{pt.tempo}}", state: state), "Tempo 120")
        XCTAssertEqual(SurfaceItem.liveText("{{ pt.gain }} dB", state: state), "-3.50 dB")
        XCTAssertEqual(SurfaceItem.liveText("Loop {{pt.loop}}", state: state), "Loop on")
        XCTAssertEqual(SurfaceItem.liveText("{{pt.track}} / {{pt.tempo}}", state: state), "Vox / 120")
    }

    func testMissingAndFallback() {
        XCTAssertEqual(SurfaceItem.liveText("Bars {{pt.bars}}", state: state), "Bars –")
        XCTAssertEqual(SurfaceItem.liveText("Bars {{pt.bars ?? 4}}", state: state), "Bars 4")
        XCTAssertEqual(SurfaceItem.liveText("{{pt.mode ?? 'Idle'}}", state: state), "Idle")
        XCTAssertEqual(SurfaceItem.liveText("{{pt.tempo ?? 90}}", state: state), "120")
    }

    func testPlainAndBrokenText() {
        XCTAssertEqual(SurfaceItem.liveText("Record", state: state), "Record")
        XCTAssertEqual(SurfaceItem.liveText("Open {{pt.tempo", state: state), "Open {{pt.tempo")
    }
}

final class FaderFormatTests: XCTestCase {
    func testFormats() {
        typealias F = SurfaceItem.ValueFormat
        XCTAssertEqual(F.percent.text(0.5), "50%")
        XCTAssertEqual(F.midi.text(1), "127")
        XCTAssertEqual(F.midi.text(0.5), "64")
        XCTAssertEqual(F.decibels.text(0.75), "0.0 dB")
        XCTAssertEqual(F.decibels.text(1), "+6.0 dB")
        XCTAssertEqual(F.decibels.text(0.375), "−14.4 dB")
        XCTAssertEqual(F.decibels.text(0), "−∞ dB")
        XCTAssertEqual(F.pan.text(0.5), "C")
        XCTAssertEqual(F.pan.text(0), "L100")
        XCTAssertEqual(F.pan.text(0.75), "R50")
        XCTAssertEqual(F.percent.text(2), "100%", "values outside 0 to 1 are clamped")
    }

    func testFaderTouchModeRoundTripsAndDefaultsToJump() throws {
        let drag = SurfaceItem(id: "lvl", kind: .fader, touch: .drag)
        let json = String(decoding: try JSONEncoder().encode(drag), as: UTF8.self)
        XCTAssertTrue(json.contains("\"touch\":\"drag\""), json)
        XCTAssertEqual(try JSONDecoder().decode(SurfaceItem.self, from: Data(json.utf8)).touch, .drag)
        // Left out, a touch jumps to the finger, as before.
        let plain = String(decoding: try JSONEncoder().encode(SurfaceItem(id: "p", kind: .fader)), as: UTF8.self)
        XCTAssertFalse(plain.contains("touch"), plain)
    }

    func testRelativeInputs() {
        var carry = 0.0
        XCTAssertEqual(SurfaceItem.relativeInputs(0.5, carry: &carry), ["surfaceDelta": .number(0.5), "surfaceDelta127": .number(63)])
        XCTAssertEqual(carry, 0.5, accuracy: 1e-9)
        carry = 0
        XCTAssertEqual(SurfaceItem.relativeInputs(3, carry: &carry)["surfaceDelta"], .number(1), "clamped")
    }

    func testRelativeStepsPerTravel() {
        var carry = 0.0, stepCarry = 0.0
        let half = SurfaceItem.relativeInputs(0.5, carry: &carry, stepsPerTravel: 24, stepCarry: &stepCarry)
        XCTAssertEqual(half["surfaceSteps"], .number(12))
        XCTAssertEqual(half["surfaceDelta127"], .number(63), "the other inputs are unchanged")
        // Small moves add up to whole steps.
        carry = 0; stepCarry = 0
        var total = 0.0
        for _ in 0..<10 { total += SurfaceItem.relativeInputs(-0.01, carry: &carry, stepsPerTravel: 24, stepCarry: &stepCarry)["surfaceSteps"]?.doubleValue ?? 0 }
        XCTAssertEqual(total, -2, "ten moves of 1% are 2.4 steps: two now, the rest carried")
        XCTAssertEqual(stepCarry, -0.4, accuracy: 1e-9)
    }

    func testXYInputs() {
        XCTAssertEqual(SurfaceItem.xyInputs(x: 1, y: 0.5), ["surfaceX": .number(1), "surfaceY": .number(0.5), "surfaceX127": .number(127), "surfaceY127": .number(64)])
        XCTAssertEqual(SurfaceItem.xyInputs(x: -1, y: 2)["surfaceY127"], .number(127), "clamped")
        XCTAssertEqual(SurfaceItem.xyStateKeys(surfaceID: "s", itemID: "p").x, "surface.s.p.x")
        XCTAssertEqual(SurfaceItem.Kind.xyPad.display, "XY pad")
    }

    func testSlowDragAddsUpLikeAQuickOne() {
        // 0.05 of the travel as 33 tiny moves, then as one move: the same 6 steps either way.
        var carry = 0.0, slow = 0.0
        for _ in 0..<33 { slow += SurfaceItem.relativeInputs(0.05 / 33, carry: &carry)["surfaceDelta127"]?.doubleValue ?? 0 }
        var c2 = 0.0
        XCTAssertEqual(slow, SurfaceItem.relativeInputs(0.05, carry: &c2)["surfaceDelta127"]?.doubleValue ?? 0)
        XCTAssertEqual(slow, 6)
        // Back the other way cancels out.
        for _ in 0..<33 { slow += SurfaceItem.relativeInputs(-0.05 / 33, carry: &carry)["surfaceDelta127"]?.doubleValue ?? 0 }
        XCTAssertEqual(slow, 0, accuracy: 1)
    }

    func testSurfaceFileKeepsFormat() throws {
        let item = SurfaceItem(kind: .fader, label: "Pan", valueFormat: .pan)
        let back = try JSONDecoder().decode(SurfaceItem.self, from: JSONEncoder().encode(item))
        XCTAssertEqual(back.valueFormat, .pan)
        let old = try JSONDecoder().decode(SurfaceItem.self, from: Data(#"{"id":"f","kind":"fader","x":0,"y":0,"width":72,"height":200,"label":"Level"}"#.utf8))
        XCTAssertNil(old.valueFormat)
    }
}

final class SFSymbolTests: XCTestCase {
    func testEveryStarterDeckKeyHasAKnownSymbol() throws {
        let packs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Packs").standardized
        var keys = 0
        for pack in try FileManager.default.contentsOfDirectory(at: packs, includingPropertiesForKeys: nil) {
            for file in Library.files(in: pack.appendingPathComponent("decks"), ext: ["json"]) {
                let deck = try JSONDecoder().decode(Deck.self, from: Data(contentsOf: file))
                for b in deck.buttons {
                    keys += 1
                    let icon = try XCTUnwrap(b.icon, "\(file.lastPathComponent): \(b.label) has no icon")
                    XCTAssertTrue(icon.hasPrefix("sf:") && SFSymbols.known.contains(String(icon.dropFirst(3))), "\(b.label): \(icon)")
                }
            }
        }
        XCTAssertGreaterThan(keys, 80)
        XCTAssertEqual(SFSymbols.suggestion(for: "metronom"), "metronome")
        XCTAssertNil(SFSymbols.suggestion(for: "completely.different.thing"))
    }

    func testProToolsPhoneSurfaceFitsAndUsesPackCommands() throws {
        let pack = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Packs/pro-tools-starter")
        let surface = try JSONDecoder().decode(Surface.self, from: Data(contentsOf: pack.appendingPathComponent("surfaces/pt-tracking-phone.json")))
        let ids = Set(try FileManager.default.contentsOfDirectory(atPath: pack.appendingPathComponent("commands").path)
            .map { ($0 as NSString).deletingPathExtension })
        XCTAssertEqual(surface.device, .phone)
        XCTAssertEqual(surface.problems(commandExists: ids.contains), [])
        let loop = try XCTUnwrap(surface.items.first { $0.label == "Loop on" })
        XCTAssertEqual(loop.asDeckButton.resolved(with: ["protools.loop": JSONValue.bool(true)]).label, "Loop is on")
    }

    func testKeysThatOpenADeckNeedNoCommand() {
        var s = Surface(id: "s1", name: "Booth")
        s.items = [SurfaceItem(id: "a", kind: .button, x: 16, y: 16, width: 120, height: 64, label: "Mixing", opens: "pt-mixing"),
                   SurfaceItem(id: "b", kind: .button, x: 16, y: 96, width: 120, height: 64, label: "Gone", opens: "surface:nope"),
                   SurfaceItem(id: "c", kind: .button, x: 16, y: 176, width: 120, height: 64, label: "Self", opens: "surface:s1")]
        let problems = s.problems(commandExists: { _ in false }, opensExists: { $0 == "pt-mixing" })
        XCTAssertEqual(problems.count, 2, problems.joined(separator: "\n"))
        XCTAssertTrue(problems[0].contains("\"Gone\" opens a surface that isn't in the library"))
        XCTAssertTrue(problems[1].contains("already showing"))
        // Old files without the field still read.
        let old = try? JSONDecoder().decode(SurfaceItem.self, from: Data(#"{"id":"x","kind":"button","x":0,"y":0,"width":60,"height":60,"label":"X"}"#.utf8))
        XCTAssertNil(old?.opens)
    }

    func testImagesNeedAPictureAndSitBehind() {
        var s = Surface(id: "s1", name: "Booth")
        s.items = [SurfaceItem(id: "k", kind: .button, x: 16, y: 16, width: 120, height: 64, label: "Talk", commandID: "talk"),
                   SurfaceItem(id: "bg", kind: .image, x: 0, y: 0, width: 200, height: 200, icon: "personal/icons/booth.png"),
                   SurfaceItem(id: "empty", kind: .image, x: 200, y: 0, width: 80, height: 80)]
        let problems = s.problems(commandExists: { _ in true })
        XCTAssertEqual(problems, ["An image has no picture yet."], "an image under a button doesn't count as overlapping")
        XCTAssertEqual(s.drawOrder.map(\.id), ["bg", "empty", "k"])
    }
}

final class FindSurfaceTests: XCTestCase {
    func testFindsBySurfacePrefixIDOrName() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("find-surface-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let lib = Library(root: root)
        try lib.ensureLayout()
        _ = try lib.save(Surface(id: "booth", name: "Vocal booth"))
        lib.reload()
        XCTAssertEqual(lib.findSurface("booth")?.id, "booth")
        XCTAssertEqual(lib.findSurface("surface:booth")?.id, "booth")
        XCTAssertEqual(lib.findSurface(" vocal BOOTH ")?.id, "booth")
        XCTAssertNil(lib.findSurface("Mixing"))
    }
}
