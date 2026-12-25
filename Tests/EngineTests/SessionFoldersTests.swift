import XCTest
@testable import Engine

final class SessionFoldersTests: XCTestCase {
    private var root = URL(fileURLWithPath: "/")
    private let fm = FileManager.default

    override func setUpWithError() throws {
        root = tempDir()
    }
    override func tearDown() { try? fm.removeItem(at: root) }

    @discardableResult private func add(_ path: String) throws -> URL {
        let u = root.appendingPathComponent(path)
        try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: u)
        return u
    }
    private func names(_ files: [SessionFolders.File]) -> [String] { files.map { ($0.path as NSString).lastPathComponent }.sorted() }

    func testSearchLeavesOutLinksAndHiddenFolders() throws {
        try add("Set/A/A.ptx"); try add("Set/.old/B.ptx"); try add("Elsewhere/C.ptx"); try add("Set/A/notes.txt")
        try fm.createSymbolicLink(at: root.appendingPathComponent("Set/Linked"), withDestinationURL: root.appendingPathComponent("Elsewhere"))
        try fm.createSymbolicLink(at: root.appendingPathComponent("Set/D.ptx"), withDestinationURL: root.appendingPathComponent("Elsewhere/C.ptx"))
        XCTAssertEqual(names(try SessionFolders.sessions(in: root.appendingPathComponent("Set").path)), ["A.ptx"])
    }

    func testSkippedFolderCountsOnceWithWhatIsInIt() throws {
        try add("Set/A/A.ptx"); try add("Set/B/B.ptx"); try add("Set/B/Alt/B2.ptx"); try add("Set/Bee/C.ptx")
        let files = try SessionFolders.sessions(in: root.appendingPathComponent("Set").path) { ["B", "Alt"].contains($0.lastPathComponent) }
        XCTAssertEqual(names(files.filter { $0.skippedFolder == nil }), ["A.ptx", "C.ptx"], "Bee only starts like B")
        XCTAssertEqual(Set(files.compactMap(\.skippedFolder)).map { ($0 as NSString).lastPathComponent }, ["B"])
    }

    func testTheWholeDiskAndLinksAreRefused() throws {
        XCTAssertThrowsError(try SessionFolders.check("/"))
        XCTAssertThrowsError(try SessionFolders.check("/usr/.."))
        XCTAssertNoThrow(try SessionFolders.check(root.path))
        let link = root.appendingPathComponent("Link")
        try fm.createSymbolicLink(at: link, withDestinationURL: root)
        XCTAssertThrowsError(try SessionFolders.check(link.path))
    }

    func testNextSessionGoesRoundAndNeverGuesses() throws {
        let two = try add("Song 2/Song 2.ptx"), one = try add("Song 1/Song 1.ptx"), ten = try add("Song 10/Song 10.ptx")
        try add("Song 4/a.ptx"); try add("Song 4/b.ptx"); try add("Song 5/notes.txt")
        try fm.createSymbolicLink(at: root.appendingPathComponent("Song 6"), withDestinationURL: one.deletingLastPathComponent())
        XCTAssertEqual(try SessionQueue.next(after: two.path)?.file.lastPathComponent, ten.lastPathComponent, "not the folder with two, none, or a link")
        XCTAssertEqual(try SessionQueue.next(after: ten.path)?.file.lastPathComponent, one.lastPathComponent)
        XCTAssertEqual(try SessionQueue.next(after: two.path) { $0.lastPathComponent == "Song 10" }?.file.lastPathComponent, one.lastPathComponent)
        XCTAssertNil(try SessionQueue.next(after: two.path) { _ in true })
        XCTAssertThrowsError(try SessionQueue.next(after: "Disk:Songs:Song.ptx"))
        XCTAssertThrowsError(try SessionQueue.next(after: root.appendingPathComponent("gone.ptx").path))
    }

    func testLabelNames() throws {
        XCTAssertNil(try FinderLabel.number(nil)); XCTAssertNil(try FinderLabel.number("")); XCTAssertNil(try FinderLabel.number("None"))
        XCTAssertEqual(try FinderLabel.number("green"), 2)
        XCTAssertThrowsError(try FinderLabel.number("Teal"))
    }

    #if os(macOS)
    func testLabelsAreTheOnesFinderSets() throws {
        for (i, name) in FinderLabel.names.enumerated().dropFirst() {
            var u = try add("\(name)/x.ptx").deletingLastPathComponent()
            var v = URLResourceValues(); v.labelNumber = i
            try u.setResourceValues(v)
            let fresh = URL(fileURLWithPath: u.path)
            XCTAssertTrue(try FinderLabel.has(i, fresh), name)
            XCTAssertFalse(try FinderLabel.has(i % 7 + 1, fresh), name)
            XCTAssertEqual(try fresh.resourceValues(forKeys: [.tagNamesKey]).tagNames, [name], "the color has this name in Finder")
        }
    }
    #endif

    func testPlanSaysHowManyFoldersWereSkipped() {
        let q = BounceQueue.plan(sessions: ["/A/Song.ptx"], outputs: ["Out 1-2"], buses: [], fileType: "WAV") { _ in false }
        XCTAssertTrue(q.summary(openSession: nil, skipped: 0, labelled: 2, label: "Green").contains("2 folders with a green label skipped."))
        XCTAssertFalse(q.summary(openSession: nil, skipped: 0).contains("label"))
    }

    func testMenuToggleOnlyActsWhenTheMenuIsClear() {
        func pick(_ items: [(title: String?, enabled: Bool)]) -> MenuToggle.Choice { MenuToggle.choice(items, wanted: "Make Active", opposite: "Make Inactive") }
        XCTAssertEqual(pick([(nil, true), ("Make Active", true)]), .choose(1))
        XCTAssertEqual(pick([("Make Inactive", true)]), .already)
        XCTAssertEqual(pick([("Make Active", false), ("Make Inactive", true)]), .already)
        XCTAssertEqual(pick([("Make Active", true), ("Make Inactive", true)]), .unclear)
        XCTAssertEqual(pick([("Bypass", true)]), .unclear)
    }
}
