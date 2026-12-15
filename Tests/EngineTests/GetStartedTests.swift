import XCTest
@testable import Engine

final class GetStartedTests: XCTestCase {
    func testComingFromSoundFlowAddsThreeStepsFirst() {
        XCTAssertFalse(GetStarted.items(GetStarted.Facts()).contains { $0.id.hasPrefix("soundflow") })
        var f = GetStarted.Facts(fromSoundFlow: true, soundFlowOpen: true)
        var items = GetStarted.items(f)
        XCTAssertEqual(items.prefix(3).map(\.id), ["soundflow-scripts", "soundflow-keys", "soundflow-deck"])
        XCTAssertEqual(items.prefix(3).map(\.done), [false, false, false])
        XCTAssertTrue(items[2].detail.contains("Quit it"))
        f.soundFlowImports = 12; f.soundFlowImportsWithTrigger = 3; f.soundFlowOpen = false
        items = GetStarted.items(f)
        XCTAssertEqual(items.prefix(3).map(\.done), [true, true, true])
        XCTAssertTrue(items[0].detail.hasPrefix("12 imported"))
        XCTAssertTrue(items[1].detail.hasPrefix("9 imported commands have no shortcut yet"), items[1].detail)
        XCTAssertEqual(items.count, 9)
    }

    func testItemsTickFromFacts() {
        let none = GetStarted.items(GetStarted.Facts())
        XCTAssertEqual(none.map(\.id), ["run", "daw", "device", "command", "shortcut", "surface"])
        XCTAssertTrue(none.allSatisfy { !$0.done })
        let some = GetStarted.items(GetStarted.Facts(ranCommand: true, hasDevice: true))
        XCTAssertEqual(some.filter(\.done).map(\.id), ["run", "device"])
    }

    func testSetupDeckPrefersTheAppDefault() {
        var small = Deck(id: "a", name: "Essentials", rows: 3, columns: 4, app: "com.ableton.live")
        small.isAppDefault = true
        let big = Deck(id: "b", name: "Session", rows: 3, columns: 5, app: "com.ableton.live")
        let sub = Deck(id: "c", name: "Sub", rows: 4, columns: 8, app: "com.ableton.live", parentID: "a")
        let other = Deck(id: "d", name: "Tracking", rows: 4, columns: 8, app: "com.avid.ProTools")
        XCTAssertEqual(GetStarted.deck(forApp: "com.ableton.live", in: [big, sub, small, other])?.id, "a")
        XCTAssertEqual(GetStarted.deck(forApp: "com.ableton.live", in: [big, sub, other])?.id, "b", "else the biggest top-level deck")
        XCTAssertNil(GetStarted.deck(forApp: "com.apple.logic10", in: [big, other]))
        XCTAssertEqual(GetStarted.deck(forApp: "com.ableton.live", in: [big, sub, small], fitting: (rows: 3, columns: 5))?.id, "b", "a deck the Stream Deck's size first")
    }

    func testSameSizeDecksPreferTheOneLikeTheMainDeck() {
        func key(_ i: Int, _ c: String) -> DeckButton { DeckButton(position: i, label: c, commandID: c) }
        var main = Deck(id: "main", name: "Tracking", rows: 3, columns: 4, app: "com.apple.logic10", buttons: [key(0, "play"), key(1, "record"), key(2, "cycle")])
        main.isAppDefault = true
        let comping = Deck(id: "comp", name: "Comping", rows: 3, columns: 5, app: "com.apple.logic10", buttons: [key(0, "take")])
        let transport = Deck(id: "tr", name: "Transport", rows: 3, columns: 5, app: "com.apple.logic10", buttons: [key(0, "play"), key(1, "record")])
        XCTAssertEqual(GetStarted.deck(forApp: "com.apple.logic10", in: [main, comping, transport], fitting: (rows: 3, columns: 5))?.id, "tr")
    }

    func testPhonesGetTheAppsDesignedSurface() {
        let button = SurfaceItem(id: "b", kind: .button, label: "Play")
        let tablet = Surface(id: "t", name: "A tablet", device: .tablet, items: [button], app: "com.avid.ProTools")
        let phone = Surface(id: "p", name: "Pro Tools tracking (phone)", items: [button], app: "com.avid.ProTools")
        let tabs = Surface(id: "tabs", name: "Tabs only", app: "com.avid.ProTools")
        let mine = Surface(id: "m", name: "Mine", items: [button])
        XCTAssertEqual(GetStarted.surface(forApp: "com.avid.ProTools", in: [tablet, tabs, mine, phone])?.id, "p", "a phone layout first")
        XCTAssertEqual(GetStarted.surface(forApp: "com.avid.ProTools", in: [tablet, tabs])?.id, "t")
        XCTAssertNil(GetStarted.surface(forApp: "com.avid.ProTools", in: [tabs, mine]), "a surface with no layout, or no app, isn't offered")
    }

    func testBundledPacksOfferTheStarterSurfaceAndDeck() throws {
        let packs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Packs").standardized
        let fm = FileManager.default
        func load<T: Decodable>(_ folder: String, _ type: T.Type) throws -> [T] {
            try fm.contentsOfDirectory(atPath: packs.path).flatMap { pack -> [T] in
                let dir = packs.appendingPathComponent(pack).appendingPathComponent(folder)
                let files = (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []
                return try files.filter { $0.hasSuffix(".json") }.map { try JSONDecoder().decode(T.self, from: Data(contentsOf: dir.appendingPathComponent($0))) }
            }
        }
        let surfaces = try load("surfaces", Surface.self), decks = try load("decks", Deck.self)
        let want = ["com.avid.ProTools": ("pt-tracking-phone", "pt-tracking"), "com.apple.logic10": ("logic-tracking-phone", "logic-tracking"),
                    "com.ableton.live": ("live-arrangement-phone", "live-arrange")]
        for (app, (surface, deck)) in want {
            XCTAssertEqual(GetStarted.surface(forApp: app, in: surfaces)?.id, surface, "\(app): the starter's phone surface, not one that needs AbletonOSC")
            XCTAssertEqual(GetStarted.deck(forApp: app, in: decks)?.id, deck, app)
            let onMK2 = GetStarted.deck(forApp: app, in: decks, fitting: (rows: 3, columns: 5))
            XCTAssertNil(onMK2?.list, "\(app): a 15-key Stream Deck doesn't start on a list deck that's empty until Refresh")
        }
    }
}
