import XCTest
@testable import Engine
@testable import Triggers

final class ShortcutSetTests: XCTestCase {
    let pt = "com.avid.ProTools"
    var pack: PackManifest {
        var m = PackManifest(id: "pro-tools-starter", name: "Pro Tools starter", app: pt)
        m.shortcuts = [SuggestedShortcut(key: "1", commandID: "pt-open-insert-1", window: "Edit: *"),
                       SuggestedShortcut(key: "ctrl+opt+m", commandID: "pt-marker"),
                       SuggestedShortcut(key: "cmd+shift", commandID: "x")]
        return m
    }

    func testTurningASetOnAndOff() {
        let mine = Trigger(id: "mine", input: .hotkey(KeyChord(parsing: "ctrl+opt+m")!), commandID: "my-marker", scope: .app(bundleID: pt))
        let review = ShortcutSets.review(pack, against: [mine])
        XCTAssertNil(review[0].problem)
        XCTAssertEqual(review[0].trigger?.scope, .window(bundleID: pt, titlePattern: "Edit: *"))
        XCTAssertNotNil(review[1].problem, "the user's own trigger wins")
        XCTAssertNotNil(review[2].problem)

        let on = ShortcutSets.turnOn(pack, in: [mine])
        XCTAssertEqual(on.map(\.id), ["mine", "pro-tools-starter.shortcut.0"])
        XCTAssertTrue(ShortcutSets.isOn(pack, in: on))
        XCTAssertEqual(ShortcutSets.turnOn(pack, in: on).count, 2, "turning on twice adds nothing")
        XCTAssertEqual(ShortcutSets.turnOff(pack, in: on).map(\.id), ["mine"])
    }

    func testOlderPackFilesHaveNoShortcuts() throws {
        let m = try JSONDecoder().decode(PackManifest.self, from: Data(#"{"schemaVersion":1,"id":"p","name":"P","version":"1.0.0","permissions":[]}"#.utf8))
        XCTAssertNil(m.shortcuts)
        XCTAssertTrue(ShortcutSets.review(m, against: []).isEmpty)
    }
}
