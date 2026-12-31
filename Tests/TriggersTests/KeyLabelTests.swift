#if os(macOS)
import XCTest
@testable import Triggers

final class KeyLabelTests: XCTestCase {
    /// Every label under an icon in the packs that come with the app fits its Stream Deck key, whichever model it's on.
    func testPackLabelsFitTheirKeys() throws {
        let packs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Packs")
        var labels: Set<String> = []
        // A key's own label, and the ones its rules give it.
        func collect(_ value: Any, underIcon: Bool = false) {
            if let key = value as? [String: Any] {
                let icon = underIcon || !(key["icon"] as? String ?? "").isEmpty
                if icon, let label = key["label"] as? String { labels.insert(label) }
                for (name, inner) in key { collect(inner, underIcon: icon && name == "stateRules") }
            } else if let list = value as? [Any] {
                for inner in list { collect(inner, underIcon: underIcon) }
            }
        }
        for path in try FileManager.default.subpathsOfDirectory(atPath: packs.path) where path.contains("/decks/") && path.hasSuffix(".json") {
            collect(try JSONSerialization.jsonObject(with: Data(contentsOf: packs.appendingPathComponent(path))))
        }
        XCTAssertGreaterThan(labels.count, 100, "The packs' decks weren't found.")
        XCTAssertTrue(labels.contains("Automation mode for all tracks"))
        XCTAssertTrue(labels.contains("Click is on"), "Labels from rules weren't read.")

        for size in [72, 80, 96, 120] as [CGFloat] {
            let cut = labels.filter { ButtonRenderer.labelText($0, size: size, underIcon: true).1.height > ButtonRenderer.labelRoom(size) }
            XCTAssertEqual(cut.sorted(), [], "Cut off on \(Int(size))-pixel keys")
        }
    }
}
#endif
