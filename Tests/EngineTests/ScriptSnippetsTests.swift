import XCTest
@testable import Engine

final class ScriptSnippetsTests: XCTestCase {
    func testSnippetsUseTheCommandsAppAndAppendOnTheirOwnLine() {
        let s = ScriptSnippets.all(app: "com.apple.logic10")
        XCTAssertEqual(s.first?.code, "await app(\"com.apple.logic10\").menu(\"Track\", \"New...\").click();")
        XCTAssertEqual(Set(s.map(\.title)).count, s.count)
        XCTAssertEqual(ScriptSnippets.append("b();", to: ""), "b();\n")
        XCTAssertEqual(ScriptSnippets.append("b();", to: "a();"), "a();\nb();\n")
        XCTAssertEqual(ScriptSnippets.append("b();", to: "a();\n"), "a();\nb();\n")
    }
}
