import XCTest
@testable import Engine

final class AppFamilyTests: XCTestCase {
    func testRXVersionsAreOneApp() {
        XCTAssertEqual(AppFamily.members("com.izotope.RX"), ["com.izotope.RX12", "com.izotope.RX11", "com.izotope.RX10"])
        XCTAssertEqual(AppFamily.members("com.avid.ProTools"), ["com.avid.ProTools"])
        XCTAssertEqual(AppFamily.canonical("com.izotope.RX11"), "com.izotope.RX")
        XCTAssertEqual(AppFamily.canonical("com.apple.logic10"), "com.apple.logic10")
        XCTAssertTrue(AppFamily.same("com.izotope.RX12", "com.izotope.RX"))
        XCTAssertFalse(AppFamily.same("com.izotope.RX12", "com.avid.ProTools"))
        XCTAssertEqual(AppNames.bundleID(forName: "iZotope RX"), "com.izotope.RX")
        XCTAssertEqual(AppNames.bundleID(forName: "RX 12"), "com.izotope.RX")
        XCTAssertEqual(AppNames.display("com.izotope.RX"), "iZotope RX")
        // A deck or trigger scoped to RX matches the frontmost RX, which is reported by its family ID.
        XCTAssertTrue(TriggerScope.app(bundleID: "com.izotope.RX").matches(bundleID: AppFamily.canonical("com.izotope.RX11"), windowTitle: nil))
    }
}
