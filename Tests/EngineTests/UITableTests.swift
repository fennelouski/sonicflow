import XCTest
@testable import Engine

final class UITableTests: XCTestCase {
    typealias N = UIDumpNode
    static func cell(_ text: String, inValue: Bool = false) -> N {
        N(role: "AXCell", children: [inValue ? N(role: "AXStaticText", value: text) : N(role: "AXStaticText", title: text)])
    }
    static func row(_ texts: [String], inValue: Bool = false) -> N { N(role: "AXRow", children: texts.map { cell($0, inValue: inValue) }) }

    /// Pro Tools 2023.6: a header table whose row holds the titles, then a table of rows; titles in the static text.
    func testHeaderTableThenRows() {
        let header = N(role: "AXTable", title: "Memory Locations", children: [
            Self.row(["Numeration", "Name", "Main Counter"]),
            N(role: "AXColumn", title: "Numeration"), N(role: "AXColumn", title: "Name"), N(role: "AXColumn", title: "Main Counter"),
        ])
        let data = N(role: "AXTable", title: "Memory Locations", children: [
            Self.row(["1", "Verse", "1|1|000"]),
            Self.row(["Selected. 2", "Selected. Chorus", "Selected. 17|1|000"]),
            Self.row(["3", "", "33|1|000"]),
        ])
        let t = UITable.read([header, data])
        XCTAssertEqual(t.columns, ["Numeration", "Name", "Main Counter"])
        XCTAssertEqual(t.rows.map(\.cells), [["1", "Verse", "1|1|000"], ["2", "Chorus", "17|1|000"], ["3", "", "33|1|000"]])
        XCTAssertEqual(t.rows.map(\.selected), [false, true, false])
        XCTAssertEqual(t.column("main"), 2)
        XCTAssertEqual(t.column("Name"), 1)
    }

    /// Pro Tools 2023.12: the header's row sits under a column, and cells keep their text in the value.
    func testHeaderRowUnderAColumnAndTextInValue() {
        let header = N(role: "AXTable", children: [N(role: "AXColumn", children: [Self.row(["Numeration", "Marker Name", "Main Counter", "Comments"], inValue: true)])])
        let data = N(role: "AXTable", children: [Self.row(["4", "Bridge", "0:42.000", ""], inValue: true)])
        let t = UITable.read([header, data])
        XCTAssertEqual(t.columns, ["Numeration", "Marker Name", "Main Counter", "Comments"])
        XCTAssertEqual(t.rows.first?.cells, ["4", "Bridge", "0:42.000", ""])
        XCTAssertEqual(t.column("marker name"), 1)
    }

    /// One table: titles from its columns, and columns made up for cells past them.
    func testOneTableWithColumnTitles() {
        let table = N(role: "AXTable", children: [
            N(role: "AXColumn", title: "Name"), N(role: "AXColumn", title: "Kind"),
            Self.row(["Vox.wav", "WAV", "48 kHz"]),
        ])
        let t = UITable.read([table])
        XCTAssertEqual(t.columns, ["Name", "Kind", "Column 3"])
        XCTAssertEqual(UITable.read([]).rows, [])
        guard case .object(let o) = t.json, case .array(let rows)? = o["rows"], case .object(let r)? = rows.first,
              case .object(let values)? = r["values"] else { return XCTFail("json") }
        XCTAssertEqual(values["Kind"], .string("WAV"))
        XCTAssertEqual(r["selected"], .bool(false))
    }

    /// A name used twice, as Pro Tools 2023.6 has two Name columns, keeps the first that isn't empty.
    func testDuplicateColumnNamesInJSON() {
        let t = UITable(columns: ["Name", "Name"], rows: [.init(cells: ["", "Intro"])])
        guard case .object(let o) = t.json, case .array(let rows)? = o["rows"], case .object(let r)? = rows.first,
              case .object(let values)? = r["values"] else { return XCTFail("json") }
        XCTAssertEqual(values["Name"], .string("Intro"))
    }
}
