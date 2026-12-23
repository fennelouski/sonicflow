import XCTest
@testable import Core
import Engine
import Actions

final class FeedbackBundleTests: XCTestCase {
    func testPacksTheReportPartsFilesAndFolders() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("bundle-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: dir) }
        let session = dir.appendingPathComponent("My session"), a = dir.appendingPathComponent("a/shot.png"), b = dir.appendingPathComponent("b/shot.png")
        for f in [session, a.deletingLastPathComponent(), b.deletingLastPathComponent()] { try fm.createDirectory(at: f, withIntermediateDirectories: true) }
        try Data("one".utf8).write(to: a)
        try Data("three".utf8).write(to: b)
        try Data("notes".utf8).write(to: session.appendingPathComponent("notes.txt"))
        XCTAssertEqual(FeedbackBundle.size(of: a), 3)
        XCTAssertEqual(FeedbackBundle.size(of: session), 5)

        let f = Feedback(message: "It stopped", parts: [.init(.system, "macOS 15"), .init(.session, "Opened")], attachments: ["shot.png", "shot 2.png", "My session"])
        let out = dir.appendingPathComponent("out")
        let zip = try await FeedbackBundle.pack(f, files: [a, b, session], into: out)
        XCTAssertEqual(zip.lastPathComponent, f.folderName + ".zip")
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: out.path), [zip.lastPathComponent], "the staging folder should be gone")

        let back = dir.appendingPathComponent("back")
        try fm.createDirectory(at: back, withIntermediateDirectories: true)
        try await PackIO.unzip(zip, to: back)
        func read(_ p: String) throws -> String { try String(contentsOf: back.appendingPathComponent(f.folderName).appendingPathComponent(p), encoding: .utf8) }
        XCTAssertTrue(try read("report.md").contains("It stopped"))
        XCTAssertEqual(try read("setup.txt"), "macOS 15")
        XCTAssertEqual(try read("session.txt"), "Opened")
        XCTAssertEqual(try read("attachments/shot.png"), "one")
        XCTAssertEqual(try read("attachments/shot 2.png"), "three")
        XCTAssertEqual(try read("attachments/My session/notes.txt"), "notes")
        XCTAssertTrue(fm.fileExists(atPath: a.path), "the originals stay")
    }
}
