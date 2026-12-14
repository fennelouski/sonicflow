import XCTest
@testable import Engine

final class CommandTemplatesTests: XCTestCase {
    func testEveryTemplateIsCompleteForEachApp() {
        XCTAssertGreaterThanOrEqual(CommandTemplates.all.count, 6)
        XCTAssertEqual(Set(CommandTemplates.all.map(\.id)).count, CommandTemplates.all.count, "ids are unique")
        for t in CommandTemplates.all {
            for app in [nil, "com.avid.ProTools", "com.apple.logic10"] as [String?] {
                let c = t.make(app: app)
                XCTAssertEqual(c.app, app)
                XCTAssertFalse(c.steps.isEmpty, t.id)
                for (i, s) in c.allSteps.enumerated() {
                    guard let spec = ActionCatalog.spec(s.action) else { XCTFail("\(t.id) step \(i + 1): \(s.action) isn't an action"); continue }
                    for p in spec.params where p.required && s.json[p.key] == nil && !(p.key == "target" && s.target != nil) {
                        XCTFail("\(t.id) step \(i + 1) (\(s.action)) needs \(p.key)")
                    }
                }
                XCTAssertEqual(VariableScope.unknown(in: c).map(\.name), [], "\(t.id): every {{name}} is set")
                // Ask asks first, then brings the app forward to type into it; Files works in Finder.
                if app != nil, t.id != "files" { XCTAssertTrue(c.steps.prefix(2).contains { $0.action == "app.activate" }, "\(t.id) brings the app forward") }
            }
        }
    }

    func testTwoCommandsFromOneTemplateAreSeparate() {
        let t = CommandTemplates.template("ask")!
        XCTAssertNotEqual(t.make(app: nil).id, t.make(app: nil).id)
    }
}
