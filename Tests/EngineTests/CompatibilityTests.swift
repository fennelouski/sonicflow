import XCTest
@testable import Engine

final class CompatibilityTests: XCTestCase {
    func testTableFromTheRepositoryPacks() {
        let packs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Packs").standardized
        let info = Compatibility.load(packsIn: packs)
        XCTAssertEqual(Set(info.map(\.manifest.id)), ["pro-tools-starter", "logic-pro-starter", "ableton-live-starter", "ableton-live-osc", "izotope-rx-starter", "cubase-starter", "nuendo-starter", "studio-utilities"])
        XCTAssertTrue(info.allSatisfy { $0.commandCount > 0 })
        let md = Compatibility.markdown(info)
        XCTAssertTrue(md.contains("| Pro Tools starter | Pro Tools |"), md)
        XCTAssertTrue(md.contains("| iZotope RX starter | iZotope RX |"), md)
        XCTAssertTrue(md.contains("Logic Pro <12: \u{201C}Bounce or Join\u{201D} is \u{201C}Bounce and Join\u{201D}"), md)
        XCTAssertTrue(md.contains("tuned by running it in Logic Pro 13.0.1"), md)
        let lastRow = md.components(separatedBy: "\n").filter { $0.hasPrefix("| ") && !$0.hasPrefix("| Pack") && !$0.hasPrefix("| ---") }.last ?? ""
        XCTAssertTrue(lastRow.contains("Finder and the system"), "the pack for no single app goes last")
    }
}
