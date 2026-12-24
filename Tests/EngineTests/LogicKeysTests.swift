import XCTest
@testable import Engine

final class LogicKeysTests: XCTestCase {
    func entry(_ code: Int, _ modifier: Int = 0) -> [String: Any] { ["CharCode": code, "Modifier": modifier, "Flags": 0, "Key": 0] }

    func testReadsTheKeyLogicSaved() throws {
        let table: [String: Any] = ["589": entry(63233, 36), "111": entry(108), "592": entry(127, 44), "7": entry(83, 1)]
        XCTAssertEqual(try LogicKeys.chord("589", in: table), KeyChord(parsing: "ctrl+opt+down"))
        XCTAssertEqual(try LogicKeys.chord("111", in: table), KeyChord(parsing: "l"))
        XCTAssertEqual(try LogicKeys.chord("592", in: table), KeyChord(parsing: "ctrl+opt+cmd+delete"))
        XCTAssertEqual(try LogicKeys.chord("7", in: table), KeyChord(parsing: "shift+s"))
    }

    func testNothingSavedMeansTheDefaultKey() throws {
        XCTAssertNil(try LogicKeys.chord("589", in: nil))
        XCTAssertNil(try LogicKeys.chord("589", in: [:]))
    }

    func testACommandWithoutAKeyStopsInsteadOfPressingAnothersKey() {
        let table: [String: Any] = ["111": entry(108), "5": entry(0)]
        XCTAssertThrowsError(try LogicKeys.chord("589", in: table))
        XCTAssertThrowsError(try LogicKeys.chord("5", in: table), "a Touch Bar entry isn't a key")
    }
}
