# Round 16 research: Stream Deck Modules, buffer size, plug-in menus, SoundFlow pass

Written 14 December 2026, about 20:00 UTC. Nothing in `/home/user/sonicflow` was changed. Every claim is marked **[read: URL]**, **[read: repo]** (SonicFlow source) or **[inferred]**. SonicFlow is free for everyone, forever: nothing here proposes a tier, plan or trial.

**Repo state** [read: repo, `git log`, `git status`]: round 16 has already started.
- `0cbdb23`: Save as next version reads the name back and types it if it didn't take.
- `0e9d935`: `@dialog` targets and Save sheets; Pro Tools 1.10.0 with Select unused clips and Clear clip gain.
- Uncommitted: Playback Engine as a confirm-only first command, in `Engine/FirstCommand.swift:21,32`.

So round 15's items 1 and 3, and half of item 7, are mostly done. The window-configuration fallback through Window > Configurations isn't done yet (`make-starter-packs.py:280` only presses keypad keys).

---

## 1. Stream Deck Modules (python-elgato-streamdeck, checked against Elgato's own HID docs)

**Where the IDs come from.** All of these are from `src/StreamDeck/ProductIDs.py` [read: https://raw.githubusercontent.com/abcminiuser/python-elgato-streamdeck/master/src/StreamDeck/ProductIDs.py]:
```
USB_PID_STREAMDECK_MINI_DISCORD = 0x00B3
USB_PID_STREAMDECK_MINI_MK2_MODULE = 0x00B8
USB_PID_STREAMDECK_MK2_MODULE = 0x00B9
USB_PID_STREAMDECK_MK2_SCISSOR = 0x00A5
USB_PID_STREAMDECK_MK2_V2 = 0x00B9
USB_PID_STREAMDECK_XL_V2_MODULE = 0x00BA
```
The other new IDs in that file are `NEO = 0x009A`, `STUDIO = 0x00AA` and `PLUS_XL = 0x00C6`. Two constants share 0x00B9: `MK2_MODULE` and `MK2_V2`.

**Which class each ID gets.** `DeviceManager.enumerate()` maps them like this [read: …/src/StreamDeck/DeviceManager.py]:
- `(…MK2_SCISSOR, StreamDeckOriginalV2)`
- `(…MK2_MODULE, StreamDeckOriginalV2)`
- `(…MINI_DISCORD, StreamDeckMini)`
- `(…MINI_MK2_MODULE, StreamDeckMini)`
- `(…XL_V2_MODULE, StreamDeckXL)`

Every value that matters is a class constant, and nothing in the code checks the product ID except `StreamDeckMini.get_serial_number`, which reads 17 bytes only for the 0x0063 Mini and 32 bytes for the others [read: StreamDeckMini.py]. So a Module behaves exactly like its parent model [read]. SonicFlow takes the serial from the IOKit property (`Triggers/Mac/MacInputs.swift:234`), so that difference doesn't affect it [read: repo].

### Class constants (quoted)

**`StreamDeckOriginalV2`** (0x00A5, 0x00B9) [read: …/Devices/StreamDeckOriginalV2.py]
- `KEY_COUNT = 15`, `KEY_COLS = 5`, `KEY_ROWS = 3`.
- `KEY_PIXEL_WIDTH = 72`, `KEY_IMAGE_FORMAT = "JPEG"`, `KEY_FLIP = (True, True)`, `KEY_ROTATION = 0`.
- `IMAGE_REPORT_LENGTH = 1024`, `IMAGE_REPORT_HEADER_LENGTH = 8`.
- Image header: `0x02, 0x07, key, last, len&0xFF, len>>8, page&0xFF, page>>8`.
- Keys: `states = self.device.read(4 + self.KEY_COUNT)` … `states[4:]`.
- Reset is feature `[0x03, 0x02]`. Brightness is feature `[0x03, 0x08, percent]`, 32 bytes.

**`StreamDeckXL`** (0x00BA) [read: …/Devices/StreamDeckXL.py]
- `KEY_COUNT = 32`, `KEY_COLS = 8`, `KEY_ROWS = 4`.
- `KEY_PIXEL_WIDTH = 96`, `"JPEG"`, `KEY_FLIP = (True, True)`, `KEY_ROTATION = 0`.
- The same 8-byte `0x02, 0x07` header, keys from byte 4, and the same reset and brightness reports.

**`StreamDeckMini`** (0x00B8, 0x00B3) [read: …/Devices/StreamDeckMini.py]
- `KEY_COUNT = 6`, `KEY_COLS = 3`, `KEY_ROWS = 2`.
- `KEY_PIXEL_WIDTH = 80`, `KEY_IMAGE_FORMAT = "BMP"`, `KEY_FLIP = (False, True)`, `KEY_ROTATION = 90`.
- `IMAGE_REPORT_HEADER_LENGTH = 16`, and the header carries `page_number, 0, last, key + 1`.
- Keys: `read(1 + self.KEY_COUNT)` … `states[1:]`.
- Reset is feature `[0x0B, 0x63]`, 17 bytes. Brightness is `[0x05, 0x55, 0xAA, 0xD1, 0x01, percent]`, 17 bytes.

### Elgato's own HID docs agree

**15-key family** [read: https://docs.elgato.com/streamdeck/hid/module-15_32]
- Lists "Stream Deck 15-Key Module: 0x00B9", "Mk.2 (Scissor Keys): 0x00A5", and the 2019 and Mk.2 models.
- Key Image "72 × 72 px".
- "Rotate the image `180°` before upload (required for all models in this family)", and "Export in JPEG format".
- Update Key Image is report `0x02`, command `0x07`: key at +0x02, done flag at +0x03, size at +0x04, chunk index at +0x06, data at +0x08.
- "All models in this family share the same HID command set."

**32-key family** [read: https://docs.elgato.com/streamdeck/hid/stream-deck-xl]
- "Stream Deck Module 32 | 20GAT9902 | 0x0FD9 | 0x00BA".
- "Keys matrix | 8 × 4", "Key Image | 96 × 96 px", "Rotate the image `180°`", JPEG.

**6-key family** [read: https://docs.elgato.com/streamdeck/hid/module-6]
- "Stream Deck 6-Key Module | … | 0x00B8" and "Stream Deck Mini Discord | … | 0x00B3".
- "Keys matrix | 3 × 2", "Key Image | 80 × 80 px".
- "exported as **BMP format**", "Rotate the image `90° clockwise`".
- Input "+ 0x01 | UINT8[64] | First 6 bytes used".
- Brightness `0x05, 0x55, 0xAA, 0xD1, 0x01, value`; Show Logo `0x0B, 0x63`.

**Input reports for the v2 decks** [read: https://docs.elgato.com/streamdeck/hid/general]: "+ 0x04 | UINT8[] | Each byte has value `0x00` when depressed, or `0x01` when pressed".

### Against SonicFlow's table (`Triggers/StreamDeckProtocol.swift:25-40`) [read: repo]

SonicFlow's `rotate180: true` turns the JPEG by π (`MacInputs.swift:278`). That's the same as the library's `KEY_FLIP = (True, True)` and Elgato's "Rotate 180°" [inferred: a flip on both axes is a 180° turn].

v2 parsing reads keys from byte 4 (`StreamDeckProtocol.swift:157-158`), and v1 from byte 1 (`:139-141`). Images, brightness and reset already match for every row below. v1 models get no images yet (`supportsImages`), so the Mini rows don't need the BMP or 90° work to be recognised [read: repo].

**Rows to add, after the 0x00A5 row:**
```swift
// Elgato's 15-key Module: the MK.2 protocol (docs.elgato.com/streamdeck/hid/module-15_32). Not yet tried on one.
.init(name: "Stream Deck Module 15", productID: 0x00B9, rows: 3, columns: 5, imageSize: 72, generation: .v2, rotate180: true, dials: 0),
// The 32-key Module: the XL protocol (…/hid/stream-deck-xl).
.init(name: "Stream Deck Module 32", productID: 0x00BA, rows: 4, columns: 8, imageSize: 96, generation: .v2, rotate180: true, dials: 0),
// The 6-key Module and the Mini Discord edition: the Mini protocol (…/hid/module-6), keys read, no images yet.
.init(name: "Stream Deck Module 6", productID: 0x00B8, rows: 2, columns: 3, imageSize: 80, generation: .v1, rotate180: false, dials: 0),
.init(name: "Stream Deck Mini", productID: 0x00B3, rows: 2, columns: 3, imageSize: 80, generation: .v1, rotate180: false, dials: 0),
```
- **Names.** Elgato calls these the "15-Key Module", "Module 32" and "6-Key Module". Device triggers match by model name, such as `Stream Deck XL*` (`docs/user-guide.md:97`), so "Stream Deck Module 15" and the others keep `Stream Deck*` patterns working [inferred].
- **0x00B9 caveat.** The library's `MK2_V2` alias for 0x00B9 hints that some MK.2 units may report it too. If so, the name would read "Module 15" on an MK.2. That is harmless, because the protocol is identical [inferred].
- **Tests** (`Tests/TriggersTests/TriggersTests.swift`):
  - `model(productID: 0x00BA)!.keyCount == 32`, and it parses a key at byte 4;
  - 0x00B8 parses `[0x01, 0,1,0,0,0,0]` as key 1 down and `supportsImages == false`;
  - 0x00B9 has `imageSize == 72` and `rotate180`.
- **Site** (`Site/index.html:94,130`):
  - drop "not yet the Modules" from the table;
  - the FAQ becomes "Written for the original, MK.2 (including the scissor-key model), XL, Mini, the 6-, 15- and 32-key Modules, Stream Deck + and Pedal… There's no Neo, Studio or Stream Deck + XL support yet."
  - SoundFlow itself lists only the "5x3 Module", so SonicFlow would list more Modules than SoundFlow [read: round 15 report §2; inferred].
- **Don't add** Neo, Studio or + XL. Neo and + XL use other classes (touch keys, a screen, dials), and SoundFlow doesn't support them either [read: round 15 report].

---

## 2. Buffer size settings

### Pro Tools (verified, except the item list on current versions)
- **Menu and window.** Avid's 2025.10 guide says: "To set the Hardware Buffer Size: 1. Choose Setup > Playback Engine. 2. Choose the number of samples from the H/W Buffer Size pop-up menu. 3. Click OK." [read: https://resources.avid.com/SupportFiles/PT/Pro_Tools_Reference_Guide_2025.10.pdf, "To set the Hardware Buffer Size", p. 746]
  - The Settings section names "Hardware Buffer Size (H/W Buffer Size)" [read: same, p. 118].
  - The Atmos chapter heading is "Set the Hardware Buffer Size to 1,024 Samples (Recommended)" [read: same].
- **Scripts.** Working SoundFlow scripts use `menuPath: ["Setup","Playback Engine..."]` and `windows.whoseTitle.is("Playback Engine")`.
  - The buffer is the **second** pop-up: `popupButtons.allItems[1].popupMenuSelect({ menuPath: ["1024 Samples"] })`.
  - Staff read the current value with `popupButtons.allItems[1].value…`, and finish with `buttons.whoseTitle.is("OK")`.
  - Sources: [read: https://forum.soundflow.org/-10650, Aug 2023] and [read: https://forum.soundflow.org/-8999, Dec 2022; a Dec 2024 reply on Pro Tools 2024.10 shows the menu path still used].
- **Item format.** "1024 Samples" is from the 2023 script. The 2025.10 guide writes the values as "128, 256, 512, or 1024 samples" without showing the pop-up [read]. "64 Samples" is [inferred] from that format.
- **Engine changes.** Changing the *engine* pop-up raises a confirmation dialog; changing only the buffer doesn't [read: -10650].
- **HDX systems** add Hybrid Engine, voices and Hybrid I/O controls to the Settings section [read: guide p. 116-118]. So "second pop-up" may be wrong there [inferred].
- **Target for SonicFlow:**
  - window `Playback Engine`, a pop-up whose value ends in "Samples", else the second pop-up;
  - `ui.select` with `"64 Samples"` / `"1024 Samples"`, then `ui.click` OK.
  - `setValue` already returns early when the value already matches (`Actions/Mac/MacActions.swift:264`) [read: repo].

### Logic Pro 11 (control verified; menu spelling and items not)
- **Steps.** "Choose Logic Pro > Settings (or Preferences), then click Audio. Click Devices. Choose the buffer size from the I/O Buffer Size pop-up menu." [read: https://support.apple.com/105040, published 27 May 2026]
- **The control.** "I/O Buffer Size pop-up menu: Determines the size of a special memory location…" [read: https://support.apple.com/guide/logicpro/audio-devices-settings-lgcpbb81aca5/mac]
  - The same page has a second way in: a "Sample Rate / Buffer Size" control bar display "which you can click to choose a different setting from the pop-up menu" [read].
- **Menu path.** A 2021 Logic Pro X script used "Logic Pro X > Preferences > Audio…" with the single "…" character, and the pop-up "I/O Buffer Size: > 256" [read: https://forum.soundflow.org/-5189]. In Logic 11 that should be `["Logic Pro", "Settings", "Audio…"]` [inferred from Apple's rename]. Its tab is **Devices**.
- **Items.** The items are plain numbers ("256") per the 2021 post [read]. Whether a "Samples" suffix is part of the item title is unverified.
- **Logic 12/13** may have changed the Settings window [inferred, since 13.0 is a redesign].

### Ableton Live 12 (partly verified)
- **Opening it.** "To configure your audio settings in Live, open the Settings menu using the shortcut … Cmd , (Mac), then use the arrow keys to navigate to the Audio page. You can use Tab to move between the options on the Audio page." [read: https://www.ableton.com/en/live-manual/12/accessibility-and-keyboard-navigation/ §41.2]
- **Changing a value.** "When a command is focused in any of the Settings tabs, the up and down arrow keys can be used to … cycle through the available options." "Esc" closes Settings [read: same, §41.1.2].
- **The control's name.** "Buffer Size" on the Audio tab appears only in a third-party page: "Click the Audio tab… check your Buffer Size", "starting at 128 samples" (Berklee, updated January 2024) [read: https://online.berklee.edu/help/en_US/ableton-live/1971392-how-to-configure-audio-preferencessettings-for-recording-in-ableton-live].
  - Ableton's help articles (help.ableton.com 209072289) returned 403 to fetches. A search summary of them said "Preferences → Audio → Latency" and gave the values 128, 256, 512 and 1024, but it wasn't read first-hand.
- **Approach.** Live 12's Settings have screen-reader support, so a `Buffer Size` element is likely reachable through AX [inferred]. Plan: open Settings (Cmd+,), look for the `Buffer Size` control and select "1024 Samples". If it isn't found, stop with "Set Buffer Size on Live's Audio page" rather than tabbing blind, since the tab order depends on the driver [inferred].

---

## 3. Plug-in insert menus for `ui.popUpFind`

Round 13 (`docs/research/round13-plugins-live-osc.md` §1.1-1.3) covers the menu levels, the "search..." legacy item, Logic 11.1's search and Live's Cmd+F. New first-hand facts follow.

### Pro Tools 2025.10 (Avid guide [read: Reference Guide 2025.10, "Plugin Insert Search", p. 1448-1449])

**Search is built into the Insert selector:**
- "1. Click the insert selector … and do one of the following: Type the first character of the plugin name you want. / Click Search. / Press Tab."
- "2. Type a few letters… Only plugins whose names include those letters (highlighted yellow) now appear in the list (maximum of 20)."
- "3. … use the Up and Down arrow keys to select the plugin name. 4. Press Return (Mac)… to insert the selected plugin."
- Track Presets are searchable there too.

**So typing does filter**, and there are three ways in. Tab is the most reliable for a script, because the first letter also counts as search text [inferred].

**Layout.**
- "Use the Organize Plugin Menus By setting in the Display Preferences page… Flat List…, or by Category, Manufacturer, or Category and Manufacturer" (Setup > Preferences > Display) [read: p. 1446-1447].
- Category and Manufacturer gives "two levels of menus. The top menus display plugins by process category… The bottom menus display plugins by manufacturer".
- The categories are EQ, Dynamics, Pitch Shift, Reverb, Delay, Modulation, Harmonic, Noise Reduction, Dither, Sound Field, Instrument, Other and Effects. "Plugins can appear in more than one category." An empty category's folder is hidden [read: same].
- **New for the matcher:** the Default EQ and Default Dynamics settings place those plug-ins "at the top of the Insert selector pop-up menu" [read: p. 1449, and the Mixing preferences, p. 155-156]. So the first level isn't only `plugin` / `multichannel plugin` / `multi-mono plugin` (spelled with "plug-in" before 2024.10, per `docs/research/pro-tools-ax.md:32`).
- "To remove an insert … choose No Insert" [read: p. 1445].
- Avid's guide doesn't show the width-level menu titles; they come from round 13's forum scripts.

**Pro Tools Search** (Window > Pro Tools Search, Control+Shift+S) can "Search AudioSuite plugins by name and open them", as well as commands, tracks, clips, memory locations and groups. Return runs the highlighted result [read: guide p. 30-31]. That gives the carried "AudioSuite by name" item a keyboard route that needs no menu walking [inferred].

**SoundFlow compared.** SoundFlow 6.2.0 (28 April 2026): "Upgrade SFX to 1.1 to support plugins" [read: https://soundflow.org/changelog]. That is its no-menu plug-in route inside Pro Tools, closed to third parties [read: round 13].

### Logic Pro 11.1+ [read: https://support.apple.com/guide/logicpro/search-for-plug-ins-in-the-mixer-lgcp5a8ef872/mac]
- **From a slot:** "click an empty plug-in slot on a channel strip, then click the search field at the top of the plug-in menu. Enter the plug-in name… the results list shows matching plug-ins of the corresponding type (audio, instrument, or MIDI). To add a matching plug-in to the slot, select the plug-in in the results list."
  - The same works on an occupied slot to replace its plug-in.
  - Sends, inputs, outputs and side chains are searchable too.
- **From the menu:** "choose “Search and Add Plug-in” from the Mix menu in the control bar (or press Control-Command-P)… add … to the first free Audio Effect slot on the focused channel strip". On an empty software instrument strip, it fills the Instrument slot.
  - The title is written without "…" [read].
  - "Mix menu in the control bar" is Apple's wording; Mix is normally in the main menu bar [inferred].
- **For `ui.popUpFind`:** on Logic, prefer the Ctrl-Cmd-P route, then type the name, then pick the first row. The slot route needs a click on the search field inside the menu, whose AX role is unknown [inferred].

### Live 12 [read: https://www.ableton.com/en/live-manual/12/accessibility-and-keyboard-navigation/ §41.4.1.6, and /live-keyboard-shortcuts/ §42.22]
- "You can bring focus to the search bar from anywhere in Live using … Cmd F (Mac). This also automatically selects the All label… You can also press the down arrow key to move focus from the search bar to the content pane."
- The shortcuts table: "Search in Browser Cmd F", "Jump to Search Results down arrow key or Enter", "Load Selected Item from Browser Enter".
- So: Cmd+F, type the name, Down, Return loads it onto the selected track. There's no slot menu to walk. `ui.popUpFind` is Pro Tools and Logic only; Live gets a key macro [inferred].

---

## 4. SoundFlow since November 2025: gaps not on round 15's list

Read: SoundFlow 6.0.2 (10 November 2025) to 6.2.4 (7 July 2026); there is no later entry as of today [read: https://soundflow.org/changelog]. Session Assistant (AI) is already a comparison row on the site, so it's left out.

1. **Tabs in the editor (M).**
   - SoundFlow 6.1.0: "Implement tabs in the SoundFlow editor, with re-ordering and context menu", and "Remember the last selected commands view" [read].
   - SonicFlow's editor has one command at a time; `MacroEditor.swift` has no tabs [read: repo grep].
   - Files: `App/Library/LibraryScreen.swift`, `App/Library/MacroEditor.swift`, `App/AppModel.swift`.
2. **Results back to the shell (S).**
   - 6.1.0: "Allow 'soundflow run' to run synchronously and respond with script results" and `event.setRawStringResult` [read].
   - `sonicflow-cli run` already waits, but prints only a status and step lines, and exits 0 or 2 (`CLI/main.swift:123-170`). The last step's `result` (`Engine/Runner.swift:501-503`) isn't printed [read: repo].
   - Add `--json` (status, failure and final result) or `--print result`, so shell scripts and Shortcuts can use a value.
   - Files: `CLI/main.swift`, `Engine/RunReport.swift`, docs.
3. **For each selected clip (L).**
   - 6.0.9: "Implemented clipDoForEach with SFX and made it much more stable" [read].
   - SonicFlow's SoundFlow importer lists `clipDoForEachSelectedClip` as unsupported (`Engine/SoundFlowScript.swift:15`) [read: repo].
   - A Pro Tools loop over the selected clips, by Tab to the next clip within the selection, would let imported scripts run. How SoundFlow does it without SFX is unknown [inferred].
   - Files: `ScriptAPI/` prelude, `Engine/SoundFlowScript.swift`, `Tests/`.
4. **Interactive tutorials in the editor (M).**
   - 6.1.1: "Allow SoundFlow tutorials to work with the Editor more dynamically" [read], on top of Learn-panel tutorials that "highlight relevant areas" (round 14 report).
   - SonicFlow has setup's two-step macro and the Get started checklist (`Engine/GetStarted.swift`), but no guided walkthrough in the editor that highlights Add step, the inspector and Dry run [read: repo; inferred].
   - Files: `App/Library/MacroEditor.swift`, `Engine/GetStarted.swift`, `App/Onboarding/`.
5. **Pinned commands and presets (S).**
   - 6.0.7: "Add the ability to pin presets, for example to allow dragging commands into callback actions in templates" [read].
   - SonicFlow's only pin is decks to Stream Decks (`App/AppModel.swift:636`). A pinned or favourites section at the top of the library and the command palette is the closest useful match [inferred].
   - Files: `App/Library/LibraryScreen.swift`, `Core/` prefs, `App/Compact/CompactViews.swift`.

New comparison facts, not gaps: SoundFlow supports Pro Tools 2026.4 (6.2.0), Nuendo 15 (6.2.4) and Cubase 15 (6.0.2) [read].

---

## 5. Prioritized build list for the rest of round 16 and round 17

1. **Stream Deck Modules (S).**
   - The four rows in §1: 0x00B9, 0x00BA, 0x00B8, 0x00B3.
   - Tests, then site table row and FAQ, user guide "Decks", CHANGELOG.
   - Files: `Triggers/StreamDeckProtocol.swift`, `Tests/TriggersTests/TriggersTests.swift`, `Site/index.html`, `docs/user-guide.md`, `CHANGELOG.md`.
2. **Buffer size: Tracking 64 and Mixing 1024 (S).**
   - Pro Tools: verified path, item by value suffix, OK button.
   - Logic: Settings > Audio… > Devices > "I/O Buffer Size", reading the items first and trying "64" then "64 Samples".
   - Live: Cmd+, then a `Buffer Size` AX lookup, else a clear stop.
   - Each one confirms before changing anything the first time.
   - Files: `scripts/make-starter-packs.py`, `Packs/*/commands`, `Tests/` pack test.
3. **`ui.popUpFind` (M).**
   - Exact paths first, letting the Default EQ and Dynamics items sit above the width levels.
   - Then Tab to search, type, Down, Return, matching up to 20 results.
   - Then the legacy "search..." item; handle "Do you really want to change the existing insert?" > Change.
   - Logic: Ctrl-Cmd-P > type > first row.
   - Files: `Actions/Mac/MacActions.swift`, `Engine/MenuMatch.swift`, `Engine/ActionCatalog.swift`, `Engine/ActionExamples.swift`, `Tests/`.
4. **Insert-any-plug-in commands and a Plugins deck per DAW (M).**
   - Pro Tools slots A–J and the first free slot; Logic Search and Add Plug-in; Live Cmd+F, Down, Return.
   - Files: `scripts/make-starter-packs.py`, `Packs/*/decks`, the site's pack cards.
5. **Pro Tools Search and AudioSuite by name (S).**
   - A command that opens Window > Pro Tools Search (Ctrl+Shift+S), types `{{name}}` and presses Return.
   - Presets for Reverse, Normalize and Gain; a key on the Editing deck.
   - Files: `scripts/make-starter-packs.py`, `Packs/pro-tools-starter/`.
6. **Window configurations fallback (S).** Through Window > Configurations when the keypad route fails. Carried from round 15 item 3. File: `scripts/make-starter-packs.py`.
7. **What's left of setup (S).**
   - Commit the Playback Engine first command now in the working tree.
   - Show the Stop and Pause keys on the Permissions step.
   - Files: `Engine/FirstCommand.swift`, `Tests/EngineTests/FirstCommandTests.swift`, `App/Onboarding/Onboarding.swift`.
8. **`sonicflow-cli run --json` (S).** Gap 2. Files: `CLI/main.swift`, `Engine/RunReport.swift`, `README.md`, `docs/`.
9. **Decks and surfaces in a Mac window (M).** A `WKWebView` panel on the local phone page. Files: `App/Compact/`, `App/AppModel.swift`, `Server/`.
10. **Icon from the clipboard or an app, and the icon picker (S/M).** Files: `App/Decks/DecksScreen.swift`, `App/Decks/SurfaceDesigner.swift`.
11. **Editor tabs and pinned commands (M + S).** Gaps 1 and 5. Files: `App/Library/`, `App/AppModel.swift`, `App/Compact/CompactViews.swift`.
12. **Carried (L):**
    - home decks with sub-decks;
    - data-driven decks;
    - surface variables and presets;
    - `sf.surfaces`;
    - for each selected clip (gap 3);
    - an editor tutorial (gap 4);
    - Live 12 Shift+letter keys and the view check;
    - Logic keys by version;
    - copying inserts and sends, and Freeze;
    - devices by name;
    - the real-Mac pass and universal build.

---

## 6. Unverified

- **Stream Deck Modules on hardware:** none tried.
  - Whether 0x00B9 also ships on MK.2 units (the library's `MK2_V2` alias).
  - Elgato's general Module help page reportedly says 72 × 72 keys for all three Modules, against 96 × 96 on the XL-family HID page. That came from a search summary of help.elgato.com 35727078024081, not read first-hand. The library and the HID page both say 96.
  - The Mini family's key index in image reports: the library sends `key + 1`, and Elgato's table says "Key Index". It doesn't matter until v1 images are built.
- **Pro Tools on 2024.10 to 2026.x:** that the buffer items still read "N Samples" and that the buffer is still the second pop-up. The forum evidence is from 2023, the guide shows no item titles, and HDX layouts differ.
- **Logic 11:** the exact Settings submenu item ("Audio…" or "Audio"), whether "Devices" is a tab or segment, the I/O Buffer Size item titles, and whether Logic 12 or 13 moved them.
- **Live 12:** that the control is titled "Buffer Size" (Berklee only; Ableton's help pages gave 403), its item format, and whether AX exposes it.
- **Pro Tools insert search:** that synthesized Tab or typing reaches the open menu's search field when SonicFlow opens the selector with AXPress, not a click. That the 20 results appear as AX menu items.
- **Logic:** the AX role of the search field at the top of the plug-in menu; how a result row is chosen by keyboard after Ctrl-Cmd-P; whether Mix > Search and Add Plug-in needs the Mixer open.
- **Pro Tools Search:** whether AudioSuite results open the plug-in window directly from Return, and which Pro Tools version added AudioSuite search. Only the 2025.10 guide was read.
- **SoundFlow:** how its non-SFX `clipDoForEachSelectedClip` walks clips; whether SoundFlow's docs, rather than its changelog, added onboarding pages since November 2025. Only the changelog was read in full this pass.
