import XCTest
@testable import Engine

final class SurfacePresetTests: XCTestCase {
    func testTypedValuesKeepTheirKind() {
        XCTAssertEqual(SurfacePreset.value(typed: "3"), .number(3))
        XCTAssertEqual(SurfacePreset.value(typed: "0.5"), .number(0.5))
        XCTAssertEqual(SurfacePreset.value(typed: "true"), .bool(true))
        XCTAssertEqual(SurfacePreset.value(typed: "B"), .string("B"))
        XCTAssertEqual(SurfacePreset.value(typed: "nan"), .string("nan"), "not a number a command could use")
        XCTAssertEqual(SurfacePreset.value(typed: "1e3"), .string("1e3"))
        XCTAssertEqual(SurfacePreset.value(typed: ""), .string(""))
        XCTAssertEqual(SurfacePreset.text(.number(3)), "3")
        XCTAssertEqual(SurfacePreset.text(.string("B")), "B")
    }

    func testAddingPresetsAndKeys() {
        var s = Surface(id: "s", name: "Inserts", items: [])
        XCTAssertEqual(s.addPreset(), "Preset 1")
        s.addPresetKey("slot", value: "A")
        XCTAssertEqual(s.addPreset(), "Preset 2")
        XCTAssertEqual(s.presets[1].values["slot"], "A", "a new preset starts from the last one")
        s.presets[0].name = "Preset 3"
        XCTAssertEqual(s.addPreset(), "Preset 4", "skips a name in use")
        s.addPresetKey("insert", value: 1)
        XCTAssertEqual(s.presetKeys, ["insert", "slot"])
        XCTAssertTrue(s.presetProblems.isEmpty, "\(s.presetProblems)")
        s.removePresetKey("insert")
        XCTAssertEqual(s.presetKeys, ["slot"])
    }

    func testProblemsNameBlankAndRepeatedNamesAndMissingKeys() {
        var s = Surface(id: "s", name: "Inserts", items: [])
        s.presets = [SurfacePreset(name: "A", values: ["slot": "A", "insert": 1]),
                     SurfacePreset(name: "A", values: ["slot": "B"]),
                     SurfacePreset(name: " ", values: ["slot": "C", "insert": 3, "bad key": 1])]
        let p = s.presetProblems
        XCTAssertTrue(p.contains("Two presets are called A: phones can't tell them apart."), "\(p)")
        XCTAssertTrue(p.contains { $0.hasPrefix("A preset has no name") }, "\(p)")
        XCTAssertTrue(p.contains { $0.hasPrefix("A doesn't set insert, bad key") }, "\(p)")
        XCTAssertTrue(p.contains("A preset sets \"bad key\", which {{…}} can't name: use letters, digits and dots."), "\(p)")
        XCTAssertTrue(s.problems(commandExists: { _ in true }).contains("Two presets are called A: phones can't tell them apart."))
    }
}
