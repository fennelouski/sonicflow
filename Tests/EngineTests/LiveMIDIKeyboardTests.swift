import XCTest
@testable import Engine
import Actions

/// The Live starter's letter commands read Options > Computer MIDI Keyboard first: off or unreadable, the letter;
/// on in Live 12, Shift and the letter; on in Live 11, a stop that says to turn it off.
final class LiveMIDIKeyboardTests: XCTestCase {
    let live = "com.ableton.live"

    func solo() throws -> Command {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Packs/ableton-live-starter/commands/live-solo.json")
        return try CommandFile.load(url)
    }

    func run(version: String, keyboard: Bool?) async throws -> (RunRecord, [String]) {
        let host = TestHost()
        host.versions[live] = version
        let (e, r, _) = makeEngine([try solo()], host: host) { reg, rec in
            reg.register("keys.press") { step, _ in rec.add(step["key"]?.stringValue ?? ""); return .bool(true) }
            reg.register("menu.isChecked") { _, _ in
                guard let keyboard else { throw AutomationError.actionFailed("No such menu item.") }
                return .bool(keyboard)
            }
        }
        let record = await e.run(commandID: "live-solo")
        return (record, r.all)
    }

    func testEachCase() async throws {
        var (rec, keys) = try await run(version: "12.1", keyboard: false)
        XCTAssertEqual(keys, ["s"]); XCTAssertEqual(rec.status, .passed)
        (rec, keys) = try await run(version: "12.1", keyboard: true)
        XCTAssertEqual(keys, ["shift+s"]); XCTAssertEqual(rec.status, .passed)
        (rec, keys) = try await run(version: "11.3.4", keyboard: true)
        XCTAssertEqual(keys, []); XCTAssertEqual(rec.status, .stopped)
        (rec, keys) = try await run(version: "12.1", keyboard: nil)
        XCTAssertEqual(keys, ["s"], "An unreadable menu presses the plain letter, as before")
        XCTAssertNotEqual(rec.status, .failed)
    }
}
