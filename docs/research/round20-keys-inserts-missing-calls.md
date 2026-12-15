# Round 20 research: DAW key changes, copying inserts, Freeze, the importer's missing calls, SoundFlow news

Written 15 December 2026. Every fact is marked **[read]** (seen on the page cited) or **[inferred]**. "[read: repo]" means SonicFlow's own files. Forum threads are cited by short URL (`https://forum.soundflow.org/-NNNN`). SonicFlow is free for everyone, forever. Nothing here proposes a tier, plan, trial or paywall. SoundFlow's prices and plan rules appear only as facts for the comparison.

This doesn't repeat earlier rounds:
- `docs/research/live-key-commands.md` (the Live 12 table);
- `logic-key-commands.md` (the 11.2 vs 13.0 table);
- round 15 (Commit dialog wording);
- round 18 (the selection and counter calls);
- round 19 (Memory Locations, Grid/Nudge, SoundFlow's site as of the 15th).

Where those rounds settled something, this report only adds to it.

---

## 1a. Ableton Live 12 shortcuts that changed from Live 11

Sources:
- Live 12 manual, chapter 42, https://www.ableton.com/en/live-manual/12/live-keyboard-shortcuts/ ("L12" below);
- Live 11 manual, chapter 36, https://www.ableton.com/en/live-manual/11/live-keyboard-shortcuts/ ("L11");
- the Live 12 release notes, https://www.ableton.com/en/release-notes/live-12/ ("RN"), section by version.

### The short answer on "Shift+letter view keys"
- **Live 12 has no Shift+letter shortcuts for views.** The view keys in 42.1 are all Cmd+Option combinations, Tab, Shift+Tab, F12 or Shift+? [read: L12 42.1]. No row in chapter 42 has Shift plus a letter as its Mac key [read: L12, all of 42.1–42.29 that WebFetch returned]. The one exception is in the release notes: "Collapse/Unfold All Tracks [Shift][U]" was added to the View menu [read: RN 12.0].
- **Shift+letter is Live 12's way through the Computer MIDI Keyboard.** RN 12.0 says: "Shortcuts that contain a single letter key, such as [S] to solo a track, can now be used even when the Computer MIDI Keyboard is enabled by adding [Shift]" [read]. L12 42.24 has the same rule: "Single letter shortcuts can still be used when the Computer MIDI Keyboard is active by adding Shift, e.g., ShiftS to solo a track" [read].
- RN 12.0 also says: "When the Computer MIDI Keyboard is enabled, all hotkeys on the first and home rows are disabled to prevent causing unexpected changes to a Set when hitting a wrong key" [read]. The Computer MIDI Keyboard itself uses Z/X (octave) and C/V (velocity), and M toggles it [read: L12 42.24].
- **Neither source says Shift+letter also works while the Computer MIDI Keyboard is off.** Shift+U is a different command (Collapse/Unfold All) from U (Fold/Unfold Selected) [read: RN 12.0]. So pressing Shift+letter all the time is not safe [inferred].
- **Where the Computer MIDI Keyboard switch lives:** the Control Bar ("This section lets you activate Draw Mode, enable the Computer MIDI Keyboard, turn Key and MIDI map modes on or off") [read: https://www.ableton.com/en/live-manual/12/live-concepts/]. I found no menu item for it, so I couldn't confirm a menu checkmark that a command could read. The Live 12 navigation FAQ (https://help.ableton.com/hc/en-us/articles/12243771208092) returned 403 and wasn't read.

### Mac keys that differ between Live 11 and Live 12

| Command | Live 11 (Mac) | Live 12 (Mac) | Source | SonicFlow command |
|---|---|---|---|---|
| Hide/Show Detail View | Cmd Opt L, or Ctrl Shift F12 | not in the table | L11 36.1 [read]; absent from L12 42.1 [read]. Removed or unlisted [inferred] | none |
| Hide/Show Clip View | not in the table | Cmd Opt 3 | L12 42.1 [read]; absent from L11 36.1 [read] | `live-clip-view` (`cmd+opt+3`): **Live 12 only** [inferred] |
| Hide/Show Device View | not in the table | Cmd Opt 4 | same | `live-device-view` (`cmd+opt+4`): **Live 12 only** [inferred] |
| Hide/Show Browser | Cmd Opt B | Cmd Opt B **or Cmd Opt 5** | L11 36.1, L12 42.1, RN 12.0 "Show/Hide Browser: [CMD][ALT][5]" [read] | `live-browser` (`cmd+opt+b`) works in both [read] |
| Groove Pool | not in the table | Cmd Opt 6 | L12 42.1, RN 12.0 [read] | none |
| Help View / Learn View | not in the table | Cmd Opt 7 ("Hide/Show the Learn View") | L12 42.1; RN 12.0 calls it Help View [read] | none |
| Toggle Device/Clip View | Shift Tab or F12 | Shift Tab or F12 (renamed "Toggle Between Device/Clip View"); Option-click a view toggle shows both | L11 36.1, L12 42.1 [read] | none |
| Scroll Display to Follow Playback | **Cmd Shift F** | **Option Shift F** | L11 36.8/36.15 [read]; L12 42.9 etc. [read: earlier round]; RN 12.0: "The keyboard shortcut for the Control Bar's Follow switch was changed to [ALT][Shift][F]" [read] | `live-follow` (`opt+shift+f`): **wrong on Live 11** [inferred] |
| Metronome | no key in the table | O | RN 12.0: "The keyboard shortcut for the metronome was changed to [O]" [read]; L12 42.20 [read] | `live-metronome` (`o`): **no Live 11 key** [inferred] |
| Freeze/Unfreeze Tracks | no key in the table | Cmd Opt Shift F | RN 12.0: "Tracks can be frozen using the new shortcut" [read]; L12 42.19 [read] | `live-freeze`: **no Live 11 key** [inferred] |
| Unfold All / Collapse-Unfold All | Option U ("Unfold All Tracks") | Shift U ("Collapse/Unfold All Tracks") | L11 36.15 [read]; RN 12.0 [read] | none |
| Collapse/Expand Grouped Tracks | not listed | U | L12 42.19 [read] | `live-fold` (`u`) is Fold/Unfold Selected, which is the same key in both [read] |
| Hide/Show Return Tracks | not listed under Commands for Tracks | Cmd Opt R | L12 42.19 [read] | `live-returns` (`cmd+opt+r`) matches [read: repo `make-starter-packs.py:942`] |
| Move Insert Marker to Playhead | Cmd Shift Space | Cmd Shift Space (now also a Playback menu item) | L11 36.15; RN 12.0 [read] | none |
| Record to Session View | Cmd Shift F9 (L11 36.18) | Cmd Shift F9 | L11 [read]. RN 12.0 calls it "Added a shortcut for toggling Record in the Session View" [read], so it may have done something else in 11 [inferred] | `live-session-record` |

Later Live 12 additions [read: RN]:
- **12.3:** Filter View Cmd Opt G; Tag Editor Cmd Shift E.
- **12.4:**
  - Copy Time. RN gives "CtrlShiftC (Win)…"; the Mac key was cut off, and Cmd Shift C is [inferred].
  - S solos selected chains in Session View.
  - "The shortcut for capturing MIDI has been removed" (12.4).
  - 12.4.5 and 12.4.15: Cmd F "now selects the existing search term instead of clearing it". This matters for SonicFlow's Live **Load device**, which types after Cmd F. Typing over a selected term replaces it, so it still works [inferred].
- **12.4.3:** fixed "certain navigation shortcuts, such as Tab to switch to Session and Arrangement View" not working [read].

### What this means for the Live starter
- The 12 bare-letter commands are at `scripts/make-starter-packs.py:872` and `903-945` [read: repo]:
  - o (metronome), q (hot-swap), a (automation), z, x, w and h (zoom and fit), b (draw), r (reverse), c (arm), s (solo) and u (fold);
  - Tab, `live-toggle-view`, is separate.
- With the Computer MIDI Keyboard on, all of them except Tab, and perhaps B, fail silently:
  - Q, W, R, U and O are on the first row, and A, S and H on the home row [inferred from RN 12.0];
  - Z, X and C belong to the MIDI keyboard itself [read: L12 42.24];
  - B is on the bottom row and isn't a MIDI keyboard key in 42.24, so it may still work [inferred].
- A per-pack choice, "I play notes with the computer keyboard", could switch these to Shift+letter. Leave `u` alone, because Shift+U is another command [read: RN 12.0].
- Live 11 users need different keys for Follow, and have none for Metronome, Freeze, Clip View or Device View [inferred from the table].

---

## 1b. Logic Pro key commands that changed after 11.x

Sources:
- Apple's key command tables:
  - Global Commands: https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/{11.0,11.2,12.0}/mac, read as HTML and parsed;
  - Main Window Tracks: https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/{12.3,13.0}/mac;
- Logic Pro release notes: https://support.apple.com/109503 (13.x) and https://support.apple.com/en-us/149604 (12.x).

The guide lists these versions: 10.5–10.8, 11.0, 11.1, 11.2, 12.0, 12.2, 12.3 and 13.0 [read: version links in the 12.0 page]. The 11.2 column below is from `docs/research/logic-key-commands.md` [read: repo].

| Command | 11.0 / 11.2 | 12.0 | 12.3 | 13.0 |
|---|---|---|---|---|
| Show/Hide Smart Controls | **B** [read: 11.0, 11.2 tables] | **B** [read: 12.0 table] | not checked | **Y** [read: 13.0 notes] |
| Show/Hide Library | Y [read] | Y [read] | not checked | (Y is now Smart Controls) [read: 13.0 notes] |
| Show/Hide Browser (new unified Browser) | no such row | no such row | not checked | **B** [read: 13.0 notes "Press B to open or close the Browser. Pressing Y now toggles Smart Controls view."] |
| Show/Hide Flex Pitch/Time | Command-F (round 14, 11.2) | not checked | **Command-F** [read: 12.3 table] | **F** [read: 13.0 table and notes] |
| Browser with the search field selected | — | — | — | **Command-F** [read: 13.0 notes] |
| Individual Track Zoom In / Out | Control-Option-Command-Down / Up (11.2) | not checked (rate-limited) | **Option-Command-Down / Up** [read: 12.3 table] | Option-Command-Down / Up [read: 13.0 table] |
| Toggle Individual Track Zoom | Control-Option-Command-Z (11.2) | not checked | **Option-Command-Z** [read: 12.3] | Option-Command-Z [read: 13.0] |
| Reset Individual Track Zoom | — | — | Option-Command-Delete [read: 12.3] | same [read: 13.0] |
| Loop Regions/Cells/Folder On/Off | L (11.2) | not checked | not checked | Control-L (round 14) |
| Command-K | Show/Hide Musical Typing [read: 11.2, 12.0] | same [read] | not checked | **Window > Show Play Surface (or press Command-K)**; "The original Musical Typing window is still available" [read: 13.0 notes] |

- So **the Browser, Smart Controls and Flex keys changed in 13.0**, as the 13.0 notes say.
- **Track zoom changed between 11.2 and 12.3.** The 12.0 and 12.2 tables couldn't be fetched: support.apple.com answered 429 Too Many Requests after a few pages. Loop Regions on 12.x is also unchecked.
- Logic 12.x has no note about these keys [read: 149604, 12.0–12.4].
- Logic 12.4 adds "a Merge Custom Key Commands menu option in the Key Commands Editor" [read: 149604].
- **Logic 13 on the SoundFlow forum** (5 to 12 December 2026):
  - `sf.ui.logic.trackSelectByName` selects only the first track of a list on Logic 13 [read: https://forum.soundflow.org/-19414];
  - staff hadn't tried Logic 13 yet;
  - staff said Logic 13 "appears to require Tahoe or Golden Gate" [read].
  - So multi-track selection in Logic 13 is unverified everywhere [inferred].
- **How to tell versions apart:** SonicFlow's `LabelFix` already gates a fix by app version, such as `"versions": "<12"` for "Bounce and Join" [read: repo `Engine/LabelFixes.swift`, `scripts/make-starter-packs.py:650`]. But `LabelFixer.apply` only rewrites `menu.*`, `ui.*`, `window.*` and `wait.window` steps, **not `keys.press`** [read: repo `Engine/LabelFixes.swift:42-44`]. So a version-aware key needs a small extension: a key fix for `keys.press` [inferred].

---

## 1c. Pro Tools: copying inserts and sends, Commit and Freeze

### What Pro Tools itself offers (Reference Guide 2025.10)
All from https://resources.avid.com/SupportFiles/PT/Pro_Tools_Reference_Guide_2025.10.pdf [read], page numbers as printed.

- **Duplicate Tracks** (p. 336): "Choose Track > Duplicate", "Press Option+Shift+D", or right-click a track name and choose Duplicate.
  - The dialog has Number of Duplicates, Active Playlist, Alternate Playlists, Automation, "To copy all plugin and insert assignments, select **Inserts**", "To copy all sends and send assignments, select **Sends**", Markers, Group Assignments, All Member Tracks and Insert after Last Selected Track. Then OK or Cancel.
  - SonicFlow's `pt-duplicate-track` clicks OK with whatever is ticked [read: repo `make-starter-packs.py:131`].
- **Copy an insert to another track:** "Option-drag (Mac)… the insert to a new insert location. Duplicated plugin inserts retain their original settings and automation" (p. 1373 area). Plain drag moves it, and "Dragging an insert on top of an existing insert will replace it and any automation."
- **Copy a send:** "Option-drag (Mac)… the send to a new position. Moving or copying a send maintains all routing assignments, automation, level/pan/mute settings, and output format." Only to tracks with a compatible send format. "Option-Shift-click… to assign sends to the same path for all selected tracks" (p. 1403).
- **Track presets** (ch. 15, p. 390–401):
  - Track > Save Track Preset opens the Save Track Preset dialog, and Recall Track Preset recalls one (track-name menu list).
  - "Choose a Track Preset from the **Recall Inserts** submenu in the Inserts selector of an existing track", and likewise **Recall Sends** in the Sends selector (p. 398–399).
  - A **Track Data to Recall** dialog sets what comes back (p. 393), with five preset buttons.
- **Commit** (p. 1317–1321):
  - "Choose Track > Commit", right-click a track and choose Commit Tracks, or "Press Option+Shift+C".
  - The **Commit Tracks** dialog has:
    - Commit: Selected Tracks or Edit Selection (Command+Up/Down switches them);
    - Consolidate Clips;
    - Render Automation: Volume and Mute, Pan;
    - Copy: Sends, Group Assignments;
    - Insert After Last Selected Track;
    - Source Tracks: Hide and Make Inactive, Make Inactive, Delete, Do Nothing (Command+Left/Right steps through them);
    - Offline. Then OK.
  - **Commit Up To This Insert:** with Inserts view shown, right-click the insert and choose it. "Press and hold the Option key… to Commit all tracks up to the selected insert."
- **Freeze** (p. 1323–1327):
  - "Select one or more tracks and choose **Track > Freeze** (or Unfreeze)".
  - Or click the Track Freeze icon in the track controls, or "Right-click on the track name and select Freeze (or Unfreeze)".
  - "Option-Shift-Click… to freeze all selected tracks."
  - **Freeze Up To This Insert:** with Inserts view shown, right-click the insert and choose it.
  - With Auxiliary Output Stems, Pro Tools asks whether to freeze the receiving tracks too: "Choose Yes… or No".
  - **Global Freeze Tracks** icon: Option-click freezes or unfreezes all; right-click for Freeze All, Unfreeze All and track types.
  - Editing is disabled on frozen tracks.
  - Track menu entries: "Freeze (Audio, Auxiliary Input, and Instrument Tracks Only)" and "Commit" [read: guide p. 350].
- **No Freeze shortcut** is in the Shortcuts guide; Commit Tracks Dialog has its own section there [read: https://resources.avid.com/SupportFiles/PT/Pro_Tools_Shortcuts_2025.10.pdf, searched "freeze"].
- **Versions:** Commit arrived in Pro Tools 12.3 and Freeze in 12.4, both 2015. That's from search-result summaries (ask.audio, Sound On Sound, KVR), not pages I read [inferred]. Nothing found says 2023.x changed Freeze or Commit.

### Pro Tools 2026.11 (November 2026)
- **Extensions:** "a new plugin format for tools and services that run inside Pro Tools without being tied to a track", with a new **Extensions menu** in the menu bar. "Splice and SoundFlow, already integrated in earlier releases, now appear as Extensions as well."
- **Stem Separator,** the first Extension, is in that menu.
- **Auto-Colour Alternate Takes** is in Preferences > Display.
- **Supported macOS:** Sonoma 14.8.x, Sequoia 15.7.x and Tahoe 26.6.x. Golden Gate "will come in a future Pro Tools release" [read: https://www.production-expert.com/production-expert-1/pro-tools-2026-11-adds-extensions-built-in-stem-separation-and-mpe].
- A search summary says 2026.11.1 adds macOS 27 support [inferred: production-expert headline "…2026111-with-macos-golden-gate-support…", not read].
- **Duplicate Tracks on 2026.11.0:** a user saw the window "appeared with role AXWindow but no AXDialog subrole", with Markers, Comments and All Member Tracks checkboxes and a "Number of duplicates" field. SoundFlow's `trackDuplicateSelected` failed with "Duplicate Tracks dialog didn't show up".
  - Staff couldn't reproduce it, and it later worked again [read: https://forum.soundflow.org/-19323].
  - SonicFlow's `AXFinder.openDialog` finds dialogs by `AXModal`, an `AXDialog`/`AXSystemDialog` subrole, or a sheet [read: repo `Actions/Mac/AX.swift:175-181`]. So `wait.noDialog` and "open dialog" targets could miss such a window. `pt-duplicate-track` waits by title, which is fine [read: repo].
- **Copy to Send on 2026.11.2** (macOS 27.2.1): the Copy To Send window didn't open while a script ran. Chris Shaw's rewrite polls until Edit > Automation > Copy to Send... is enabled, then clicks it [read: https://forum.soundflow.org/-19452].

### How SoundFlow users copy inserts and sends
- **Track Data Utilities** (Chris Shaw) is the store's main tool [read: https://soundflow.org/store/pkg/track-data-utilities]:
  - "A set of scripts and a deck for Pro Tools to copy inserts, sends and other data from one track to others";
  - "Copy track data" stores "plug-in, send, insert, output, group, and track color assignments" with automation in a temporary **track preset**;
  - Paste writes all of it, or only plug-ins or sends; Clear removes plug-ins or sends;
  - setup creates a "SoundFlow" Track Presets folder with **No Inserts, No Sends and SF Temp Track Preset**, in `~/Documents/Pro Tools/Track Presets`;
  - latest note "V 2.0.96".
  - A 2020 thread shows the flow: run Copy, then Paste Inserts or Paste Sends; "SF Temp Preset" is recalled [read: https://forum.soundflow.org/-3311]. So it's Save Track Preset plus Recall Inserts/Sends [inferred].
- **"Copy & Paste Inserts - multiple tracks"** is a store variant "focused on copying inserts from multiple tracks and pasting to multiple tracks in relative order", modified from Track Data Utilities [read: https://soundflow.org/store/pkg/copy-and-paste-inserts-multiple-tracks].
- **Saving a track preset by script:** `menuClick({ menuPath: ["Track","Save Track Preset..."] })`, Tab, type the name, then Return twice with waits [read: https://forum.soundflow.org/-11577, January 2024]. No dialog control titles were shown.
- **Recalling a preset:** "Recall Track Preset on Selected Track" errors on 24.6: "Could not open popup menu" / "Popup window was not found after waiting 2000 ms". A wait of at least 100 ms after recall fixed it (SF-1493, November 2024) [read: https://forum.soundflow.org/-13854].
- **Inserts and sends one slot at a time,** with control titles seen in scripts:
  - `buttons.whoseTitle.is("Insert Assignment A")` … and `"Send Assignment A"` … [read: https://forum.soundflow.org/-14483];
  - SonicFlow already uses "Insert Assignment X" and "Insert selector X" [read: repo `pt-insert-plugin.js`].
  - `menuClick({ menuPath: ["View", "Edit Window Views", "Inserts A-E"] })` and the same for "Inserts F-J", "Sends A-E" and "Sends F-J"; also `["View", "Expanded Sends", "None"]` [read: -14483, -4274].
  - `track.trackInsertOrSendSelect({ insertOrSend, pluginNumber, pluginPath })`:
    - `pluginPath: ['no insert']` or `['no send']` clears a slot;
    - a send path such as `['bus', 'Bus 1-2 (Stereo)']`;
    - `selectForAllSelectedTracks: true` applies to every selected track [search summary of -744, -1531, -1554, -3137; `['no insert']` read in -4274].
    - Its first path item varies ('multichannel plug-in' vs 'multichannel Native plug-in') [search summary of -1716].
  - Clearing a used slot brings up a confirmation dialog with **"Remove"** or **"Change"** buttons [read: -4274].
  - `track.insertButtons[n].value.value === "unassigned"` finds empty slots; `sendButtons[n].value.value` gives the send name, and Pro Tools puts "> " before fanned sends [read: https://forum.soundflow.org/-7105].
  - `trackInsertToggleShow({ insertNumber })` opens a plug-in window, matched as `windows.whoseTitle.startsWith('Plug-in:')`, with "Track Selector" and "Insert Position selector" pop-ups [read: -7105].
- **Doesn't work from the Mix window:** Track Data Utilities failed there, and the remove-inactive script needs the Edit window [search summary; read: -4274 "only works from the Edit window"].

### Commit and Freeze on SoundFlow
- **Commit and Freeze** (store) is "A Template Script that allows you to Commit or Freeze selected tracks up to the selected Insert" [read: https://soundflow.org/store/pkg/commit-and-freeze]. Its settings:
  - Commit or Freeze; Insert Choice, including "All Inserts" (1.1.5);
  - Process Audio Tracks, Instrument Tracks and Aux Inputs;
  - Commit Routing Folders; Skip Empty Audio Tracks; Skip Inactive Tracks;
  - Commit Target (tracks or edit selection, 1.1.4); Commit Action (1.1.2);
  - seven more for the Commit dialog.
- It falls back left: "If there is no insert at the specified slot it will look to the left". Group mode "MUST have an insert" on the first track, and is for Commit only. Freeze skips routing folders and empty audio tracks [read].
- The author is probably Andrew Scheps [inferred from the image path].

---

## 2. The importer's missing calls

All signatures are from https://soundflow.org/docs/api/interfaces/axprotools and the linked interface pages [read], fetched 15 December 2026. Every call also takes the usual `executionMode`, `onCancel` and `onError`, and has four overloads: none, `(args)`, `(args, errorMessage)` and `(args, errorCallback)` [read; also round 18].

### Ranking by forum use
Exact counts aren't possible: the forum is a script-rendered page, and GitHub has almost no SoundFlow scripts (only 11 files match `sf.ui.proTools`) [read: `gh search code`]. The ranking below is from how many distinct forum threads web searches returned for each name, plus whether staff use it in answers [inferred]:

1. `confirmationDialog`: many threads; staff answers; a 2024 breaking change.
2. `selectedTracks` (`.trackHeaders`, `.names`): many threads.
3. `toolsSelect`: several threads with staff answers.
4. `isPlaying`: several threads from 2019 to 2024.
5. `trackShowByName`: several threads.
6. `colorsSelect`: several threads and store color decks.
7. `memoryLocationsWindow`: many, and round 19 covered it.
8. `selectionGetInfo`: two or three threads.
9. `audioSuiteSetOptions`: one thread, about the macro.
10. `editModeSet`: no forum thread found. Scripts click `editModeCluster` buttons instead.
11. `selectionDoStartAndEndOfSelection`: no thread found.
12. `trackOpenPlugin`: **not a SoundFlow API.** It isn't on `AxProTools` or `AxPtTrackHeader` [read: both pages' member indexes], and a web search found no use.

**Missing from the list altogether:** `trackInsertOrSendSelect`, `trackInsertToggleShow`, `trackInsertToggleBypass`, `trackSendToggleShow`, `insertButtons` and `sendButtons` are `AxPtTrackHeader` members [read: https://soundflow.org/docs/api/interfaces/axpttrackheader]. Forum scripts use them heavily (plug-in loaders, Remove inactive, Opening inserts from sends) [read: -4274, -7105].
- They're neither supported nor on `SoundFlowScript.missing` [read: repo; `grep` finds no `trackInsert` or `insertButtons` in `ScriptAPI/` or `Engine/`].
- So an imported script that uses them gets a JavaScript "not a function" error instead of advice [inferred from `SfTrack` in `ScriptAPI/SoundFlowCompat.swift:264-284`].

### Per call

**`confirmationDialog`**: `confirmationDialog: AxPtConfirmationDialog | null`.
- `AxPtConfirmationDialog` extends `AxDialog`. Besides the generic lists it adds `okButton` and `deleteButton` [read: …/axptconfirmationdialog].
- Forum use:
  - `sf.ui.proTools.confirmationDialog.buttons.whoseTitle.is("OK").first.elementClick(); …elementWaitFor({ waitType: "Disappear" })` [read: https://forum.soundflow.org/-13647];
  - buttons titled "Remove" and "Change" when clearing inserts or sends [read: -4274];
  - checks are guarded with `.invalidate()…exists` [read: -4274];
  - another thread uses `elementWaitFor` with a 500 ms timeout and `onError: "Continue"` [search summary].
- **2024 break:** "later Pro Tools versions create hidden windows that resemble the confirmation dialog from a scripting perspective". Chris Shaw: "confirmation dialogs produce a hidden blank window". SoundFlow 5.9 added `sf.ui.proTools.confirmationButtonDialog` [read: -13647, October 2024]. `confirmationButtonDialog` isn't on the online `AxProTools` page [read], so the docs lag the app [inferred].
- **For SonicFlow:** an untitled window that **has at least one button**, ignoring blank hidden windows. `okButton` and `deleteButton` are buttons titled OK and Delete [inferred]. The same object answers both `confirmationDialog` and `confirmationButtonDialog`.

**`selectedTracks`**: `selectedTracks: AxPtTrackRange | null`.
- `AxPtTrackRange` has `count`, `names`, `trackHeaders: Array<AxPtTrackHeader>`, `trackListItems` and `invalidate()` [read: …/axpttrackrange].
- Forum use: `sf.ui.proTools.selectedTracks.trackHeaders` with `map`, `filter` and `forEach`, and `normalizedTrackName` passed to `trackSelectByName`. The intermittent error "Selected track header and track list item does not match" is cured by `sf.ui.proTools.invalidate()` first [search summary of -5164, -5489].
- **For SonicFlow:** an object over the existing `selectedTrackNames` and `selectedTrackHeaders`. No new Mac code [inferred].

**`toolsSelect`**: `toolsSelect(args: SelectToolActionArgs): SelectToolResult`.
- `tool?: "Trim" | "Selector" | "Grabber" | "Pencil" | "Smart"`. The result has only success, error and userCancelled [read: …/selecttoolactionargs, …/selecttoolresult].
- There is also `toolsSetMode`, which wasn't read.
- Forum use: `sf.ui.proTools.toolsSelect({ tool: newTool })`, cycling Smart, Trim, Selector, Grabber. The current tool is read through `const { trimTool, selectorTool, grabberTool, smartTool } = sf.ui.proTools.mainWindow.cursorToolCluster;` and `x.value.invalidate().value === 'Selected'` [read: https://forum.soundflow.org/-4732, -5146].
  - Sub-tools are reset with `trimTool.popupMenuSelect({ menuPath: ['Standard'], isRightClick: true })` and `grabberTool.popupMenuSelect({ menuPath: ['Time'], isRightClick: true })` [read: -5146].
  - Button titles in the "Cursor Tool Cluster" group: "Selector tool", "Grabber tool (Time)", "Grabber tool (Separation)", "Grabber tool (Object)", "Trim tool", "Time Compression/Expansion Trim tool", "Scrub Trim tool" and "Loop Trim tool" [read: -5146, July 2021].
  - The Smart tool's title wasn't seen.
- `AxPtCursorToolCluster` has `trimTool`, `selectorTool`, `grabberTool`, `pencilTool`, `smartTool` and the Link and Follow buttons [read: …/axptcursortoolcluster]. There's no zoomer or scrubber, so `toolsSelect` can't pick them [inferred].
- **Keys,** from the Shortcuts guide: Zoomer F5 or Cmd+1, Trimmer F6 or Cmd+2, Selector F7 or Cmd+3, Grabber F8 or Cmd+4, Scrubber F9 or Cmd+5, Pencil F10 or Cmd+6, Smart Tool F6+F7, F7+F8 or Cmd+7 ("on computer keyboard") [read: Shortcuts 2025.10 p. 25].
- SonicFlow's starter already has `pt-tool-*` on Cmd+1…7 [read: repo `make-starter-packs.py:453-459`].
- **For SonicFlow:** map to these keys; no Mac UI reading needed [inferred].

**`editModeSet`**: `editModeSet(args: EditModeActionArgs): EditModeResult`.
- `mode?: "Unknown" | "Shuffle" | "Spot" | "Slip" | "Grid"` and `targetValue?: "Enable" | "Disable" | "Toggle"`.
- The result adds `oldMode` (same union) and `oldValue: boolean | null` [read: …/editmodeactionargs, …/editmoderesult]. There's also `editModeDoWith`, which wasn't read.
- No forum use found [read: search]. Scripts click the cluster instead:
  - `const { shuffleModeButton, spotModeButton, slipModeButton, gridModeButton } = sf.ui.proTools.mainWindow.editModeCluster`;
  - selected when `.value.invalidate().value === "Selected"`;
  - the grid button's title tells "Absolute Grid mode" from "Relative Grid mode", and clicking Grid again switches between them;
  - an older script used the title "EditModeSlip" [read: https://forum.soundflow.org/-5166].
- `AxPtEditModeCluster` has those four buttons plus `selectedMode` [read: …/axpteditmodecluster].
- **Keys:** Shuffle F1 or Option+1, Slip F2 or Option+2, Spot F3 or Option+3, Grid F4 or Option+4; Shift+F4 snaps to grid in another mode; ' cycles modes [read: Shortcuts p. 25]. SonicFlow's `pt-mode-*` use Option+1…4 [read: repo].
- **For SonicFlow:** Enable means press the key. Toggle and Disable need the current mode, read from the cluster buttons' values, so `oldMode` comes from there too [inferred].

**`isPlaying`**: `isPlaying: boolean | null` [read: axprotools].
- Forum use: `while (sf.ui.proTools.isPlaying) { sf.engine.checkForCancellation(); sf.wait({ intervalMs: 100 }); }` [read: https://forum.soundflow.org/-795, 2019]. It's also used in polling loops [search summary of -11205, -13343].
- How SoundFlow computes it isn't documented [read: -795].
- The Edit window's "Transport View Cluster" has a "Normal Transport Buttons" group, read in a forum script as `…transportViewCluster.groups.whoseTitle.is("Normal Transport Buttons").first.buttons.whoseTitle.is("Record Enable").first…value.value` [search summary of -7748]. A "Play" button there is [inferred], not seen.
- **For SonicFlow:** the Play button's value in that group, with "Selected" meaning playing [inferred; check with the `pt-edit-window` probe].

**`trackShowByName`**: `trackShowByName(args: ShowTracksByNameActionArgs): ShowOnlyTracksByNameResult`.
- `names?: Array<string>`, `hideOthers?: boolean` and `search?: boolean` [read: …/showtracksbynameactionargs]. The result has only success, error and userCancelled [read].
- Forum use, Kitch (staff):
  ```
  const tracksWithString = sf.ui.proTools.invalidate().trackNames.filter(item => item.indexOf(filterString) >=0);
  sf.ui.proTools.trackVisibilityHideAll();
  sf.ui.proTools.trackShowByName({ names: tracksWithString });
  ```
  [read: https://forum.soundflow.org/-3400]. Another use passes `search: true` [search summary of -4528].
- Folder children don't follow [read: -3400 question; search summary of -2957].
- **For SonicFlow:** hidden tracks have no header, and SonicFlow's `trackNames` only lists visible ones [read: repo `docs/soundflow-scripts.md`]. So this needs the Track List: show a row by clicking its show/hide control. That's new Mac UI, still unread; round 17 notes `trackShowOnlyTracksWithActiveClips` and `trackVisibilityHideSelected` [read: repo round17].

**`colorsSelect`**: `colorsSelect(args: SelectColorActionArgs): SelectColorResult`.
- `colorNumber?: number`, `colorBrightness?: "Light" | "Medium" | "Dark"`, `colorTarget?: "Tracks" | "ClipsInTracks" | "ClipsInClipList"` and `colorType?: "None" | "Color" | "Default"` [read: …/selectcoloractionargs].
- Related: `colorsClick`, `colorsEnsureWindow`, `colorsShowWindow` and `colorPaletteWindow: AxPtColorPaletteWindow` (which adds `selectorView`) [read].
- Forum use: `sf.ui.proTools.colorsSelect({ colorBrightness, colorNumber })` per track, after selecting it; then `sf.ui.proTools.colorPaletteWindow.elementWaitFor({ waitForNoElement: true })` [read: https://forum.soundflow.org/-15740, July 2025]. A 2020 post passes `colorTarget: "ClipsInTracks"` and `colorNumber: 12` [search summary of -2460].
- The colorNumber range isn't documented [read: -15740].
- **Pro Tools facts:**
  - Window > Color Palette, or double-click a track's color area;
  - "Apply to Selected" pop-up: Tracks, Marker, Group, Clips in Tracks, Clips in Clip List;
  - then a swatch, or **Default** or **None**;
  - a Hold button, Apply to Channel Strip, and Saturation and Brightness sliders;
  - "a color palette of 96 possible colors" [read: Reference Guide p. 372–373, 369].
- So `colorType: "None"` and `"Default"` are those two buttons [inferred]. Swatches have no titles in the guide, so picking `colorNumber` needs a probe of the palette's tree [inferred].

**`selectionGetInfo`**: no args beyond the common three [read: …/getselectioninfoactionargs]. The result has booleans `hasCrossFade`, `hasEndFade`, `hasStartFade`, `hasFades`, `hasFullClip`, `hasPartialClip`, `isClipMuted`, `isEmpty` and `isPureEmptySpace` [read: round 18].
- Forum use: `if (sf.ui.proTools.selectionGetInfo().hasFullClip) clipCount++` while stepping clips [read: https://forum.soundflow.org/-3604].
- Staff: "'hasPartialClip' only returns true if there is no other blank space selected". Instead, staff check `sf.ui.proTools.getMenuItem('Edit', 'Trim Clip', 'To Selection').isEnabled` for "audio exists in the selection" [read: https://forum.soundflow.org/-3407].
- **For SonicFlow:** `isEmpty` as the inverse of that menu item's enabled state is the one field with a source. The others are [inferred] and need a Mac.

**`audioSuiteSetOptions`**: on the AudioSuite window (`AxPtAudioSuiteWindow`, `AxPtFirstAudioSuiteWindow`), not on `AxProTools` [read].
- `processingInputMode?: "EntireSelection" | "ClipByClip" | null` and `processingOutputMode?: "OverwriteFiles" | "CreateIndividualFiles" | "CreateContinuousFile" | null` [read: …/audiosuitesetoptionsactionargs].
- Forum: a user said Multi-Input/Mono is the Input Mode and Entire Selection/Clip by Clip the Processing Input Mode. Staff fixed the macro in 5.8.2+ (SF-1405) [read: https://forum.soundflow.org/-13272]. No script code or control titles were shown.
- **For SonicFlow:** needs the AudioSuite window's pop-up titles, which no source showed. Probe first [inferred].

**`selectionDoStartAndEndOfSelection`**: `doStartAction`, `doEndAction` (functions), `markLength?: Int64` and `skipCounter?` [read: round 18 and …/dostartandendofselectionactionargs]. No forum use found [read: search].
- **For SonicFlow:** read the selection in samples, set a selection at the start (of `markLength` samples, or zero), run `doStartAction`, do the same at the end, then put the selection back. It's all on existing helpers (`selectionInSamples`, `setSelectionInSamples`) [inferred].

**`memoryLocationsWindow`**: `AxPtMemoryLocationsWindow | null` [read]. Round 19 covered it, and `memoryLocationsFetch` already reads it [read: repo]. **For SonicFlow:** a window element titled "Memory Locations" [inferred].

**`trackOpenPlugin`**: not in SoundFlow's API (above). Forum scripts open a plug-in with `trackInsertToggleShow({ insertNumber })` or `insertButtons[n].elementClick()` [read: -7105]. SonicFlow's `pt-open-insert-N` clicks "Insert Assignment X" [read: repo]. **For SonicFlow:** say "not a SoundFlow call; use trackInsertToggleShow" [inferred].

**Track insert and send calls** (not on the list today) [read: …/trackselectinsertorsendactionargs, …/trackinserttoggleactionargs, …/trackinserttogglebypassactionargs]:
- `trackInsertOrSendSelect`: `insertOrSend: "Insert" | "Send"`, `pluginNumber`, `pluginPath: string[]`, `pluginSelector`, `selectForAllSelectedTracks`, `skipWhenValueIs`.
- `trackInsertToggleShow`: `insertNumber`, `targetValue`, `waitForInsertWindow`, `timeout`, `pollingInterval`.
- `trackInsertToggleBypass`: `insertNumber`.

---

## 3. SoundFlow news since October 2026

### Site, changelog, news, prices (re-checked 15 December 2026)
- **Changelog:** newest is still **6.2.4, July 7, 2026**; before it 6.2.1 (May 23) and 6.2.0 (April 28, "Support for Pro Tools 2026.4") [read: https://soundflow.org/changelog].
- **News:** newest card is still "SoundFlow 6.0 Released" [read: https://soundflow.org/news]. The home page is still 161,628 bytes [read].
- **Prices, facts only, unchanged** [read: https://soundflow.org/pricing/personal, /pricing/business]:
  - personal $10, $12 and $20 a month;
  - "The first 30 days of SoundFlow Cloud Pro are free";
  - Business $249;
  - Store packages need "an active SoundFlow Cloud Pro, Business or Enterprise subscription".
- I found no SoundFlow 6.3 announcement [read: web search; changelog].

### From the forum (November and December 2026; the forum's front page lists these topics [read: https://forum.soundflow.org/])
- **Script-made commands are Developer Program only** (11 December 2026). Staff:
  - "programmatically updating and/or moving scripts is not currently supported in SoundFlow";
  - "The creation of meta commands and the use of methods that require the Action_MetaProgramming scope… are reserved for those who have gone through the SoundFlow developer program… along with the creation of Dynamic Decks and Surfaces";
  - the program is "designed specifically to teach a hand-picked set of developers to create premium apps for the SoundFlow store… not for accessing developer features for personal use"
  - [read: https://forum.soundflow.org/-19459]. A second thread hit the same wall [title read: -19446 "…fails with missing scope actionmetaprogramming after purchasin…"].
- **Trial users blocked from custom scripts** (6.2.4, Pro Tools 26.11.1, macOS 26.7.2): "Your subscription doesn't allow this feature. Maybe you need to upgrade or start a trial?" while the editor showed "Trial ends in 29 days". Staff suggested quitting and reopening, with no resolution [read: https://forum.soundflow.org/-19389]. A similar title is at -19463 [title read].
- **macOS 27 "Golden Gate":** OSC messages "no longer being allowed out of the computer" on 6.2.4 and macOS 27.2.1. Staff asked "Did the issue perhaps start when you updated to Golden Gate?"; no cause yet [read: https://forum.soundflow.org/-19392]. macOS asks for Local Network access before an app reaches other devices on the network, which may be the cause [inferred].
- **Pro Tools 2026.11:** `trackDuplicateSelected` and Copy to Send problems (§1c) [read: -19323, -19452]. "Actions are slow and laggy… for complex large sessions" [title read: -19444, -19415].
- **Logic Pro 13:** `trackSelectByName` on several tracks (§1b) [read: -19414].
- **Cubase 16 not recognized** [title read: -19426].
- **Session Assistant fails to start:** "Local command with name './tools/index' not found in package…" (6.2.4) [read: https://forum.soundflow.org/-19424].
- **Icons:** pasting icons from iCloud Drive files failed. Staff said nothing had changed [read: https://forum.soundflow.org/-19407].
- **"SoundFlow Notes":** a user mentions Notes exporting speech-to-text to Pro Tools Memory Locations, by sentence rather than word. There's no official description [read: https://forum.soundflow.org/-19431].
- **Onboarding:** nothing new found since round 19.

### What SonicFlow's site should answer
These are from reading `Site/index.html` [read: repo] against the facts above.
1. **"Can a script make or change commands?"** SoundFlow keeps meta commands, dynamic decks and surfaces for its Developer Program [read: -19459]. SonicFlow's comparison row already covers dynamic decks and tables, but not script-made commands. Add the fact, and say what SonicFlow allows (check the repo's script API before claiming it) [inferred].
2. **"Does it work with Logic Pro 13?"** The FAQ mentions Logic 11 and 12 only. Logic 13 moved B, Y, F, Command-F and Command-K [read: 109503]. Say which starter commands follow the version, once built.
3. **"Pro Tools 2026.11 and Extensions":** say SonicFlow isn't an Extension and drives Pro Tools from outside. The new Extensions menu doesn't change its menu paths [inferred]. The Duplicate Tracks dialog change is known (§1c).
4. **"macOS 27 Golden Gate":** the comparison quotes SoundFlow's advice against macOS 26 and 27 [read: repo]. Add whether OSC to other machines needs Local Network permission. The FAQ says Local Network is "only if you pair a phone or tablet" [read: repo]. If OSC to another Mac is sent, that's wrong [inferred].
5. **"Live 11?"** The Live starter is written for Live 12. Say which commands need Live 12 (§1a).

---

## 4. Prioritized build list for SonicFlow

1. **Key fixes by app version (M; Linux, fully testable)**
   - **Build:**
     - Extend `LabelFix` (or add `KeyFix`) so a pack's `fixes.json` can rewrite a `keys.press` key for an app version range.
     - Ship fixes for:
       - Logic `<13`: Smart Controls B, Library Y, Flex Command-F, no Browser key;
       - Logic `>=13`: Smart Controls Y, Browser B, Flex F, Browser search Command-F, Play Surface Command-K;
       - Logic `<12`, unconfirmed below 12.3: track zoom Control-Option-Command;
       - Live `<12`: Follow Command-Shift-F; Metronome, Freeze, Clip View and Device View fail with "needs Live 12".
     - Add the Logic Browser, Smart Controls, Flex and track-zoom commands now left out [read: repo `make-starter-packs.py:1213`].
   - **Files:** `Engine/LabelFixes.swift`, `Engine/Compatibility.swift`, `scripts/make-starter-packs.py`, tests.
   - **Depends on:** §1a table, §1b table [read]; `LabelFixer` skips `keys.press` [read: repo].
   - **Open:** Logic 12.0/12.2 track zoom and Loop Regions. Re-fetch Apple's 12.0 and 12.2 tables; they were rate-limited today.
2. **Importer: the track insert and send calls (M; Linux with simulated Edit window)**
   - **Build:**
     - `trackInsertOrSendSelect` through the existing `ui.popUpFind` on "Insert selector X" / "Send selector X" [inferred title for sends], with `['no insert']` and `['no send']`;
     - `selectForAllSelectedTracks` by looping `forEachSelectedTrack`;
     - `trackInsertToggleShow` and `trackInsertToggleBypass` on "Insert Assignment X";
     - `insertButtons` and `sendButtons` with `value.value`;
     - confirmation "Remove"/"Change" handling.
     - Put `trackOpenPlugin` in `report` as "not a SoundFlow call, use trackInsertToggleShow".
   - **Depends on:** §2 signatures [read]; forum titles [read: -14483, -4274, -7105].
3. **Importer: the cheap missing calls (S; Linux)**
   - **Build:**
     - `selectedTracks` (`names`, `count`, `trackHeaders`);
     - `toolsSelect` and `editModeSet` (Enable through keys; Toggle and Disable through the cluster buttons' "Selected" value);
     - `memoryLocationsWindow` as a window element;
     - `selectionDoStartAndEndOfSelection` from existing selection helpers;
     - `selectionGetInfo().isEmpty` from Edit > Trim Clip > To Selection.
     - Each comes off `missing` with tests.
   - **Depends on:** §2 [read]; Shortcuts guide p. 25 [read].
4. **Importer: `confirmationDialog` and `confirmationButtonDialog` (S; Linux logic, Mac to confirm)**
   - **Build:** an untitled window with at least one button, skipping blank hidden windows; `okButton` and `deleteButton`.
   - Also let `AXFinder.openDialog` accept a titled `AXWindow` with an OK and a Cancel button, for Pro Tools 2026.11 dialogs without the `AXDialog` subrole.
   - **Depends on:** -13647 [read], -19323 [read], `AX.swift:175` [read: repo].
5. **Pro Tools Copy inserts and sends to selected tracks (M; Linux script with simulated tree, Mac to confirm)**
   - **Build:** a starter command with two modes.
     - **(a) Names only:** read Insert Assignment A–E (and F–J by switching View > Edit Window Views) on the source track, then insert each by name on every other selected track with `pt-insert-plugin`'s `ui.popUpFind`.
     - **(b) With settings:**
       - Track > Save Track Preset... into a SonicFlow folder, typing the name;
       - then, on each target, Inserts selector > Recall Inserts > that preset (and Recall Sends).
     - Keep the Duplicate Tracks route (Inserts and Sends checkboxes) as a third preset.
   - **Depends on:** Reference Guide p. 336, 390–401 [read]; Track Data Utilities' design [read]. The Save Track Preset dialog's control titles weren't found: probe them.
6. **Pro Tools Freeze and Commit up to insert (S/M; Linux steps, Mac to confirm)**
   - **Build:**
     - **Freeze / Unfreeze:** Track > Freeze, which is a toggle, so check the menu title first [inferred].
     - **Freeze up to insert N / Commit up to insert N:** right-click "Insert Assignment X", choose "Freeze Up To This Insert" or "Commit Up To This Insert", then OK in Commit Tracks.
     - A "Yes or No" input for the Auxiliary Output Stems prompt.
     - Commit presets for Source Tracks (Hide and Make Inactive, Make Inactive, Delete, Do Nothing).
   - **Depends on:** Reference Guide p. 1317–1327 [read]; SoundFlow's Commit and Freeze options [read].
7. **Live: Computer MIDI Keyboard choice (S; Linux)**
   - **Build:** a Live pack setting "I play notes with the computer keyboard". When on, the letter commands (q, a, z, x, w, h, b, r, c, s, o) press Shift+letter; `u` stays bare because Shift+U is Collapse/Unfold All.
   - Describe it in `getting-started-live`.
   - **Depends on:** RN 12.0 and L12 42.24 [read]. Whether Shift+letter also works with the MIDI keyboard off is unconfirmed, so default off.
8. **Site and comparison updates (S; Linux, site tests)**
   - **Build:**
     - add that SoundFlow keeps meta commands for its Developer Program [read: -19459], once SonicFlow's own answer is checked;
     - add Logic 13 and Live 11 notes to the FAQ;
     - add a Pro Tools 2026.11 note;
     - fix "Local Network, only if you pair a phone" if OSC to other devices needs it.
   - **Depends on:** §3.
9. **Probes for this round's titles (S; Mac only)**
   - **Build:** add to `pt-edit-window`:
     - the Transport View Cluster's "Normal Transport Buttons" (for `isPlaying`);
     - the Cursor Tool Cluster's Smart tool title;
     - the Color Palette's swatches and "Apply to Selected";
     - the AudioSuite window's mode pop-ups;
     - Save Track Preset;
     - the Duplicate Tracks window's role and subrole.
   - Then `isPlaying`, `colorsSelect` and `audioSuiteSetOptions` can be built.
   - **Depends on:** §2 gaps [inferred].
10. **Importer: `trackShowByName` (M; Mac UI)**
    - **Build:** shows hidden tracks through the Track List's show/hide control. Wait for the probe.
    - **Depends on:** §2; round 17.

---

## 5. Couldn't find or couldn't read
- The Logic 12.0 and 12.2 key command tables (HTTP 429 from support.apple.com after a few pages), so where the track-zoom and Loop Regions changes fall between 11.2 and 12.3 is open.
- Ableton's "Navigation and View Options in Live 12 FAQ" (HTTP 403).
- Avid's online freeze page https://www.avid.com/pro-tools/user-guide/freeze-track (HTTP 403); the PDF guide was read instead.
- Control titles in the Save Track Preset dialog, the Color Palette swatches, the AudioSuite mode pop-ups and the Transport Play button: not seen in any source.
- Whether Shift+letter works in Live 12 with the Computer MIDI Keyboard off.
- An exact count of forum uses per call: the ranking in §2 is an estimate.
- AbletonOSC: no commits since 19 November 2025 [read: https://github.com/ideoforms/AbletonOSC/commits/master]; nothing new to build from.
