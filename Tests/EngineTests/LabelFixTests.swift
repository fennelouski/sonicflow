import XCTest
@testable import Engine
import Actions

final class LabelFixTests: XCTestCase {
    let pt = "com.avid.ProTools"
    var plugin: LabelFix { LabelFix(app: pt, versions: ">=2024.10", from: "Plug-in", to: "Plugin", note: "renamed in Pro Tools 2024.10") }

    func command(_ steps: [Step]) -> Command {
        var c = Command(id: "INS", name: "Insert EQ", steps: steps)
        c.app = pt
        return c
    }

    func engine(version: String?, fixes: [LabelFix], steps: [Step]) -> (Engine, Recorder) {
        let host = TestHost()
        if let version { host.versions[pt] = version }
        let (e, r, _) = makeEngine([command(steps)], host: host) { reg, rec in
            reg.register("menu.click") { step, _ in
                rec.add((step["path"]?.arrayValue ?? []).compactMap(\.stringValue).joined(separator: " > ")); return .bool(true)
            }
            reg.register("ui.click") { step, _ in
                let t = step["target"]?.objectValue
                rec.add("\(t?["label"]?.stringValue ?? "") in \(t?["window"]?.stringValue ?? "")"); return .bool(true)
            }
            reg.register("wait.window") { step, _ in rec.add("wait " + (step["title"]?.stringValue ?? "")); return .bool(true) }
        }
        e.labelFixes = { fixes }
        return (e, r)
    }

    func testVersionRange() {
        XCTAssertTrue(plugin.applies(app: pt, version: "2024.10"))
        XCTAssertTrue(plugin.applies(app: pt, version: "2025.6.1"))
        XCTAssertFalse(plugin.applies(app: pt, version: "2024.6"))
        XCTAssertFalse(plugin.applies(app: pt, version: nil), "A range needs a known version")
        XCTAssertFalse(plugin.applies(app: "com.apple.logic10", version: "2025.6"))
        XCTAssertTrue(LabelFix(app: pt, from: "a", to: "b").applies(app: pt, version: nil), "No range means every version")
    }

    func testMenuPathRenamedOnNewVersionAndLogged() async {
        let (e, r) = engine(version: "2024.10.2", fixes: [plugin], steps: [Step(action: "menu.click", ["path": ["Track", "Plug-in", "EQ"]])])
        let run = await e.run(commandID: "INS")
        XCTAssertEqual(run.status, .passed)
        XCTAssertEqual(r.all, ["Track > Plugin > EQ"])
        XCTAssertTrue(run.messages.contains { $0.contains("Used \"Plugin\" for \"Plug-in\"") && $0.contains("2024.10") }, "\(run.messages)")
    }

    func testOldVersionKeepsOldLabel() async {
        let (e, r) = engine(version: "2024.6", fixes: [plugin], steps: [Step(action: "menu.click", ["path": ["Track", "Plug-in", "EQ"]])])
        let run = await e.run(commandID: "INS")
        XCTAssertEqual(r.all, ["Track > Plug-in > EQ"])
        XCTAssertTrue(run.messages.isEmpty)
    }

    func testTextPathTargetAndWindowTitle() async {
        let window = LabelFix(app: pt, from: "Plug-in Settings…", to: "Plugin Settings...")
        let (e, r) = engine(version: "2025.6", fixes: [plugin, window], steps: [
            Step(action: "menu.click", ["path": "Track > plug-in > EQ"]),
            Step(action: "ui.click", ["target": ["label": "Plug-in", "window": "Plug-in Settings..."]]),
            Step(action: "wait.window", ["title": "Plug-in Settings…"]),
        ])
        _ = await e.run(commandID: "INS")
        XCTAssertEqual(r.all, ["Track > Plugin > EQ", "Plugin in Plugin Settings...", "wait Plugin Settings..."])
    }

    func testPopUpPathsAreFixedButTypedTextIsNot() {
        let path = Step(action: "ui.setValue", ["target": ["label": "Insert selector A"], "value": ["Plug-in", "EQ", "EQ3"]])
        let (fixedPath, notes) = LabelFixer.apply([plugin], to: path)
        XCTAssertEqual(fixedPath["value"], ["Plugin", "EQ", "EQ3"])
        XCTAssertEqual(notes.count, 1)
        let text = Step(action: "ui.setValue", ["target": ["label": "Name"], "value": "Plug-in"])
        XCTAssertEqual(LabelFixer.apply([plugin], to: text).0["value"], "Plug-in")
    }

    func testProToolsPackSpellsPlugInBefore2024_10() {
        let packs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Packs").standardized
        let fixes = Compatibility.load(packsIn: packs).first { $0.manifest.id == "pro-tools-starter" }?.fixes ?? []
        XCTAssertEqual(fixes.count, 3)
        let step = Step(action: "ui.setValue", ["target": ["label": "Insert selector B"], "value": ["multi-mono plugin", "EQ", "EQ3 7-Band (mono)"]])
        let old = fixes.filter { $0.applies(app: pt, version: "2024.6") }
        XCTAssertEqual(LabelFixer.apply(old, to: step).0["value"], ["multi-mono plug-in", "EQ", "EQ3 7-Band (mono)"])
        XCTAssertTrue(fixes.filter { $0.applies(app: pt, version: "2024.10") }.isEmpty)
    }

    func testOtherActionsUntouched() async {
        let (e, r) = engine(version: "2025.6", fixes: [plugin], steps: [Step(action: "test.record", ["value": "Plug-in"])])
        _ = await e.run(commandID: "INS")
        XCTAssertEqual(r.all, ["Plug-in"])
    }

    func testLibraryLoadsFixesFromPersonalFolderAndPacks() throws {
        let root = tempDir()
        let lib = Library(root: root)
        try lib.ensureLayout()
        try #"[{"app":"com.avid.ProTools","versions":">=2024.10","from":"Plug-in","to":"Plugin"}]"#
            .write(to: lib.personalURL.appendingPathComponent("fixes.json"), atomically: true, encoding: .utf8)
        let pack = lib.personalURL.appendingPathComponent("packs/pt", isDirectory: true)
        try FileManager.default.createDirectory(at: pack, withIntermediateDirectories: true)
        try JSONEncoder().encode(PackManifest(id: "pt", name: "PT")).write(to: pack.appendingPathComponent("pack.json"))
        try #"{"fixes":[{"app":"com.avid.ProTools","from":"Bounce to","to":"Bounce Mix"}]}"#
            .write(to: pack.appendingPathComponent("fixes.json"), atomically: true, encoding: .utf8)
        lib.reload()
        XCTAssertEqual(Set(lib.fixes.map(\.to)), ["Plugin", "Bounce Mix"])

        try "nope".write(to: lib.personalURL.appendingPathComponent("fixes.json"), atomically: true, encoding: .utf8)
        lib.reload()
        XCTAssertTrue(lib.loadErrors.contains { $0.0.lastPathComponent == "fixes.json" })
    }
}

final class VersionRangeTests: XCTestCase {
    func testValidRanges() {
        for ok in [">=2024.10", "2024.6", "<2026, >=2024.10", "== 12.1"] { XCTAssertTrue(VersionRequirement.isValid(ok), ok) }
        for bad in ["", "latest", ">=", "2024.x", ">=2024.10,"] { XCTAssertFalse(VersionRequirement.isValid(bad), bad) }
    }
}
