import XCTest
@testable import Engine
import Actions

/// Runs the starter packs' Save as next version against a stand-in Save window, since the real one is Mac only.
final class SaveNextVersionTests: XCTestCase {
    /// The Save window: its name field, whether it carries the "Save As:" label, and whether it takes a value
    /// set from outside or only typing.
    final class SaveWindow: @unchecked Sendable {
        private let lock = NSLock()
        private var _name: String
        let labelled: Bool, acceptsSetValue: Bool
        private(set) var log: [String] = []
        init(name: String, labelled: Bool, acceptsSetValue: Bool) { _name = name; self.labelled = labelled; self.acceptsSetValue = acceptsSetValue }
        var name: String { lock.lock(); defer { lock.unlock() }; return _name }
        func set(_ s: String) { lock.lock(); _name = s; lock.unlock() }
        func note(_ s: String) { lock.lock(); log.append(s); lock.unlock() }
        func finds(_ step: Step) -> Bool {
            guard let t = step["target"]?.objectValue else { return false }
            return t["label"]?.stringValue == "Save As:" ? labelled : t["window"]?.stringValue == "Save"
        }
    }

    func run(_ window: SaveWindow) async throws -> RunRecord {
        let packs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Packs").standardized
        let command = try CommandFile.load(packs.appendingPathComponent("pro-tools-starter/commands/pt-save-next-version.json"))
        let missing = { (step: Step) in AutomationError.elementNotFound(Target(role: "textField"), window: nil, timeoutMs: 0) }
        let (engine, _, _) = makeEngine([command]) { r, _ in
            r.register("menu.click") { step, _ in window.note("menu " + (step["path"]?.arrayValue?.compactMap(\.stringValue).joined(separator: " > ") ?? "")); return true }
            r.register("wait.element") { step, _ in if !window.finds(step) { throw missing(step) }; return true }
            r.register("ui.getValue") { step, _ in if !window.finds(step) { throw missing(step) }; return .string(window.name) }
            r.register("ui.setValue") { step, _ in
                if !window.finds(step) { throw missing(step) }
                if window.acceptsSetValue { window.set(step["value"]?.stringValue ?? "") }
                return true
            }
            r.register("ui.click") { step, _ in window.note("click " + (step["target"]?.objectValue?["label"]?.stringValue ?? "field")); return true }
            r.register("keys.press") { step, _ in window.note("press " + (step["key"]?.stringValue ?? "")); return true }
            r.register("keys.type") { step, _ in let t = step["text"]?.stringValue ?? ""; window.set(t); window.note("type " + t); return true }
        }
        return await engine.run(commandID: command.id, options: RunOptions(reviewed: true))
    }

    func testSavesUnderTheNextNumber() async throws {
        let w = SaveWindow(name: "Ballad Mix v12", labelled: true, acceptsSetValue: true)
        let r = try await run(w)
        XCTAssertEqual(r.status, .passed, r.failure?.message ?? "")
        XCTAssertEqual(w.name, "Ballad Mix v13")
        XCTAssertEqual(w.log, ["menu File > Save As...", "click Save"], "set directly, so nothing is typed")
    }

    func testFindsProToolsSaveWindowWithoutTheLabel() async throws {
        let w = SaveWindow(name: "Take 07", labelled: false, acceptsSetValue: true)
        let r = try await run(w)
        XCTAssertEqual(r.status, .passed, r.failure?.message ?? "")
        XCTAssertEqual(w.name, "Take 08")
    }

    func testTypesTheNameWhenSettingItDoesntTake() async throws {
        let w = SaveWindow(name: "Song v3", labelled: true, acceptsSetValue: false)
        let r = try await run(w)
        XCTAssertEqual(r.status, .passed, r.failure?.message ?? "")
        XCTAssertEqual(w.name, "Song v4")
        XCTAssertEqual(w.log, ["menu File > Save As...", "click Save As:", "press cmd+a", "type Song v4", "click Save"])
    }
}
