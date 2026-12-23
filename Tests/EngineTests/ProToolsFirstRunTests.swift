import XCTest
@testable import Engine

final class ProToolsFirstRunTests: XCTestCase {
    private func track(_ name: String, _ type: String = "TT_Audio", _ attributes: [String: JSONValue] = [:]) -> JSONValue {
        .object(["name": .string(name), "type": .string(type), "track_attributes": .object(attributes)])
    }

    /// A stand-in Pro Tools with these tracks.
    private func answering(_ tracks: [JSONValue], session: String = "Song 1") -> (String, JSONValue?) throws -> JSONValue {
        { command, _ in
            switch command {
            case "GetSessionName": return .object(["session_name": .string(session)])
            case "GetTrackList": return .object(["track_list": .array(tracks)])
            default: throw AutomationError.actionFailed("not in the stand-in")
            }
        }
    }

    func testOffersTracksYouWouldHear() throws {
        let on = JSONValue.string("SetExplicitly")
        let offer = try XCTUnwrap(ProToolsFirstRun.offer(send: answering([
            track("Click", "TT_Audio", ["is_muted": on]), track("Kick"), track("Drums VCA", "TT_Vca"), track("Vox", "TT_Aux"),
            track("Old take", "TT_Audio", ["is_hidden": on]), track("Bass", "TT_Audio", ["is_soloed": on]),
            track("Print", "TT_Master"), track("Dup"), track("Dup"),
        ])))
        XCTAssertEqual(offer.tracks, ["Kick", "Vox"])
        XCTAssertEqual(offer.suggested, "Kick")
        XCTAssertEqual(offer.headline, "Pro Tools answered: Song 1, 9 tracks", "every track counts, not only the ones offered")
    }

    func testStartsOnTheSelectedTrack() throws {
        let offer = try XCTUnwrap(ProToolsFirstRun.offer(send: answering([track("Kick"), track("Vox", "TT_Audio", ["is_selected": .string("SetExplicitly")])])))
        XCTAssertEqual(offer.suggested, "Vox")
    }

    func testNoOfferWithoutAnAnswerASessionOrATrack() {
        XCTAssertNil(ProToolsFirstRun.offer(send: { _, _ in throw AutomationError.actionFailed("isn't answering") }))
        XCTAssertNil(ProToolsFirstRun.offer(send: answering([])))
        XCTAssertNil(ProToolsFirstRun.offer(send: answering([track("Master 1", "TT_Master")])))
        XCTAssertEqual(ProToolsFirstRun.offer(send: answering([track("Vox")], session: ""))?.headline, "Pro Tools answered: your session, 1 track")
    }

    func testMakesACommandThatRunsAndReadsBack() throws {
        let c = ProToolsFirstRun.make(track: "Lead Vox")
        XCTAssertEqual(c.name, "Solo Lead Vox")
        XCTAssertEqual(c.app, ProToolsFirstRun.app)
        let step = try XCTUnwrap(c.steps.first)
        let spec = try XCTUnwrap(ActionCatalog.byName[step.action])
        for p in spec.params where p.required { XCTAssertNotNil(step.json[p.key], "needs \(p.key)") }
        XCTAssertEqual(ProToolsFirstRun.make(track: "Vox", name: " ").name, "Solo Vox")
        XCTAssertEqual(ProToolsFirstRun.make(track: "Vox", name: "My solo").name, "My solo")
        // A comma in a name must not turn one track into two, before or after saving.
        let comma = try CommandFile.parse(CommandFile.serialize(ProToolsFirstRun.make(track: "Gtr, left")), isScript: false)
        XCTAssertEqual(PTSL.trackNames(comma.steps[0].json["tracks"]), ["Gtr, left"])
    }

    func testResultIsReadBackFromProTools() {
        let soloed = answering([track("Vox", "TT_Audio", ["is_soloed": .string("SetExplicitly")])])
        XCTAssertEqual(ProToolsFirstRun.result(track: "Vox", send: soloed), "Vox is soloed in Pro Tools. Run it again to take the solo off.")
        XCTAssertEqual(ProToolsFirstRun.result(track: "Vox", send: answering([track("Vox")])), "Vox is no longer soloed.")
        XCTAssertNil(ProToolsFirstRun.result(track: "Gone", send: soloed))
    }
}
