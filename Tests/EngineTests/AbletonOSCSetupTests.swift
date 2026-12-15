import XCTest
@testable import Engine

final class AbletonOSCSetupTests: XCTestCase {
    func testStatesFromTheFolder() {
        let none: (String) -> Bool = { _ in false }, all: (String) -> Bool = { _ in true }
        XCTAssertEqual(AbletonOSCSetup.state(entries: nil, hasInit: all), .noFolder)
        XCTAssertEqual(AbletonOSCSetup.state(entries: ["Launchpad"], hasInit: all), .missing)
        XCTAssertEqual(AbletonOSCSetup.state(entries: ["AbletonOSC"], hasInit: all), .installed)
        XCTAssertEqual(AbletonOSCSetup.state(entries: ["AbletonOSC"], hasInit: none), .nested, "the zip's outer folder copied whole")
        XCTAssertEqual(AbletonOSCSetup.state(entries: ["AbletonOSC-master"], hasInit: all), .misnamed("AbletonOSC-master"))
        XCTAssertEqual(AbletonOSCSetup.state(entries: ["AbletonOSC-master"], hasInit: none), .missing, "a folder without the script isn't it")
        XCTAssertTrue(AbletonOSCSetup.message(.misnamed("AbletonOSC-master")).contains("Rename the folder AbletonOSC"))
    }

    func testReadsARealFolder() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        XCTAssertEqual(AbletonOSCSetup.state(home: home), .noFolder)
        let script = AbletonOSCSetup.remoteScripts(home: home).appendingPathComponent("AbletonOSC-main")
        try FileManager.default.createDirectory(at: script, withIntermediateDirectories: true)
        XCTAssertEqual(AbletonOSCSetup.state(home: home), .missing)
        try Data().write(to: script.appendingPathComponent("__init__.py"))
        XCTAssertEqual(AbletonOSCSetup.state(home: home), .misnamed("AbletonOSC-main"))
        XCTAssertEqual(AbletonOSCSetup.remoteScripts(home: URL(fileURLWithPath: "/Users/sam")).path, "/Users/sam/Music/Ableton/User Library/Remote Scripts")
    }
}
