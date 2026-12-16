# Migration guide

Moving from another automation tool takes three steps: bring over your scripts, rebuild your decks, and set up your triggers.

## Where did it go?

The SoundFlow features a Pro Tools engineer uses every day, and where to find the same job in SonicFlow. None of it has been tried in a real Pro Tools yet.

| In SoundFlow | In SonicFlow |
|---|---|
| Command search | The command palette: Control-Option-Space in any app (change it in Settings > Shortcuts), or the menu bar icon |
| Bouncing commands | **Print mix** and **Print stems** fill in Bounce Mix; **Print mix (SDK)** prints through Pro Tools' scripting interface with no window |
| The macro editor | The macro editor, with Dry run to check every step first |
| Scripts | Scripts, pasted as they are; the import lists any line that won't run |
| My Presets | Presets on a command's **Inputs** tab; each can have its own key or trigger |
| Learning panels | **Get started** on the Help screen, and **Help > Editor Tour** |
| Stream Deck setup | **Devices**, after quitting Elgato's Stream Deck app |
| Surfaces on a phone or tablet | **Surfaces**, opened in the phone's browser with nothing to install |
| Triggers | **Triggers**; **Learn** picks up the key or pad you press |
| Store packages | **Packs**, and the pack index; store packages don't come across |
| Need help | **Copy for help** in the script editor, and **Copy report** on a failed run |
| Session Assistant | Not built in. An AI coding agent you already use can write commands through `sonicflow-cli mcp` ([Write commands with an AI coding agent](ai-agents.md)) |

## SoundFlow scripts

If SoundFlow is installed, or you chose **Bring my SoundFlow scripts** in setup, **Get started** on the Help screen begins with three steps for switching, each ticked as you do it: **Bring your SoundFlow scripts** (Paste scripts opens the import), **Give them your old shortcuts** (it counts the imported commands still without one), and **Hand over the Stream Deck** (done once SoundFlow is closed).

Paste a SoundFlow script into **Library > New > Paste SoundFlow script…**, open its `.js` file in SonicFlow, or run `sonicflow-cli import-soundflow script.js`. Common `sf.ui`, `sf.keyboard`, `sf.wait` and `sf.interaction` calls are built to run unchanged, and the import lists any line that won't run yet. See [SoundFlow scripts](soundflow-scripts.md).

### Macros built in SoundFlow's editor

SonicFlow reads scripts, not SoundFlow's own macro files. For a macro you built from actions in SoundFlow, open it there and choose **Convert to Script**, then copy the script into SonicFlow as above.

### Commands that run other commands

`sf.soundflow.runCommand` names a command by its SoundFlow ID, which means nothing in SonicFlow. The import lists each of these lines; after saving, change the ID to the SonicFlow command it should run.

### Templates and presets

A SoundFlow template with presets becomes a SonicFlow command with **inputs** and **presets**: each template property becomes an input, and each preset fills in some of them. Build the command once, then add a preset per variation on its **Inputs** tab. See [Command format](command-format.md).

### What doesn't come across

- Decks, Stream Deck layouts and surfaces: rebuild them (see below).
- Shortcuts and MIDI triggers: learn them again on **Triggers**.
- Store packages: SonicFlow can't install SoundFlow's store packages. Look for a SonicFlow pack, or bring across scripts you wrote yourself.
- The calls listed under [Not yet](soundflow-scripts.md#not-yet). Calls to Avid's Pro Tools scripting SDK (`sf.app.proTools`) run as they are: see [Pro Tools' scripting interface](pro-tools-sdk.md).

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

Close the Elgato Stream Deck app before using a Stream Deck with SonicFlow: only one app can drive it at a time. SoundFlow drives Stream Decks directly on its paid plans and trial (not on SoundFlow Free, which comes with Pro Tools 2025.10 and later), so quit SoundFlow if it is using your Stream Decks; SonicFlow says when it's open. You can keep SoundFlow installed; give each app its own shortcuts so a key doesn't run both.

## Triggers

On **Triggers**, press **Learn** and press the shortcut or MIDI pad you used before. The screen warns when a shortcut clashes with macOS or your DAW.

## Shared libraries

If your studio shared scripts in a folder, make that folder a team library (**Team > Create a team library > Shared folder**) and invite everyone. Team members get every command and deck, and their own changes stay personal until they propose them.
