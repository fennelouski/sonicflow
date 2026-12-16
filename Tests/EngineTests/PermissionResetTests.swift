import XCTest
@testable import Engine

final class PermissionResetTests: XCTestCase {
    func testArgumentsResetOnlyThisApp() {
        XCTAssertEqual(PermissionReset.arguments(permission: "accessibility", bundleID: "com.nathanfennel.SonicFlow"),
                       ["reset", "Accessibility", "com.nathanfennel.SonicFlow"])
        XCTAssertEqual(PermissionReset.arguments(permission: "inputMonitoring", bundleID: "com.example.App")?[1], "ListenEvent")
        XCTAssertEqual(PermissionReset.arguments(permission: "screenRecording", bundleID: "com.example.App")?[1], "ScreenCapture")
        // Without a bundle ID tccutil would reset every app's entry, so there's no command.
        XCTAssertNil(PermissionReset.arguments(permission: "accessibility", bundleID: ""))
        XCTAssertNil(PermissionReset.arguments(permission: "accessibility", bundleID: "two words"))
        XCTAssertNil(PermissionReset.arguments(permission: "automation", bundleID: "com.example.App"))
    }

    func testCommandLineMatchesKnownIssues() {
        XCTAssertEqual(PermissionReset.commandLine(permission: "accessibility", bundleID: "com.nathanfennel.SonicFlow"),
                       "tccutil reset Accessibility com.nathanfennel.SonicFlow")
    }

    func testStaleOnlyAfterTheWait() {
        let asked = Date(timeIntervalSince1970: 1000)
        XCTAssertFalse(PermissionReset.looksStale(askedAt: nil, now: asked, granted: false))
        XCTAssertFalse(PermissionReset.looksStale(askedAt: asked, now: asked.addingTimeInterval(9), granted: false))
        XCTAssertTrue(PermissionReset.looksStale(askedAt: asked, now: asked.addingTimeInterval(10), granted: false))
        XCTAssertFalse(PermissionReset.looksStale(askedAt: asked, now: asked.addingTimeInterval(60), granted: true))
    }
}
