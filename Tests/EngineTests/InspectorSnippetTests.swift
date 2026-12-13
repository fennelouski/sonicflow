import XCTest
@testable import Engine

final class InspectorSnippetTests: XCTestCase {
    typealias A = InspectorSnippet.Ancestor

    func testTrackHeaderBecomesWithinAndSessionWindowIsGeneralized() {
        let ancestors = [A(role: "group", label: "Edit Window"), A(role: "group", label: "FX - Rev - Aux Track "), A(role: "group", label: nil)]
        XCTAssertEqual(InspectorSnippet.within(ancestors), "FX - Rev - * Track")
        let t = InspectorSnippet.refine(Target(role: "button", label: "Mute", path: [0, 3, 2], window: "Edit: Song 12 v3"), ancestors: ancestors)
        XCTAssertEqual(t, Target(role: "button", label: "Mute", window: "Edit: *", within: "FX - Rev - * Track"))
        XCTAssertEqual(InspectorSnippet.script(t, app: "com.avid.ProTools"),
                       #"await app("com.avid.ProTools").window("Edit: *").element({ role: "button", label: "Mute", within: "FX - Rev - * Track" }).click();"#)
    }

    func testPlainControlsUseTheShortFinders() {
        let t = InspectorSnippet.refine(Target(role: "button", label: "Create \"Now\"", window: "New Tracks"), ancestors: [A(label: "Not a track")])
        XCTAssertNil(t.within)
        XCTAssertEqual(InspectorSnippet.script(t, app: "com.avid.ProTools"), #"await app("com.avid.ProTools").window("New Tracks").button("Create \"Now\"").click();"#)
        XCTAssertEqual(InspectorSnippet.script(Target(role: "group", path: [1, 0]), app: nil), #"await app("com.example.App").element({ role: "group", path: [1, 0] }).click();"#)
        XCTAssertEqual(InspectorSnippet.generalizeWindow("Mix: x"), "Mix: *")
        XCTAssertEqual(InspectorSnippet.generalizeWindow("Edit: "), "Edit: ")
        XCTAssertEqual(InspectorSnippet.generalizeWindow("Bounce"), "Bounce")
        XCTAssertEqual(InspectorSnippet.step(t).action, "ui.click")
        XCTAssertNil(InspectorSnippet.within([A(label: "Bass - Some-Odd Track")]), "a hyphen in the kind isn't a header")
    }

    func testFailedStepPosition() {
        let f = { (i: String) in RunRecord.Failure(stepIndex: i, message: "", suggestion: "").topLevelStep }
        XCTAssertEqual(f("4"), 3)
        XCTAssertEqual(f("3.2"), 2)
        XCTAssertNil(f("0"))
        XCTAssertNil(f("catch.1"))
    }
}
