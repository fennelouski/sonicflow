import XCTest
@testable import Engine

final class FirstCommandTests: XCTestCase {
    func testAppsAndChoices() {
        XCTAssertEqual(FirstCommand.apps(daws: ["com.avid.ProTools", "com.ableton.live"]), ["com.avid.ProTools", "com.apple.finder"],
                       "DAWs without safe items are left out; Finder is always offered")
        XCTAssertEqual(FirstCommand.choices(app: "com.apple.finder").map(\.menuTitle).first, "Go > Home")
        XCTAssertTrue(FirstCommand.choices(app: "com.ableton.live").isEmpty)
    }

    func testMakesAValidTwoStepMacro() throws {
        let c = FirstCommand.choices(app: "com.apple.finder")[3]
        let cmd = FirstCommand.make(c)
        XCTAssertEqual(cmd.name, "Finder: Downloads")
        XCTAssertEqual(cmd.steps.map(\.action), ["app.activate", "menu.click"])
        for s in cmd.steps {
            let spec = try XCTUnwrap(ActionCatalog.byName[s.action])
            for p in spec.params where p.required { XCTAssertNotNil(s.json[p.key], "\(s.action) needs \(p.key)") }
        }
        XCTAssertEqual(FirstCommand.make(c, name: "My downloads").name, "My downloads")
        XCTAssertEqual(FirstCommand.make(c, name: "   ").name, "Finder: Downloads")
        XCTAssertNotEqual(FirstCommand.make(c).id, FirstCommand.make(c).id)
        // It reads back from a command file the same way.
        let again = try CommandFile.parse(CommandFile.serialize(cmd), isScript: false)
        XCTAssertEqual(again.steps.map(\.json), cmd.steps.map(\.json))
    }
}
