import XCTest
@testable import Engine

final class OSCFeedbackTests: XCTestCase {
    let rules = [
        OSCFeedback.Rule(address: "/live/song/get/is_playing", key: "live.playing", label: "Live is playing"),
        OSCFeedback.Rule(address: "/live/track/get/volume", key: "live.track.$1.volume"),
        OSCFeedback.Rule(address: "/live/track/get/*_state", key: "live.track.$1.state"),
        OSCFeedback.Rule(address: "/live/startup", key: "live.connected"),
    ]

    func testRepliesBecomeStateKeys() {
        func states(_ m: OSCMessage) -> [String: JSONValue] {
            Dictionary(OSCFeedback.states(for: m, rules: rules).map { ($0.key, $0.value) }) { a, _ in a }
        }
        XCTAssertEqual(states(OSCMessage("/live/song/get/is_playing", [.bool(true)])), ["live.playing": .bool(true)])
        XCTAssertEqual(states(OSCMessage("/live/track/get/volume", [.int(2), .float(0.85)])), ["live.track.2.volume": .number(0.85)],
                       "the track index names the key, the last argument is the value, and float32 noise is rounded off")
        XCTAssertEqual(states(OSCMessage("/live/track/get/arm_state", [.int(0), .int(1)])), ["live.track.0.state": .number(1)])
        XCTAssertEqual(states(OSCMessage("/live/startup")), ["live.connected": .bool(true)], "no arguments: true")
        XCTAssertTrue(states(OSCMessage("/live/track/get/volume")).isEmpty, "a key that names a missing argument sets nothing")
        XCTAssertTrue(states(OSCMessage("/live/song/get/tempo", [.float(120)])).isEmpty)
    }

    func testListRulesKeepEveryArgument() {
        let r = [OSCFeedback.Rule(address: "/live/song/get/track_names", key: "live.trackNames", list: true)]
        let m = OSCMessage("/live/song/get/track_names", [.string("Drums"), .string("Bass"), .string("Vox")])
        XCTAssertEqual(OSCFeedback.states(for: m, rules: r).first?.value, .array(["Drums", "Bass", "Vox"]))
        XCTAssertEqual(OSCFeedback.states(for: OSCMessage("/live/song/get/track_names"), rules: r).first?.value, .array([]),
                       "no tracks is an empty list, not true")
    }

    func testFieldRulesGroupArgumentsIntoItems() {
        let r = [OSCFeedback.Rule(address: "/live/song/get/cue_points", key: "live.cuePoints", fields: ["name", "time"])]
        let m = OSCMessage("/live/song/get/cue_points", [.string("Verse"), .float(16), .string("Chorus"), .float(48.5), .string("Half")])
        XCTAssertEqual(OSCFeedback.states(for: m, rules: r).first?.value,
                       .array([.object(["name": "Verse", "time": .number(16)]), .object(["name": "Chorus", "time": .number(48.5)])]),
                       "pairs, with the unpaired last argument left out")
        XCTAssertEqual(OSCFeedback.states(for: OSCMessage("/live/song/get/cue_points"), rules: r).first?.value, .array([]))
        let list = DeckList(stateKey: "live.cuePoints", commandID: "jump", inputs: ["cue": "{{itemIndex0}}"])
        let items = list.items(in: ["live.cuePoints": OSCFeedback.states(for: m, rules: r)[0].value])
        XCTAssertEqual(items.map(\.title), ["Verse", "Chorus"])
        XCTAssertEqual(items[1].inputs["cue"], .number(1))
    }

    func testDoubleDigitArguments() {
        let r = [OSCFeedback.Rule(address: "/x", key: "x.$1.$12")]
        let args: [OSCMessage.Argument] = (1...13).map { .int(Int32($0)) }
        XCTAssertEqual(OSCFeedback.states(for: OSCMessage("/x", args), rules: r).first?.key, "x.1.12")
    }

    func testProblems() {
        XCTAssertTrue(OSCFeedback.problems(OSCFeedback(port: 11001, rules: rules)).isEmpty)
        let bad = OSCFeedback.problems(OSCFeedback(port: 80, rules: [.init(address: "live/x", key: "has space")]))
        XCTAssertEqual(bad.count, 3, "\(bad)")
        XCTAssertEqual(OSCFeedback.problems(OSCFeedback(port: 11001, rules: [])), ["oscFeedback has no rules."])
    }

    func testArgumentTypes() {
        XCTAssertEqual(OSCMessage.arguments(from: [0, 1]), [.int(0), .int(1)], "whole numbers are ints unless typed")
        XCTAssertEqual(OSCMessage.arguments(from: [0, 1], types: "if"), [.int(0), .float(1)])
        XCTAssertEqual(OSCMessage.arguments(from: [2, "0.5"], types: "if"), [.int(2), .float(0.5)], "rendered text becomes a number")
        XCTAssertEqual(OSCMessage.arguments(from: ["7", 1], types: "s-"), [.string("7"), .int(1)])
        XCTAssertEqual(OSCMessage.arguments(from: [1, "off"], types: "TT"), [.bool(true), .bool(false)])
        XCTAssertEqual(OSCMessage.arguments(from: ["x"], types: "f"), [], "text that isn't a number is left out")
    }
}
