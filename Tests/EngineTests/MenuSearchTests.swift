import XCTest
@testable import Engine

final class MenuSearchTests: XCTestCase {
    /// A stand-in menu: each path lists its items; a title ending in "/" has a submenu.
    final class Menu {
        let levels: [String: [String]]
        var opened: [[String]] = []
        init(levels: [String: [String]]) { self.levels = levels }
        func children(_ path: [String]) -> [MenuSearch.Item] {
            opened.append(path)
            return (levels[path.joined(separator: " > ")] ?? []).map {
                $0.hasSuffix("/") ? MenuSearch.Item(String($0.dropLast()), submenu: true) : MenuSearch.Item($0)
            }
        }
    }

    /// Pro Tools by Category and Manufacturer on a stereo track, spelled the 2024.10 way.
    let pt = [
        "": ["No Insert", "EQ3 7-Band (stereo)", "plugin/", "multichannel plugin/", "multi-mono plugin/", "search..."],
        "multichannel plugin": ["EQ/", "Dynamics/", "Avid/"],
        "multichannel plugin > EQ": ["EQ3 1-Band (stereo)", "Channel Strip (stereo)"],
        "multichannel plugin > Dynamics": ["Dyn3 Compressor/Limiter (stereo)", "Dyn3 Expander/Gate (stereo)"],
        "multichannel plugin > Avid": ["Dyn3 Compressor/Limiter (stereo)", "D-Verb (stereo)"],
        "multi-mono plugin": ["Reverb/"],
        "multi-mono plugin > Reverb": ["Space (mono)"],
        "plugin": ["EQ/"],
        "plugin > EQ": ["EQ3 7-Band (mono)"],
    ]

    func find(_ name: String, width: String?, _ levels: [String: [String]]) async -> (MenuSearch.Result, [[String]]) {
        let m = Menu(levels: levels)
        let r = await MenuSearch.find(name, width: width, prefer: MenuSearch.proToolsLevels(width: width)) { m.children($0) }
        return (r, m.opened)
    }

    func testFollowsAPathThatSaysWhichOfTwo() async {
        let m = Menu(levels: pt)
        let read: ([String]) async -> [MenuSearch.Item] = { m.children($0) }
        // The name is in the menu twice; the path says which. Hyphens and spelling fold as elsewhere.
        let maker = await MenuSearch.follow(["multichannel plug-in", "Avid", "Dyn3 Compressor/Limiter (stereo)"], children: read)
        XCTAssertEqual(maker, ["multichannel plugin", "Avid", "Dyn3 Compressor/Limiter (stereo)"])
        let wrong = await MenuSearch.follow(["multichannel plug-in", "Reverb", "Space (mono)"], children: read)
        XCTAssertNil(wrong, "then the name is searched for")
        let short = await MenuSearch.follow(["multichannel plug-in", "EQ"], children: read)
        XCTAssertNil(short, "a submenu isn't something to choose")
    }

    func testSplitsTheWidth() {
        XCTAssertEqual(MenuSearch.splitWidth("EQ3 7-Band (mono)").name, "EQ3 7-Band")
        XCTAssertEqual(MenuSearch.splitWidth("EQ3 7-Band (mono/stereo)").width, "mono/stereo")
        XCTAssertNil(MenuSearch.splitWidth("Pro-Q 3 (Fabfilter)").width, "a maker in brackets isn't a width")
    }

    func testItemAtTheTopIsFoundWithoutOpeningAnything() async {
        let (r, opened) = await find("EQ3 7-Band", width: "stereo", pt)
        XCTAssertEqual(r, .found(["EQ3 7-Band (stereo)"]), "Default EQ sits at the top")
        XCTAssertEqual(opened, [[]])
    }

    func testCategoryBeforeMakerAndHyphenFolded() async {
        let (r, _) = await find("Dyn3 Compressor/Limiter", width: "stereo", pt)
        XCTAssertEqual(r, .found(["multichannel plugin", "Dynamics", "Dyn3 Compressor/Limiter (stereo)"]))
        // "multichannel plug-in" in the prefer list matches "multichannel plugin", so on a stereo track it opens first.
        let (_, opened) = await find("D-Verb", width: "stereo", pt)
        XCTAssertEqual(opened[1], ["multichannel plugin"])
        let mono = await find("D-Verb", width: "mono", pt)
        XCTAssertEqual(mono.1[1], ["plugin"])
    }

    func testFallsBackToAnotherWidth() async {
        let (r, _) = await find("Space", width: "stereo", pt)
        XCTAssertEqual(r, .found(["multi-mono plugin", "Reverb", "Space (mono)"]), "multi-mono when there's no stereo version")
    }

    func testWithNoWidthTheFirstMatchInPreferredOrderWins() async {
        let stereoTrack = pt.filter { !$0.key.hasPrefix("plugin") }.merging(["": ["multichannel plugin/", "multi-mono plugin/"]]) { $1 }
        let (r, opened) = await find("Space", width: nil, stereoTrack)
        XCTAssertEqual(r, .found(["multi-mono plugin", "Reverb", "Space (mono)"]))
        XCTAssertLessThan(opened.count, 8, "stops at the first match")
    }

    func testFlatList() async {
        let flat = ["": ["plug-in/"], "plug-in": ["Channel Strip (mono)", "EQ3 7-Band (mono)"]]
        let r = await find("eq3 7 band", width: "mono", flat)
        XCTAssertEqual(r.0, .found(["plug-in", "EQ3 7-Band (mono)"]), "case, spaces and hyphens folded")
    }

    func testNoMatchSaysWhatWasClose() async {
        guard case .notFound(let near) = await find("EQ3 7 Bnad", width: "stereo", pt).0 else { return XCTFail("found something") }
        XCTAssertTrue(near.contains("EQ3 1-Band") || near.contains("EQ3 7-Band"), "\(near)")
        XCTAssertFalse(near.contains("search..."))
    }

    func testBudgetStopsAHugeRead() async {
        var levels: [String: [String]] = ["": (0..<50).map { "Maker \($0)/" }]
        for i in 0..<50 { levels["Maker \(i)"] = ["Plug \(i) (mono)"] }
        let m = Menu(levels: levels)
        let r = await MenuSearch.find("Plug 49", width: "mono", budget: 10) { m.children($0) }
        guard case .notFound = r else { return XCTFail("read past the budget") }
        XCTAssertEqual(m.opened.count, 10)
    }

    func testProToolsCandidates() {
        XCTAssertEqual(MenuSearch.proToolsCandidates(name: "EQ3 7-Band", category: "EQ", maker: "Avid", trackWidth: "mono"),
                       [["plug-in", "EQ", "EQ3 7-Band (mono)"], ["plug-in", "Avid", "EQ3 7-Band (mono)"], ["plug-in", "EQ3 7-Band (mono)"]])
        XCTAssertEqual(MenuSearch.proToolsCandidates(name: "D-Verb", category: nil, maker: nil, trackWidth: "stereo"),
                       [["multichannel plug-in", "D-Verb (stereo)"], ["multi-mono plug-in", "D-Verb (mono)"]])
    }
}

final class TargetValueTests: XCTestCase {
    func testAValueTargetReadsAndDescribesItself() {
        let t = Target(json: .object(["role": .string("popUpButton"), "window": .string("Playback Engine"), "value": .string("* Samples")]))!
        XCTAssertEqual(t.value, "* Samples")
        XCTAssertEqual(t.plainDescription, "the pop-up menu showing * Samples")
        XCTAssertTrue(Target.valueMatches("* Samples", "1024 Samples"))
        XCTAssertTrue(Target.valueMatches("1024 samples", "1024 Samples"))
        XCTAssertFalse(Target.valueMatches("* Samples", "Pro Tools Aggregate I/O"))
        XCTAssertFalse(Target.valueMatches("* Samples", nil))
        XCTAssertEqual(t.toJSON().objectValue?["value"], .string("* Samples"))
    }
}
