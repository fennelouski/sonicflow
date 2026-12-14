import XCTest
@testable import Engine

final class ScriptTemplateTests: XCTestCase {
    func testEveryTemplateChecksCleanAndMakesAScript() {
        let index = ScriptCompletionIndex(definitions: ScriptCompletionTests.definitions)
        let actions = Set(ActionCatalog.all.map(\.name))
        XCTAssertEqual(Set(ScriptTemplate.all.map(\.id)).count, ScriptTemplate.all.count, "ids are unique")
        for t in ScriptTemplate.all {
            let source = t.source(app: "com.apple.logic10")
            XCTAssertFalse(source.contains("APP_ID"), t.id)
            let found = ScriptCheck.check(source, index: index, actions: actions, inputs: t.inputs.map(\.key))
            XCTAssertTrue(found.isEmpty, "\(t.id): \(found)")
            let c = t.make(app: "com.apple.logic10")
            XCTAssertEqual(c.name, t.title)
            XCTAssertEqual(c.inputs.map(\.key), t.inputs.map(\.key))
            guard case .script(let s) = c.kind else { return XCTFail("\(t.id) isn't a script") }
            XCTAssertEqual(s, source)
        }
        XCTAssertTrue(ScriptTemplate.all[0].source(app: nil).contains("com.avid.ProTools"))
    }
}
