import XCTest
@testable import Engine

final class AppFamilyTests: XCTestCase {
    func testRXVersionsAreOneApp() {
        let rx = AppFamily.members("com.izotope.RX")
        XCTAssertEqual(Array(rx.prefix(1)), ["com.izotope.RX30"], "newest first")
        for v in ["com.izotope.RX12", "com.izotope.RX11", "com.izotope.RX10", "com.izotope.RX8"] { XCTAssertTrue(rx.contains(v), v) }
        XCTAssertLessThan(rx.firstIndex(of: "com.izotope.RX12")!, rx.firstIndex(of: "com.izotope.RX8")!)
        XCTAssertEqual(AppFamily.canonical("com.izotope.RX8"), "com.izotope.RX", "RX 8, as on the studio's Mac")
        XCTAssertEqual(AppFamily.canonical("com.izotope.rx11"), "com.izotope.RX", "either case")
        XCTAssertEqual(AppFamily.canonical("com.izotope.RXConnect"), "com.izotope.RXConnect", "only a version number follows")
        XCTAssertEqual(AppNames.display("com.izotope.RX8"), "iZotope RX 8")
        for name in ["RX 8", "iZotope RX 8 Audio Editor", "iZotope RX 11", "rx 10"] { XCTAssertEqual(AppNames.bundleID(forName: name), "com.izotope.RX", name) }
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

    func testSteinbergVersionsMatchByNumber() {
        for id in ["com.steinberg.cubase14", "com.steinberg.cubase16", "com.steinberg.cubase27", "com.steinberg.cubasepro", "com.steinberg.cubase"] {
            XCTAssertEqual(AppFamily.canonical(id), "com.steinberg.cubase", id)
        }
        XCTAssertEqual(AppFamily.canonical("com.steinberg.nuendo15"), "com.steinberg.nuendo")
        XCTAssertEqual(AppFamily.canonical("com.steinberg.cubasesomethingelse"), "com.steinberg.cubasesomethingelse", "only a version number follows")
        XCTAssertEqual(AppFamily.members("com.steinberg.cubase").first, "com.steinberg.cubase30")
        XCTAssertTrue(AppFamily.members("com.steinberg.nuendo").contains("com.steinberg.nuendo14"))
        XCTAssertEqual(AppNames.display("com.steinberg.cubase16"), "Cubase 16")
        XCTAssertEqual(AppNames.display("com.steinberg.nuendo"), "Nuendo")
        for name in ["Cubase", "Cubase 14", "Cubase Pro 14", "cubase pro"] { XCTAssertEqual(AppNames.bundleID(forName: name), "com.steinberg.cubase", name) }
        XCTAssertEqual(AppNames.bundleID(forName: "Nuendo 15"), "com.steinberg.nuendo")
        XCTAssertNil(AppNames.bundleID(forName: "Cubase Remote"))
        XCTAssertTrue(TriggerScope.app(bundleID: "com.steinberg.cubase").matches(bundleID: AppFamily.canonical("com.steinberg.cubase16"), windowTitle: nil))
    }
}
