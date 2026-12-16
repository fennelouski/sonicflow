import XCTest
import Engine
@testable import Core

final class MCPServerTests: XCTestCase {
    func make(readOnly: Bool = false) throws -> (MCPServer, Library) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("mcp-\(UUID().uuidString)")
        let lib = Library(root: root)
        try lib.ensureLayout()
        lib.reload()
        let server = MCPServer(library: lib, readOnly: readOnly, lint: { "linted \($0.lastPathComponent)" },
                               dryRun: { id, inputs in "dry \(id) \(inputs.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ","))" },
                               actionsReference: { "# Actions" }, scriptTypes: "declare const ui: UI;")
        return (server, lib)
    }

    func call(_ s: MCPServer, _ line: String) throws -> [String: JSONValue] {
        let out = try XCTUnwrap(s.handle(line: line))
        return try XCTUnwrap(JSONValue.decode(out).objectValue)
    }

    func text(_ reply: [String: JSONValue]) -> String? {
        reply["result"]?.objectValue?["content"]?.arrayValue?.first?.objectValue?["text"]?.stringValue
    }

    func testHandshakeAndToolList() throws {
        let (s, _) = try make()
        let hi = try call(s, #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#)
        XCTAssertEqual(hi["id"], .number(1))
        XCTAssertEqual(hi["result"]?.objectValue?["serverInfo"]?.objectValue?["name"], .string("sonicflow"))
        XCTAssertNil(s.handle(line: #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#), "notifications get no answer")
        let list = try call(s, #"{"jsonrpc":"2.0","id":"a","method":"tools/list"}"#)
        XCTAssertEqual(list["id"], .string("a"))
        let names = list["result"]?.objectValue?["tools"]?.arrayValue?.compactMap { $0.objectValue?["name"]?.stringValue } ?? []
        XCTAssertEqual(names, ["list_commands", "read_command", "search_code", "write_command", "lint_command", "dry_run", "list_decks", "read_deck", "write_deck", "describe_actions", "script_api"])
        XCTAssertEqual(try call(s, #"{"jsonrpc":"2.0","id":2,"method":"nope"}"#)["error"]?.objectValue?["code"], .number(-32601))
        XCTAssertEqual(try call(s, "not json")["error"]?.objectValue?["code"], .number(-32700))
    }

    func testWriteReadListAndDryRun() throws {
        let (s, lib) = try make()
        let file = #"{\"id\":\"agent.save\",\"name\":\"Save it\",\"app\":\"com.avid.ProTools\",\"steps\":[{\"action\":\"keys.press\",\"key\":\"cmd+s\"}]}"#
        let wrote = try call(s, #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"write_command","arguments":{"format":"json","file":""# + file + #""}}}"#)
        XCTAssertEqual(wrote["result"]?.objectValue?["isError"], .bool(false))
        XCTAssertEqual(text(wrote), "Created Save it (agent.save).\n\nlinted agent.save.json")
        XCTAssertEqual(lib.commands["agent.save"]?.layer, .personal)

        let listed = text(try call(s, #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"list_commands","arguments":{"query":"save"}}}"#)) ?? ""
        XCTAssertTrue(listed.contains("agent.save\tSave it\tPro Tools\tmacro\tPersonal"), listed)

        let read = text(try call(s, #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"read_command","arguments":{"id":"agent.save"}}}"#)) ?? ""
        XCTAssertTrue(read.hasPrefix("Layer: Personal\nFile: agent.save.json"), read)
        XCTAssertTrue(read.contains("cmd+s"))

        let again = text(try call(s, #"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"write_command","arguments":{"format":"json","file":""# + file + #""}}}"#)) ?? ""
        XCTAssertTrue(again.hasPrefix("Saved Save it (agent.save). The version before is in its History."), again)

        let dry = text(try call(s, #"{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"dry_run","arguments":{"id":"agent.save","inputs":{"name":"Vox","n":2}}}}"#))
        XCTAssertEqual(dry, "dry agent.save n=2,name=Vox")
    }

    func testBadInputIsAToolError() throws {
        let (s, _) = try make()
        let bad = try call(s, #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"write_command","arguments":{"format":"json","file":"{nope"}}}"#)
        XCTAssertEqual(bad["result"]?.objectValue?["isError"], .bool(true))
        let missing = try call(s, #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"read_command","arguments":{"id":"none"}}}"#)
        XCTAssertEqual(missing["result"]?.objectValue?["isError"], .bool(true))
    }

    func testReadOnlyLeavesOutWriting() throws {
        let (s, _) = try make(readOnly: true)
        XCTAssertFalse(s.tools.contains { $0.name == "write_command" })
        let r = try call(s, #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"write_command","arguments":{"format":"json","file":"{}"}}}"#)
        XCTAssertEqual(r["error"]?.objectValue?["message"], .string("This server was started with --read-only."))
    }

    func testWriteAndReadADeck() throws {
        let (s, lib) = try make()
        let file = #"{\"id\":\"mix\",\"name\":\"Mix\",\"rows\":2,\"columns\":4,\"buttons\":[{\"position\":0,\"label\":\"Save\",\"commandID\":\"nope\"}]}"#
        let wrote = text(try call(s, #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"write_deck","arguments":{"file":""# + file + #""}}}"#)) ?? ""
        XCTAssertTrue(wrote.hasPrefix("Created the deck Mix (mix). These keys' commands aren't in the library: nope."), wrote)
        XCTAssertTrue(wrote.hasSuffix("linted mix.json"))
        XCTAssertEqual(lib.decks["mix"]?.value.buttons.first?.label, "Save")
        let listed = text(try call(s, #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"list_decks","arguments":{}}}"#)) ?? ""
        XCTAssertTrue(listed.contains("mix\tMix\t2x4\tany app\tPersonal"), listed)
        let read = text(try call(s, #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"read_deck","arguments":{"id":"mix"}}}"#)) ?? ""
        XCTAssertTrue(read.hasPrefix("Layer: Personal\nFile: mix.json"), read)
        let bad = try call(s, #"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"write_deck","arguments":{"file":"{\"id\":\"x\"}"}}}"#)
        XCTAssertEqual(bad["result"]?.objectValue?["isError"], .bool(true))
    }
}
