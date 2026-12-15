import Foundation

/// Short scripts to start from, under New > Start from, so a new script isn't a blank page. Each runs as it is,
/// and each says in comments what to change. `APP_ID` becomes the bundle ID of the user's first DAW.
public struct ScriptTemplate: Identifiable, Sendable {
    public var id: String
    public var title: String
    public var summary: String
    public var inputs: [CommandInput]
    let source: String

    public init(id: String, title: String, summary: String, inputs: [CommandInput] = [], source: String) {
        self.id = id; self.title = title; self.summary = summary; self.inputs = inputs; self.source = source
    }

    public static let defaultApp = "com.avid.ProTools"

    /// The script, for `app` (a bundle ID), or for Pro Tools when none is given.
    public func source(app: String?) -> String { source.replacingOccurrences(of: "APP_ID", with: app ?? Self.defaultApp) }

    /// A new script command from this template, named after it.
    public func make(app: String?) -> Command {
        var c = Command(name: title, app: app, kind: .script(source: source(app: app)))
        c.inputs = inputs
        return c
    }

    public static let all: [ScriptTemplate] = [
        ScriptTemplate(id: "first", title: "A first script", summary: "Bring the app forward, choose a menu item and say so. Every call waits for the one before and shows in the run log.", source: #"""
// A first script. Each line waits for the one before, and the run log shows every call.
// Change the menu path to any item in the app's menus: app(...).menu("Menu", "Item").
const daw = app("APP_ID");
await daw.activate();
await daw.menu("File", "Save").click();
await notify("Saved", "SonicFlow");
"""#),
        ScriptTemplate(id: "ask-type", title: "Ask, then type the answer", summary: "Ask for a name when the script runs, then type it into the app, such as a marker or track name.", source: #"""
// Asks a question, then types the answer into whatever has focus in the app.
const name = await prompt("Marker name?", "Verse");
if (name.trim() === "") {
  log.warn("No name given, so nothing was typed.");
} else {
  await app("APP_ID").activate();
  await keys.type(name);
  await keys.press("return");
}
"""#),
        ScriptTemplate(id: "choose-run", title: "Choose, then run a command", summary: "Offer a few choices, on screen or on a Stream Deck's keys, then run another command with the one picked.", source: #"""
// Offers choices, then runs another command with the one picked as its input.
// Pass { onStreamDeck: true } as a third argument to show the choices on a Stream Deck's keys.
const choice = await choose("Which setup?", ["Tracking", "Overdubs", "Mixing"]);
log.info(`Chose ${choice}`);
// Put a command's ID here, and the input it takes, to run it with the choice:
// await run("your-command-id", { setup: choice });
"""#),
        ScriptTemplate(id: "wait-window", title: "Open a window and press its button", summary: "Choose a menu item, wait for the window it opens, set a control and press a button, and say clearly if the window never opens.", source: #"""
// Opens a window from a menu, waits for it, then presses its button.
// Change the menu path, the window title and the button to the ones your app uses.
const daw = app("APP_ID");
await daw.activate();
await daw.menu("File", "Save As...").click();
try {
  const sheet = await daw.window("Save As").wait({ timeoutMs: 3000 });
  await sheet.button("Cancel").click();
} catch (e) {
  log.warn(`The window didn't open, so nothing was pressed: ${e}`);
}
"""#),
        ScriptTemplate(id: "deck-list", title: "Keep a list for a deck's keys", summary: "Save a list of names in live state, so a deck set to fill its keys from that list shows a key for each.", source: #"""
// Saves a list in live state. A deck set to "Fill from a list" with the key my.markers shows a key per name,
// and every Stream Deck and phone follows the list when it changes.
const text = await prompt("Names, separated by commas", "Intro, Verse, Chorus, Bridge");
const names = text.split(",").map((s) => s.trim()).filter((s) => s !== "");
await state.set("my.markers", names);
log.info(`${names.length} names saved in my.markers`);
"""#),
        ScriptTemplate(id: "counter", title: "Count up and show it on a key", summary: "Add 1 to a number kept in live state each time it runs, such as a take count, and show it with {{take.number}} on a key.", source: #"""
// Adds 1 to a number kept in live state. A key or label with {{take.number}} shows it.
const now = Number(await action("state.get", { key: "take.number", default: 0 })) || 0;
await state.set("take.number", now + 1);
await notify(`Take ${now + 1}`, "SonicFlow");
"""#),
        ScriptTemplate(id: "rename-files", title: "Rename every file in a folder", summary: "Put the song name in front of each WAV file in a folder, skipping files that already have it.",
                       inputs: [CommandInput(key: "song", type: .text, prompt: "Song name", defaultValue: "Song")], source: #"""
// Puts the song name in front of each WAV file in a folder. Files that already start with it are skipped.
const folder = await prompt("Folder", "~/Music/Bounces");
const wavs = await files.list(folder, "*.wav");
let renamed = 0;
for (const path of wavs) {
  const name = path.split("/").pop();
  if (name.startsWith(`${input.song} `)) continue;
  await files.rename(path, `${input.song} ${name}`);
  renamed += 1;
}
log.info(`Renamed ${renamed} of ${wavs.length} files`);
"""#),
        ScriptTemplate(id: "each-clip", title: "Do something to each selected clip", summary: "Step through the clips in a Pro Tools selection one at a time, select each, run a step on it, then put the selection back.", source: #"""
// Steps through the clips in the Pro Tools selection. Each clip is selected in turn, so a menu item or
// another command acts on that clip alone. The selection and the counter mode are put back at the end.
await app("com.avid.ProTools").activate();
const count = await proTools.forEachSelectedClip(async (clip) => {
  log.info(`Clip ${clip.index + 1}: ${clip.start} to ${clip.end}`);
  // Put the step for each clip here, such as a menu item or another command:
  // await app("com.avid.ProTools").menu("Clip", "Normalize...").click();
});
log.info(`${count} clips`);
"""#),
    ]
}
