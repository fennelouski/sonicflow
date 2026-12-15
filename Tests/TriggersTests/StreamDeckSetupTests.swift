import XCTest
@testable import Triggers

final class StreamDeckSetupTests: XCTestCase {
    func testNamesUseYourNameThenModelNumberedWhenShared() {
        let devices = [(id: "A1", model: "Stream Deck MK.2"), (id: "B2", model: "Stream Deck MK.2"), (id: "C3", model: "Stream Deck XL"), (id: "D4", model: "Stream Deck MK.2")]
        let n = StreamDeckSetup.names(for: devices, custom: ["B2": " Producer desk ", "C3": "  "])
        XCTAssertEqual(n["A1"], "Stream Deck MK.2 1")
        XCTAssertEqual(n["B2"], "Producer desk")
        XCTAssertEqual(n["C3"], "Stream Deck XL", "a blank name falls back to the model")
        XCTAssertEqual(n["D4"], "Stream Deck MK.2 2")
        XCTAssertEqual(StreamDeckSetup.names(for: [(id: "A1", model: "Stream Deck +")], custom: [:])["A1"], "Stream Deck +")
    }

    func testBrightnessDefaultsAndClamps() {
        XCTAssertEqual(StreamDeckSetup.brightness(nil), 70)
        XCTAssertEqual(StreamDeckSetup.brightness(3), 10)
        XCTAssertEqual(StreamDeckSetup.brightness(250), 100)
        XCTAssertEqual(StreamDeckSetup.identifySteps(restoring: 40), [100, 10, 100, 10, 100, 10, 40])
    }

    func testShowDeckPicksDevicesByName() throws {
        let names = ["A1": "Left XL", "B2": "Stream Deck +"]
        XCTAssertEqual(try StreamDeckSetup.devices(named: nil, in: names), ["A1", "B2"])
        XCTAssertEqual(try StreamDeckSetup.devices(named: " ", in: names), ["A1", "B2"])
        XCTAssertEqual(try StreamDeckSetup.devices(named: "All", in: names), ["A1", "B2"])
        XCTAssertEqual(try StreamDeckSetup.devices(named: "left xl", in: names), ["A1"])
        XCTAssertThrowsError(try StreamDeckSetup.devices(named: "Right", in: names)) { e in
            XCTAssertEqual("\(e)", "No Stream Deck called \"Right\" is connected. Connected: Left XL, Stream Deck +.")
        }
    }

    func testHolders() {
        let running: [(bundleID: String?, name: String?)] = [
            ("com.apple.finder", "Finder"), ("com.elgato.StreamDeck", "Stream Deck"), ("com.example.SonicFlow", "SonicFlow"),
            (nil, "SoundFlow"), ("org.soundflow.SoundFlowAgent", "SoundFlow Agent"), ("com.elgato.StreamDeck", "Stream Deck")]
        XCTAssertEqual(StreamDeckSetup.holders(running: running).map(\.name), ["Elgato's Stream Deck app", "SoundFlow"])
        XCTAssertEqual(StreamDeckSetup.holders(running: [("com.avid.ProTools", "Pro Tools")]), [])
        XCTAssertTrue(StreamDeckSetup.isHolder("SoundFlow", bundleID: "org.soundflow.x", appName: nil))
        XCTAssertFalse(StreamDeckSetup.isHolder("SoundFlow", bundleID: "com.example.SonicFlow", appName: "SonicFlow"))
    }
}
