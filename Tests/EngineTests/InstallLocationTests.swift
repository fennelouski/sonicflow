import XCTest
@testable import Engine

final class InstallLocationTests: XCTestCase {
    func testApplicationsFoldersAreFine() {
        XCTAssertNil(InstallLocation.problem(bundlePath: "/Applications/SonicFlow.app", home: "/Users/a"))
        XCTAssertNil(InstallLocation.problem(bundlePath: "/Applications/Audio/SonicFlow.app", home: "/Users/a"))
        XCTAssertNil(InstallLocation.problem(bundlePath: "/Users/a/Applications/SonicFlow.app", home: "/Users/a"))
        XCTAssertNil(InstallLocation.advice(nil, appName: "SonicFlow"))
    }

    func testTranslocatedAndElsewhere() {
        XCTAssertEqual(InstallLocation.problem(bundlePath: "/private/var/folders/x/T/AppTranslocation/ABC/d/SonicFlow.app", home: "/Users/a"), .translocated)
        XCTAssertEqual(InstallLocation.problem(bundlePath: "/Volumes/SonicFlow/SonicFlow.app", home: "/Users/a"), .outsideApplications(folder: "/Volumes/SonicFlow"))
        // Not fooled by a folder whose name starts with Applications.
        XCTAssertNotNil(InstallLocation.problem(bundlePath: "/ApplicationsOld/SonicFlow.app", home: "/Users/a"))
        let advice = InstallLocation.advice(.translocated, appName: "SonicFlow") ?? ""
        XCTAssertTrue(advice.contains("drag SonicFlow into Applications"), advice)
    }
}

final class InstallLocationHomeTests: XCTestCase {
    func testDownloadsIsShortenedToTilde() {
        XCTAssertEqual(InstallLocation.problem(bundlePath: "/Users/a/Downloads/SonicFlow.app", home: "/Users/a"), .outsideApplications(folder: "~/Downloads"))
    }
}
