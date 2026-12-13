# Migration guide

Moving from another automation tool takes three steps: bring over your scripts, rebuild your decks, and set up your triggers.

## SoundFlow scripts

Paste a SoundFlow script into **Library > New > Paste SoundFlow script…**, open its `.js` file in SonicFlow, or run `sonicflow-cli import-soundflow script.js`. Common `sf.ui`, `sf.keyboard`, `sf.wait` and `sf.interaction` calls run as they are, and the import lists any line that won't run yet. See [SoundFlow scripts](soundflow-scripts.md).

## AppleScripts

Open an AppleScript in SonicFlow (drag it onto the app, or **Library > Import AppleScript**), or run:

```
sonicflow-cli import-applescript "New vocal track.applescript"
```

Common System Events lines become native steps, which are faster, show up in the run log and can be dry-run:

| AppleScript | Becomes |
|---|---|
| `tell application "Pro Tools" to activate` | `app.activate` |
| `click menu item "New..." of menu "Track" of menu bar 1` | `menu.click` with path `Track > New...` |
| `click button "Create" of window "New Tracks"` | `ui.click` on that button |
| `keystroke "n" using {command down, shift down}` | `keys.press` `cmd+shift+n` |
| `keystroke "Lead Vox"` | `keys.type` |
| `key code 36` | `keys.press` `return` |
| `delay 0.5` | `wait.time` 500 ms |
| `repeat until exists window "New Tracks"` | `wait.window` |
| `display notification`, `do shell script`, `set the clipboard to`, `open location` | the matching system step |

Anything else (`if`, `repeat`, `try`, handlers, lines that read values) is kept whole as an AppleScript step inside the same `tell` blocks, so nothing is lost. The import tells you how many lines it converted and how many it kept. Compiled `.scpt` files are decompiled first.

After importing, **Dry run** the command: it checks that every menu item and button can be found without clicking anything. Steps that need a dialog an earlier step would open show **Not checked**; run the command once for real to check those.

## Decks

Rebuild each deck on the **Decks** screen. Pick the grid size that matches your Stream Deck, then drag commands onto keys. The Pro Tools starter pack has tracking, editing, mixing and delivery decks you can start from and change.

Close the Elgato Stream Deck app before using a Stream Deck with SonicFlow: only one app can drive it at a time.

## Triggers

On **Triggers**, press **Learn** and press the shortcut or MIDI pad you used before. The screen warns when a shortcut clashes with macOS or your DAW.

## Shared libraries

If your studio shared scripts in a folder, make that folder a team library (**Team > Create a team library > Shared folder**) and invite everyone. Team members get every command and deck, and their own changes stay personal until they propose them.
