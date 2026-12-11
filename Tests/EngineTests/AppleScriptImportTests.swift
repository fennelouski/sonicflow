import XCTest
@testable import Engine

final class AppleScriptImportTests: XCTestCase {
    func testConvertsSystemEventsScript() {
        let script = """
        tell application "Pro Tools" to activate
        delay 0.5
        tell application "System Events"
            tell process "Pro Tools"
                click menu item "New..." of menu "Track" of menu bar item "Track" of menu bar 1
                repeat until exists window "New Tracks"
                    delay 0.1
                end repeat
                click pop up button "Track Format" of window "New Tracks"
                click button "Create" of window "New Tracks"
                keystroke "Lead Vox"
                keystroke return
                keystroke "s" using {command down, shift down}
                key code 125 using command down
                set frontmost to true
            end tell
        end tell
        display notification "Done" with title "Tracks"
        """
        let r = AppleScriptImport.convert(script, name: "New vocal track")
        let actions = r.command.steps.map(\.action)
        XCTAssertEqual(actions, ["app.activate", "wait.time", "menu.click", "wait.window", "ui.click", "ui.click", "keys.type",
                                 "keys.press", "keys.press", "keys.press", "system.appleScript", "system.notify"])
        XCTAssertEqual(r.command.app, "com.avid.ProTools")
        let s = r.command.steps
        XCTAssertEqual(s[1]["ms"], 500)
        XCTAssertEqual(s[2]["path"], ["Track", "New..."])
        XCTAssertEqual(s[2]["app"], "com.avid.ProTools")
        XCTAssertEqual(s[3]["title"], "New Tracks")
        XCTAssertEqual(s[4].target?.role, "popUpButton")
        XCTAssertEqual(s[5].target?.label, "Create")
        XCTAssertEqual(s[5].target?.window, "New Tracks")
        XCTAssertEqual(s[6]["text"], "Lead Vox")
        XCTAssertEqual(s[7]["key"], "return")
        XCTAssertEqual(s[8]["key"], "shift+cmd+s")
        XCTAssertEqual(s[9]["key"], "cmd+down")
        // The unknown line keeps its tell blocks, so it still runs in the right place.
        XCTAssertEqual(s[10]["source"]?.stringValue, """
        tell application "System Events"
            tell process "Pro Tools"
                set frontmost to true
            end tell
        end tell
        """)
        XCTAssertEqual(r.converted, 11)
        XCTAssertEqual(r.kept, 1)
        XCTAssertEqual(KeyChord(parsing: s[8]["key"]!.stringValue!), KeyChord("s", [.cmd, .shift]))
    }

    func testSubmenusAndBlocks() {
        let script = """
        tell application "System Events" to tell process "Logic Pro"
        end tell
        tell application "System Events"
            tell process "Logic Pro"
                click menu item "Mono" of menu "New Track" of menu item "New Track" of menu "Track" of menu bar item "Track" of menu bar 1
                if exists window "Mixer" then
                    click button "Close" of window "Mixer"
                end if
            end tell
        end tell
        do shell script "say \\"done\\""
        """
        let r = AppleScriptImport.convert(script, name: "x")
        let menu = r.command.steps.first { $0.action == "menu.click" }
        XCTAssertEqual(menu?["path"], ["Track", "New Track", "Mono"])
        XCTAssertEqual(menu?["app"], "com.apple.logic10")
        XCTAssertTrue(r.command.steps.contains { $0.action == "system.appleScript" && ($0["source"]?.stringValue ?? "").contains("if exists window \"Mixer\" then") })
        XCTAssertEqual(r.command.steps.last?["command"], "say \"done\"")
    }
}
