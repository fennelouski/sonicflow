import XCTest
@testable import Engine

final class SymbolHueTests: XCTestCase {
    func testStudioColors() {
        XCTAssertEqual(SymbolHue.of("sf:record.circle.fill"), .red)
        XCTAssertEqual(SymbolHue.of("play.fill"), .green)
        XCTAssertEqual(SymbolHue.of("s.circle"), .amber, "solo")
        XCTAssertEqual(SymbolHue.of("m.circle"), .orange, "mute")
        XCTAssertEqual(SymbolHue.of("speaker.slash.fill"), .orange, "mute, not a level")
        XCTAssertEqual(SymbolHue.of("speaker.wave.3"), .blue)
        XCTAssertEqual(SymbolHue.of("scissors"), .pink)
        XCTAssertEqual(SymbolHue.of("no.such.symbol"), .slate)
    }

    /// Only navigation, numbers and plain signs stay grey, so a deck of commands is never a wall of it.
    func testKnownSymbolsHaveAColor() {
        let plain: Set<String> = ["plus", "minus", "grid", "list.bullet", "gearshape", "sidebar.left",
                                  "chevron.left", "chevron.right", "chevron.up", "chevron.down"]
        let grey = SFSymbols.known.filter { SymbolHue.of($0) == .slate && !$0.hasSuffix(".square") }
        XCTAssertEqual(Set(grey), plain)
    }

    func testAKeysTextReadsOnItsColor() {
        XCTAssertEqual(DeckButton(position: 0, label: "", color: "#F2A93B").ink, "#141517")
        XCTAssertEqual(DeckButton(position: 0, label: "", color: "#22252A").ink, "#F2F3F4")
        XCTAssertEqual(DeckButton(position: 0, label: "", color: "#F2A93B", textColor: "#FFFFFF").ink, "#FFFFFF", "its own color wins")
        XCTAssertNil(DeckButton(position: 0, label: "").ink)
    }

    /// White symbols need 3 to 1 against the tile's lower half, where most of the symbol sits on the darker color.
    func testWhiteReadsOnEveryTile() {
        func luminance(_ hex: String) -> Double {
            let v = Int(hex.dropFirst(), radix: 16)!
            let c = [v >> 16, v >> 8 & 255, v & 255].map { x -> Double in
                let s = Double(x) / 255
                return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
        }
        for hue in SymbolHue.allCases {
            XCTAssertGreaterThan(1.05 / (luminance(hue.bottom) + 0.05), 3, hue.rawValue)
        }
    }
}
