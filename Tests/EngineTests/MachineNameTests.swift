import XCTest
@testable import Engine

final class MachineNameTests: XCTestCase {
    func testNamesAreReadWithoutTheNetwork() throws {
        XCTAssertFalse(MachineName.network.isEmpty)
        XCTAssertFalse(MachineName.computer.isEmpty)
        // ProcessInfo.hostName looks the Mac up on the network, which hangs behind macOS's local network prompt on a first start.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        for folder in ["App", "Actions", "CLI", "Core", "Engine", "ScriptAPI", "Server", "Sync", "Triggers"] {
            let files = FileManager.default.enumerator(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil)
            while let f = files?.nextObject() as? URL {
                guard f.pathExtension == "swift", f.lastPathComponent != "MachineName.swift" else { continue }
                let text = try String(contentsOf: f, encoding: .utf8)
                XCTAssertFalse(text.contains("processInfo.hostName") || text.contains("Host.current()"), "\(f.lastPathComponent) looks up the Mac's name on the network. Use MachineName.")
            }
        }
    }
}
