import XCTest
@testable import Engine

final class PTSLTests: XCTestCase {
    func testRequestBytesMatchTheSchema() throws {
        // RegisterConnection (70), header version 5, body "{}", as the protobuf library encodes it.
        XCTAssertEqual(PTSL.request(command: 70, sessionID: "", body: "{}"), [0x0a, 0x04, 0x10, 0x46, 0x18, 0x05, 0x12, 0x02, 0x7b, 0x7d])
        let withSession = try ProtoMessage(PTSL.request(command: 73, sessionID: "abc", body: "{}"))
        XCTAssertEqual(try withSession.message(1)?.string(4), "abc")
        XCTAssertEqual(try withSession.message(1)?.int(2), 73)
    }

    func testResponsesAndErrors() throws {
        var header = ProtoWriter(); header.int(2, 85); header.int(3, PTSL.failed)
        var w = ProtoWriter(); w.message(1, header.bytes)
        w.string(3, #"{"errors":[{"command_error_type":"PT_NoOpenedSession","command_error_message":"","is_warning":false}]}"#)
        let r = try PTSL.response(w.bytes)
        XCTAssertEqual(r.status, PTSL.failed)
        let f = PTSL.failure(PTSL.command("SetTrackMuteState")!, r)
        XCTAssertEqual(f.message, "Open a session in Pro Tools first.")
        XCTAssertFalse(f.needsRegistration)
        // Numbers work as well as names, and messages that name RegisterConnection mean registering again.
        let numeric = PTSL.Response(status: 4, body: "", errorJSON: #"{"errors":[{"command_error_type":133}]}"#)
        XCTAssertEqual(PTSL.failure(PTSL.command("SetTrackColor")!, numeric).message, "SetTrackColor needs Pro Tools 2025.10 or later.")
        let refused = PTSL.Response(status: 4, body: "", errorJSON: #"{"errors":[{"command_error_type":100,"command_error_message":"Request refused. Use the RegisterConnection command first."}]}"#)
        XCTAssertTrue(PTSL.failure(PTSL.command(42.description)!, refused).needsRegistration)
    }

    func testCommandNamesAndBodies() {
        XCTAssertEqual(PTSL.command("selectTracksByName")?.id, 73)
        XCTAssertEqual(PTSL.command("CId_GetTrackList")?.id, 3)
        XCTAssertEqual(PTSL.command("set_track_solo_state")?.id, 86)
        XCTAssertEqual(PTSL.command("158")?.id, 158, "numbers SonicFlow doesn't name pass through")
        XCTAssertNil(PTSL.command("Nope"))
        XCTAssertEqual(Set(PTSL.commands.map(\.id)).count, PTSL.commands.count, "no command number twice")
        let body = PTSL.body(.object(["trackNames": .string("Vox"), "selectionMode": .string("Remove"), "paginationRequest": .object(["limit": .number(5)])]))
        XCTAssertEqual(PTSL.json(body), #"{"pagination_request":{"limit":5},"selection_mode":"SM_Subtract","track_names":["Vox"]}"#)
        XCTAssertEqual(PTSL.json(PTSL.body(.object(["playbackMode": .string("PM_Loop")]))), #"{"playback_mode":"PM_Loop"}"#)
        XCTAssertEqual(PTSLNames.snake("trackIDs"), "track_ids")
        XCTAssertEqual(PTSLNames.snake("in_time"), "in_time")
        XCTAssertEqual(PTSLNames.camel("parent_folder_name"), "parentFolderName")
    }

    func testEveryCommandHasANameAndNumber() {
        XCTAssertEqual(PTSL.command("getSessionPath")?.id, 43)
        XCTAssertEqual(PTSL.command("ExportClipsAsFiles")?.id, 10)
        XCTAssertEqual(PTSL.command("CId_RenameTargetTrack")?.name, "RenameTargetTrack")
        XCTAssertEqual(PTSL.command("43")?.name, "GetSessionPath", "a number names its command")
        XCTAssertEqual(PTSL.command("createSession")?.id, 0)
        XCTAssertEqual(PTSL.command("SelectTracksByName")?.summary.isEmpty, false, "the starter table keeps its summaries")
        XCTAssertNil(PTSL.command("MakeCoffee"))
        XCTAssertEqual(PTSL.body(.object(["duplicateNames": .string("AutoRenaming"), "clipIDs": .string("1")])),
                       .object(["duplicate_names": .string("AutoRenaming"), "clip_ids": .array([.string("1")])]), "duplicate_names isn't a list")
        XCTAssertEqual(Set(PTSL.commandIDs.values).count, PTSL.commandIDs.count, "one name per number")
        for c in PTSL.commands { XCTAssertEqual(PTSL.commandIDs[c.name], c.id, c.name) }
        XCTAssertNil(PTSL.soundFlowCallProblem("invalidate"))
        XCTAssertNil(PTSL.soundFlowCallProblem("getSessionSampleRate"))
        XCTAssertNil(PTSL.soundFlowCallProblem("memoryLocations"))
        XCTAssertNotNil(PTSL.soundFlowCallProblem("makeCoffee"))
    }

    func testSessionInfoInPlainWords() {
        let info = PTSL.sessionInfo([
            "GetSessionName": .object(["session_name": .string("Song 1")]),
            "GetSessionPath": .object(["session_path": .object(["path": .string("/Users/me/Sessions/Song 1/Song 1.ptx")])]),
            "GetSessionSampleRate": .object(["sample_rate": .string("SR_48000")]),
            "GetSessionBitDepth": .object(["current_setting": .string("Bit24")]),
            "GetSessionTimeCodeRate": .object(["current_setting": .string("STCR_Fps2997Drop")]),
        ])
        XCTAssertEqual(info["folder"]?.stringValue, "/Users/me/Sessions/Song 1")
        XCTAssertEqual(info["sampleRate"], .number(48000))
        XCTAssertEqual(info["bitDepth"]?.stringValue, "24-bit")
        XCTAssertEqual(info["timecode"]?.stringValue, "29.97 drop")
        XCTAssertEqual(info["summary"]?.stringValue, "48 kHz · 24-bit · 29.97 fps drop")
        let other = PTSL.sessionInfo([
            "GetSessionName": .object(["session_name": .string("Mix")]),
            "GetSessionSampleRate": .object(["sample_rate": .number(44100)]),
            "GetSessionBitDepth": .object(["current_setting": .string("BDepth_32Float")]),
            "GetSessionTimeCodeRate": .object(["current_setting": .string("STCR_Fps25")]),
        ])
        XCTAssertEqual(other["summary"]?.stringValue, "44.1 kHz · 32-bit float · 25 fps")
        XCTAssertNil(other["folder"], "no path, no folder")
        XCTAssertEqual(PTSL.folder(ofSessionPath: "Macintosh HD:Sessions:Mix:Mix.ptx"), "Macintosh HD:Sessions:Mix")
        XCTAssertEqual(PTSL.filter([.object(["name": .string("A"), "hidden": .bool(true)]), .object(["name": .string("B"), "hidden": .bool(false)])], only: "Hidden").count, 1)
    }

    func testCheckMyDAWRow() {
        let ok = PTSL.check(session: .object(["name": .string("Mix v12"), "summary": .string("48 kHz · 24-bit")]), trackCount: 48, error: nil)
        XCTAssertEqual(ok.status, .answering)
        XCTAssertTrue(ok.text.hasPrefix("Session Mix v12: 48 kHz · 24-bit, 48 tracks."), ok.text)
        XCTAssertEqual(PTSL.check(session: nil, trackCount: nil, error: "Open a session in Pro Tools first.").status, .noSession)
        let down = PTSL.check(session: nil, trackCount: nil, error: "Pro Tools isn't answering on its scripting port. Open Pro Tools 2023.3 or later, with a session.")
        XCTAssertEqual(down.status, .notAnswering, "a message that mentions a session but says it isn't answering")
    }

    func testTrackStatesProToolsDoesNotGiveAreLeftOut() throws {
        let t = PTSL.tracks(try JSONValue.decode(#"""
        {"track_list":[{"name":"Drums","type":"TT_RoutingFolder","track_attributes":{"is_open":true,"is_hidden":"None","is_inactive":"TAState_SetExplicitly","is_selected":"TAState_SetExplicitly"}},
        {"name":"Vox","type":"TT_Audio","track_attributes":{"is_hidden":"Something new"}}]}
        """#)).map { $0.objectValue ?? [:] }
        XCTAssertEqual(t[0]["isOpen"], .bool(true))
        XCTAssertEqual(t[0]["isHidden"], .bool(false))
        XCTAssertEqual(t[0]["isInactive"], .bool(true))
        XCTAssertEqual(t[0]["selectedState"], .string("SetExplicitly"))
        XCTAssertEqual(t[1]["hidden"], .bool(false))
        for k in ["isHidden", "isInactive", "isOpen", "selectedState"] { XCTAssertNil(t[1][k], k) }
    }

    func testTrackListBecomesTrackRecords() throws {
        let answer = try JSONValue.decode(#"""
        {"track_list":[
          {"name":"Vox","type":"TT_Audio","id":"a1","index":1,"track_attributes":{"is_selected":"SetExplicitly","is_muted":"None","is_soloed":"None"}},
          {"name":"Drums VCA","type":"TT_Vca","id":"v1","index":2,"track_attributes":{"is_selected":"None","is_muted":"SetImplicitly","is_soloed":"SetExplicitly"}}
        ]}
        """#)
        let tracks = PTSL.tracks(answer)
        XCTAssertEqual(tracks.map { $0.objectValue?["type"]?.stringValue }, ["Audio", "Vca"])
        XCTAssertEqual(tracks[1].objectValue?["muted"], .bool(false), "muted only through a VCA isn't its own mute")
        XCTAssertEqual(tracks[1].objectValue?["soloed"], .bool(true))
        XCTAssertEqual(PTSL.filter(tracks, only: "Selected").count, 1)
        XCTAssertEqual(PTSL.filter(tracks, only: "VCA").first?.objectValue?["name"], .string("Drums VCA"))
        XCTAssertEqual(PTSL.tracks(try JSONValue.decode(#"{"track_list":{}}"#)), [], "an empty session answers {}")
        XCTAssertEqual(PTSL.trackNames(.string(" Vox , Gtr ,")), ["Vox", "Gtr"])
        XCTAssertEqual(PTSL.trackState("solo")?.command, "SetTrackSoloState")
    }

    func testCheckState() throws {
        let answer = try JSONValue.decode(#"""
        {"track_list":[
          {"name":"Vox","track_attributes":{"is_muted":"SetExplicitly","is_soloed":"None","is_record_enabled":true}},
          {"name":"Gtr","track_attributes":{"is_muted":"None","is_soloed":"SetImplicitly","is_record_enabled":false}},
          {"name":"Odd","track_attributes":{"is_muted":"Sometimes"}}
        ]}
        """#)
        let mute = PTSL.trackState("Mute")!, solo = PTSL.trackState("Solo")!, arm = PTSL.trackState("Record arm")!
        XCTAssertEqual(PTSL.checkState(answer, tracks: ["Vox"], state: mute, on: true), .done)
        XCTAssertEqual(PTSL.checkState(answer, tracks: ["Vox", "Gtr"], state: mute, on: true), .unchanged(["Gtr"]))
        XCTAssertEqual(PTSL.checkState(answer, tracks: ["Vox"], state: mute, on: false), .unchanged(["Vox"]))
        XCTAssertEqual(PTSL.checkState(answer, tracks: ["Gtr"], state: arm, on: true), .unchanged(["Gtr"]))
        XCTAssertEqual(PTSL.checkState(answer, tracks: ["Gtr"], state: solo, on: false), .done, "soloed only through its VCA")
        XCTAssertEqual(PTSL.checkState(answer, tracks: ["Odd", "Gone"], state: mute, on: true), .unknown(["Odd", "Gone"]))
        XCTAssertEqual(PTSL.checkState(try JSONValue.decode(#"{"track_list":{}}"#), tracks: ["Vox"], state: mute, on: true), .unknown(["Vox"]))
    }
}
