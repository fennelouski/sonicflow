import XCTest
@testable import Engine

final class ActionExamplesTests: XCTestCase {
    func testEveryActionHasAnExample() {
        let missing = ActionCatalog.all.map(\.name).filter { (ActionExamples.byName[$0] ?? "").isEmpty }
        XCTAssertEqual(missing, [], "add an example to Engine/ActionExamples.swift")
        let stale = Set(ActionExamples.byName.keys).subtracting(ActionCatalog.all.map(\.name))
        XCTAssertEqual(stale, [], "examples for actions that no longer exist")
        for (name, ex) in ActionExamples.byName { XCTAssertTrue(ex.hasSuffix(".") || ex.hasSuffix("`"), "\(name): end the example with a full stop") }
    }

    func testDryRunSentence() throws {
        XCTAssertEqual(ActionExamples.dryRun(try XCTUnwrap(ActionCatalog.spec("menu.click"))), "In a dry run it finds its target without acting on it.")
        XCTAssertEqual(ActionExamples.dryRun(try XCTUnwrap(ActionCatalog.spec("keys.press"))), "Skipped in a dry run, so a check can't tell whether it would work.")
        XCTAssertEqual(ActionExamples.dryRun(try XCTUnwrap(ActionCatalog.spec("files.exists"))), "Runs in a dry run too: it only reads.")
    }

    func testReferenceHasNoDoubleFullStops() {
        let md = ActionReference.markdown()
        XCTAssertFalse(md.contains(".. "), "a summary ending in a full stop got another one")
        XCTAssertTrue(md.contains("Example: Track > New… in Pro Tools"))
    }
}
