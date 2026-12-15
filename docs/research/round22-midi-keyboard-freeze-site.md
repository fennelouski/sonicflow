# Round 22 research: SoundFlow's bundle ID, Freeze and Commit, send titles, Live's MIDI keyboard, Logic and Live by job

Written 15 December 2026. Each claim is marked [read: source] or [inferred]. "repo:" is a path in `/home/user/sonicflow`.
SonicFlow is free for everyone, forever. Nothing here proposes a tier, trial or paywall. SoundFlow's plans appear only as facts.

**Built since round 21, so not repeated here** [read: `git log 1bd6762..HEAD`]:
`7eb9844` SoundFlow holder notice, `6854884` selectionGetInfo / selectionDoStartAndEndOfSelection,
`c6b7006` Copy inserts to selected tracks, `646b2d7` Freeze or unfreeze tracks, `44e90c8` the look as a line with a link.
Round 20 already covered most of Freeze, Commit and Live's Shift rule. This report adds only what is new.

---

## 1. SoundFlow's bundle ID and process name

**Answer: the bundle ID is `org.soundflow.sfsx`. The process is named `SoundFlow`.**

- A SoundFlow staff member told a user to run `pkill -9 SoundFlow` and then `tccutil reset All org.soundflow.sfsx` (5 December 2024) [read: https://forum.soundflow.org/-14041].
- `tccutil reset <service> <id>` takes a bundle ID, so `org.soundflow.sfsx` is the ID that holds SoundFlow's privacy grants [inferred].
- A staff uninstall answer removes `~/Library/Application Support/SoundFlow` and `~/Library/Caches/org.soundflow.sfsx` (28 January 2023) [read: https://forum.soundflow.org/-9362].
- No Homebrew cask exists to cross-check [read: formulae.brew.sh and the homebrew-cask repo both 404].

**How it runs.** A public CI fixture holds a real `ps` listing of SoundFlow [read: https://raw.githubusercontent.com/danielraffel/tartci/HEAD/scripts/fixtures/launchctl_guard_ps_m5.txt]:
- The running app is a nested bundle: `/Applications/SoundFlow.app/Contents/Helpers/SoundFlow.app/Contents/MacOS/SoundFlow --from-container /Applications/SoundFlow.app/Contents/MacOS/SoundFlow --sfheadless`. Its parent is launchd (pid 1).
- Its children are Electron helpers (`SoundFlow Helper`, `SoundFlow Helper (GPU)`, `SoundFlow Helper (Renderer)`) and `sfbackend --from-agent --sfheadless`.
- The outer `SoundFlow.app` launches the inner one and is not itself in the list [read: same file]. So the inner bundle may have its own bundle ID. Which one is `org.soundflow.sfsx` is not known [inferred].

**What this means for SonicFlow's check** [read: repo `Triggers/StreamDeckSetup.swift:13-27`]:
- It matches a bundle ID containing "soundflow" or the name "SoundFlow". That catches `org.soundflow.sfsx` and the inner app's name [inferred].
- Add `org.soundflow.sfsx` as a named constant next to `elgatoBundleID`. Keep the "contains soundflow" rule for the inner bundle. Update the comment that says the ID isn't confirmed.
- `NSWorkspace.runningApplications` lists accessory and background apps too, so a `--sfheadless` agent should still appear [inferred; check on a Mac].
- Staff answers quit SoundFlow from its menu bar icon ("Click the SF icon up by the clock", "Choose Quit") [read: https://forum.soundflow.org/-13252]. SonicFlow's `app.terminate()` is the polite equivalent [read: repo `App/AppModel.swift:786`]. Whether SoundFlow relaunches itself is unknown.

**Does SoundFlow drive Stream Decks on the free plan? No.** The pricing page's own data says so [read: `__NEXT_DATA__` JSON in https://soundflow.org/pricing/personal, fetched 15 December 2026]:

| Feature | free | avid | ai | pro |
|---|---|---|---|---|
| Stream Decks | false | false | false | true |
| SoundFlow's iOS & Android app | false | false | false | true |
| Keyboard Triggers | true | true | – | true |
| MIDI & OSC Triggers | true | true | – | true |
| 1,700+ pre-built macros for Pro Tools | true | true | – | true |
| Build your own macros / scripts | false | false | false | true |

- So a Pro Tools 2025.10+ user on SoundFlow Free has keyboard, MIDI and OSC triggers, but no Stream Deck [read: table above].
- Avid's page says the same of decks: "DISPLAY YOUR DECKS IN PRO TOOLS (Requires SoundFlow subscription)" [read: search summary of https://www.avid.com/plugins/pro-tools-soundflow; not opened].
- Two cases still hold the device: a user on Pro or a trial, and a user whose earlier setup turned off Elgato's app at login [read: round 21 §1a, SoundFlow's setup "stops Elgato's app starting at boot"].
- Staff after an uninstall: "You'll then need to set up your Stream Deck app again, if it was disabled during the SoundFlow setup process." [read: -13252].
- A free user's SoundFlow keyboard triggers can still clash with SonicFlow's shortcuts [inferred].

**Copy change** for the holder notice (repo `StreamDeckSetup.swift:23`) and the site's "Can I keep SoundFlow installed?":
> SoundFlow drives Stream Decks on its paid plans and trial, not on SoundFlow Free, the plan that comes with Pro Tools. If it's using your Stream Decks, quit it here; you can keep it installed. If SoundFlow's setup turned off Elgato's app at login, you don't need Elgato's app for {{APP_NAME}}.

---

## 2. Pro Tools Freeze and Commit (exact wording)

Source: Pro Tools Reference Guide 2025.10 PDF, extracted with `pdftotext` [read: https://resources.avid.com/SupportFiles/PT/Pro_Tools_Reference_Guide_2025.10.pdf, pp. 1317–1327 and the Track menu list].

**Track menu.** The menu list reads "Freeze (Audio, Auxiliary Input, and Instrument Tracks Only) — Freezes the track." and "Commit — Commits the track." and "Bounce — Opens the Track Bounce dialog." [read: guide, Track menu]. The menu title itself is probably "Freeze" or "Unfreeze" and "Commit…" [inferred; probe it].

**Commit**
- "Choose Track > Commit." / "Right-click a track and choose Commit Tracks." / "Press Option+Shift+C (Mac)" [read: p. 1317].
- A SoundFlow script right-clicks the selected track's title button and picks `'Commit...'` (three dots) [read: https://forum.soundflow.org/-5020, 2021]. That conflicts with the guide's "Commit Tracks". Probe the track-name menu [inferred].
- **Commit Tracks dialog** [read: pp. 1319–1321]:
  - Commit: **Selected Tracks** or **Edit Selection**. "press Command+Up/Down Arrow… to switch between the Commit options."
  - **Consolidate Clips**.
  - Render Automation: **Volume and Mute**, **Pan**.
  - Copy: **Sends**, **Group Assignments**.
  - **Insert After Last Selected Track**.
  - Source Tracks: **Hide and Make Inactive**, **Make Inactive**, **Delete**, **Do Nothing**. "Press Command+Left/Right Arrow… to move through the Source Track options."
  - **Offline**. Then "Click OK."
- **Controls as seen by scripts** [read: -5020]:
  - window `windows.whoseTitle.is('Commit Tracks')`;
  - checkboxes `checkBoxes.whoseTitle.is(…)` with titles "Consolidate Clips", "Volume and Mute", "Pan", "Sends", "Group Assignments", "Insert after last selected track" (lower case in the script), "Offline", set with `checkboxSet`;
  - the two pop-ups have an empty description; they're told apart by position: `popupButtons.whoseDescription.is("").first` is Commit, `.allItems[1]` is Source Tracks;
  - `buttons.whoseTitle.is('OK')`.
  - A 2024 reply: Edit Selection "wont work (menu greyed out) unless a selection is made" [read: -5020].
- The Command+arrow keys let SonicFlow set both pop-ups without finding them [read: p. 1320–1321]. Pressing Command+Down then Command+Up once lands on a known end only if the list doesn't wrap [inferred; test].

**Commit Up To This Insert** [read: p. 1321]
1. "Ensure that Inserts view is shown in either the Edit or Mix window."
2. "Right-click on the insert up to which you want to commit the track and choose Commit Up To This Insert."
3. "Press and hold the Option key… to Commit all tracks up to the selected insert."
4. Configure Commit Tracks, then OK.

**Freeze** [read: pp. 1323–1325]
- "Select one or more tracks and choose Track > Freeze (or Unfreeze)." / Track Freeze icon / "Right-click on the track name and select Freeze (or Unfreeze)."
- "Option-Shift-Click… to freeze all selected tracks. Option-Click… to freeze all audio, Auxiliary Input, and Instrument tracks."
- Auxiliary Output Stems prompt: "Choose Yes to freeze those tracks as well or No to freeze only the source track."
- **Freeze Up To This Insert**: Inserts view shown, then "Right-click on the insert up to which you want to freeze the track and choose Freeze Up To This Insert." Frozen inserts are "italicized and grayed out".
- No Freeze key in the Shortcuts guide [read: round 20].

**Which element to right-click** for "…Up To This Insert": the insert slot. No public script shows it. Try "Insert Assignment X" first, then "Insert selector X" [inferred].

**Versions**
- "Avid has updated its Pro Tools software (latest version is 12.4), bringing the Track Freeze feature" and "build on the previous Pro Tools 12.3 Commit and Track Bounce workflows" (21 December 2015) [read: https://www.sportsvideo.org/2015/12/21/avid-updates-pro-tools-intros-track-freeze-improves-collaboration/].
- **So `pt-freeze`'s `requires: {appVersion: ">=2023.12"}` is stricter than needed** [read: repo `Packs/pro-tools-starter/commands/pt-freeze.js`, `scripts/make-starter-packs.py:397-399`]. Nothing found says 2023.12 changed Freeze [read: round 20]. Use `>=12.4`, or drop the requirement.

---

## 3. Pro Tools send titles: confirmed

- An error dump on the forum lists `"Send selector A"`… `"Send selector D"` and `"Send Assignment A"`… `"Send Assignment D"`, all AXButton, next to `"Insert selector A"` and `"Insert Assignment A"` (20 February 2024) [read: https://forum.soundflow.org/-11920].
- So sends follow the insert pattern: "Send selector X" and "Send Assignment X" [read]. The WORKLOG "Unverified" item for send titles can be closed [read: repo `WORKLOG.md:179-180`].
- A 2025 script opens a new send through the **Assignment** button: `buttons.whoseTitle.is(\`Send Assignment ${sendAssignment}\`).first.popupMenuSelect({ isShift: true, isOption: true, menuPath: ["new track..."] })` [read: https://forum.soundflow.org/-14483, 30 January 2025].
  - Shift+Option applies the choice to all selected tracks [inferred from Pro Tools' Option-Shift rule, round 20 p. 1403].
  - SonicFlow's `trackInsertOrSendSelect` opens "Send selector X" [read: repo `Tests/ScriptAPI/soundflow.test.js:450`]. Both buttons may open the same menu on an empty slot. Add "Send Assignment X" as a fallback [inferred].
- Group titles: "Inserts A-E", "Inserts F-J", "Sends A-E", "Sends F-J" [read: -14483].

---

## 4. Live's Computer MIDI Keyboard

**New this round: it has an Options menu item.** Live 11 and 12 manuals both say: "To turn the computer MIDI keyboard on, activate the Control Bar's Computer MIDI Keyboard button, or enable the "Computer MIDI Keyboard" entry in the Options menu, or use the M shortcut." [read: https://www.ableton.com/en/live-manual/11/routing-and-i-o/ §15.3.2 and …/12/routing-and-i-o/ §17.3.2].
- So a command can read it with `menu.isChecked` on Options > Computer MIDI Keyboard [inferred; `menu.isChecked` exists, repo `Engine/ActionCatalog.swift:60`]. Round 20 found no menu item; this corrects it.

**What stops working**
- Live 12 release notes: "When the Computer MIDI Keyboard is enabled, all hotkeys on the first and home rows are disabled" [read: round 20, RN 12.0].
- Its own keys: the centre letter row plays white keys from C3, the row above plays black keys, Z/X shift octave, C/V change velocity "by intervals of twenty" [read: both manuals].
- Both manuals: it will "steal" keys "assigned to remote-control elements", so "turn the computer MIDI keyboard off when it is not needed" [read].

**How to get the commands back**
- **Live 12:** "shortcuts that use single letters, such as S for soloing tracks, can be accessed when the Computer MIDI Keyboard is enabled by adding Shift, e.g., Shift S" [read: Live 12 manual §17.3.2; also §42.24].
- **Live 11:** neither the shortcut table (§36.21) nor §15.3.2 mentions Shift [read]. Ableton's help article says to turn it off (top right, or M) [read: search summary of https://help.ableton.com/hc/en-us/articles/360000093570; the page returned 403]. So on Live 11 there is no way through but turning it off [inferred].
- **Toggle:** M in both versions [read: L11 §36.21, L12 §42.24]. Pressing M while it's on turns it off, since M is a single letter Live keeps for this [inferred; M is on the bottom row].
- "Computer MIDI Keyboard off by default" when a Set loads [read: search summary of help article 360000040744; page 403].

**Single-letter Mac keys** (Live 12 §42, read this round): Q hot-swap, D drum rack, P compare A/B, A automation, F fade controls, Z/X zoom, W/H fit, K highlight scale, E split notes, B draw, S solo, U fold, R reverse, T audition take lane, C arm, O metronome, M the MIDI keyboard. Live 11 has the same less P, E and O [read: L11 §36].

**Build suggestion** (replaces round 20's "I play notes" setting):
- For each bare-letter command in the Live starter: read Options > Computer MIDI Keyboard.
  - Off: press the letter.
  - On, Live 12: press Shift+letter, except U, where Shift+U is Collapse/Unfold All [read: RN 12.0]. For U, stop with "Turn off the Computer MIDI Keyboard (M) first."
  - On, Live 11: stop with the same message.
- Add a **Computer MIDI keyboard on or off** command (M, or the menu item), with a lit key from the menu tick.
- If the menu can't be read, press the bare letter as now [inferred].

**Also found:** `live-bounce` presses Cmd+B with no version rule [read: repo `scripts/make-starter-packs.py:953`]. "Bounce Track in Place and Bounce to New Track" were added in Live 12.2 [read: https://www.ableton.com/en/release-notes/live-12/, 12.2 notes]. The Live 12 table lists "Bounce to New Track | CmdB" [read: L12 §42]; the Live 11 table has no Cmd+B [read: L11 §36]. Add `requires: {appVersion: ">=12.2"}`.

---

## 5. Site: Logic and Live by job

### 5a. What soundflow.org says (fetched 15 December 2026)
**Logic** [read: https://soundflow.org/integrations/logic-pro]: "over 1400 commands"; a 5x3 deck "featuring over 60 sub-decks"; Instruments and Plugins decks. "Comprehensive Control", in their order:
- menus: "Access to all Logic Pro menu items";
- tracks: "Create Tracks with custom settings", "Configure Track Headers", "Set Track Inputs and Outputs", "Recall Track Presets and Channel Strip settings", "Set region and track colors";
- plug-ins: "Load Instruments, MIDI FX, Plugins, and Sends";
- editing: "Seamless switching between Left, Right, and Command edit tools", "Control over zoom sliders", "Render MIDI Transform Presets";
- printing: "Bounce regions in Place", "Bounce Session or Selection";
- "Customize the Logic Pro Control Bar", "Transport Control".
- Requirements: "An active SoundFlow Cloud Pro subscription", "Logic Pro 10.8 or higher", macOS language English.

**Live** [read: https://soundflow.org/integrations/ableton-live]: "public beta", "over 850 ready-to-use commands", 5x3 deck with "over 35 sub-decks", Device Loader. "Key Features", grouped:
- devices: "Instantly add instruments, audio effects, MIDI effects, or drum racks", "Automatically show/hide plug-in windows";
- performing: "Launch scenes and clips";
- tracks: "Create, mute, solo, arm, and route tracks", "Color tracks, clips, and scenes";
- MIDI: "Edit, transform and generate MIDI";
- navigation: "Navigate and search locators";
- delivery: "Custom export workflows";
- setup: "Persistent custom keyboard mappings–no need for default Live sets or templates", "Customize hard-to-map commands like "Link Tracks"", "Access all Ableton Live menu items", "Transport control".
- Requirements: "SoundFlow 5.10.5+ and an active SoundFlow Pro trial or subscription", "Ableton Live 12.1+ (Standard or Suite recommended)", "MacOS 10.15+", English.

### 5b. How SonicFlow's page builds them today
- `Site/index.html:69` has a hand-written Pro Tools card; `{{DAW_PACKS}}` (line 70) is `packStrip('logic-pro-starter')` + `packStrip('ableton-live-starter')` [read: repo `scripts/build-site.mjs:226-246, 375`].
- `packStrip` lists the first 14 command names alphabetically, then "and N more", then the root deck names [read]. That is the alphabetical list round 21 flagged.
- Proposed change: give `packStrip` a `jobs` string and a `needs` string per pack (in `build-site.mjs`, or as `site.jobs` / `site.needs` in each `pack.json`), keep the count, deck names, "Not yet run…" and "See every command" [inferred].

### 5c. Proposed copy (every command named exists in the pack)
Checked against `Packs/logic-pro-starter/commands` (129 files) and `Packs/ableton-live-starter/commands` (79) [read]. `{{LOGIC_COUNT}}` and `{{LIVE_COUNT}}` are the existing counts.

**Logic Pro card:**
> {{LOGIC_COUNT}}: record with autopunch, count-in and cycle, keep what you just played with Capture as recording, and set the buffer small for tracking or large for mixing; comp with Quick Swipe, open take folders, step through takes, and flatten and merge them; new audio, instrument and MIDI tracks, duplicate, rename, hide and unhide, and track alternatives; track, folder and summing stacks, groups, and track on or off to free the CPU; add any plug-in by name (Logic 11.1 and later), copy and paste channel strip settings, show plug-in windows, and set automation to Off, Read, Touch or Latch on one track or all of them; split, join, crop, shuffle, nudge, quantize, reverse, normalize region gain, and bounce regions or a track in place; add, rename and delete markers and jump between them; track and waveform zoom, with keys that follow your Logic version; screensets 1 to 9; bounce the project, export all tracks, and save as the next version (Mix v12 becomes Mix v13). Decks for tracking, editing and mixing, transport and markers, comping and alternatives, mixing, screensets and plug-ins, and an All commands deck. Not yet run against a real Logic Pro. See every command.
>
> **Needs:** menus in English and Logic's default key commands; Logic 11 or later, and on Logic 11, Settings > Advanced > Enable Complete Features. First ten minutes →

Sources: command names and descriptions [read: pack files, e.g. `logic-insert-plugin.json` "Logic Pro 11.1 and later", `logic-all-automation.js` "Off, Read, Touch or Latch", `logic-screenset.js` "1 to 9", `logic-track-on-off.json` "to free the CPU"]. Needs line [read: `docs/getting-started-logic.md:7-10`].

**Ableton Live card:**
> {{LIVE_COUNT}}: switch between Session and Arrangement, and show the mixer, browser, clip, device and info views; record into the Arrangement or Session, arm and solo tracks, take lanes, the metronome, and launch quantization off, 1 bar or 1/16; stop a track's clips and insert scenes; load any device or plug-in by name, hot-swap, and show plug-in windows; insert audio, MIDI and return tracks, group and ungroup, fold, freeze, and turn tracks 1 to 8 on or off; split, consolidate, crop, reverse, duplicate, cut and insert time, fades, quantize, and grid and snap; set loop and start and end markers, add locators, follow playback and zoom; bounce to a new track, export audio, collect all and save, and save as the next version. Decks for essentials, the Arrangement, Session, mix and views, devices, and an All commands deck. A second pack works through AbletonOSC: transport, scenes, markers by name, and track volume, pan, mute, solo and arm on keys and phone faders that follow Live. Not yet run against a real Live. See every command.
>
> **Needs:** menus in English and Live's default shortcuts; Live 12 (Live 11 works, less a few keys); Use Tab to Move Focus off; the Computer MIDI Keyboard off for letter-key commands. For the OSC pack, AbletonOSC in Live 11 or later. First ten minutes →

Sources: [read: pack files; `live-track-on-off.js` "track 1 to 8"; `live-load-device.json`; `ableton-live-osc/pack.json` "Live 11 and 12 through AbletonOSC"; `aosc-*` names]. Needs line [read: `docs/getting-started-live.md:7-10, 29`]. If build item 2 below lands, change the last Needs clause to "on Live 11, the Computer MIDI Keyboard off for letter-key commands".

**Pro Tools Needs line** (for the hand-written card, same pattern):
> **Needs:** menus in English; Function and Details tool tips on (Settings > Display); Inserts A-E shown for the insert commands. First ten minutes →

[read: `docs/getting-started-pro-tools.md:7-10`]

Each "First ten minutes →" links `docs/getting-started-*.html`, which the site already builds [read: `build-site.mjs:37`].

### 5d. Stale lines found on the way
- `docs/getting-started-logic.md:32`: "Logic 11.1 can add any plug-in from Mix > Search and Add Plug-in… The pack has no command for it yet." The pack has `logic-insert-plugin`, which does exactly that [read: both files].
- `docs/getting-started-live.md:3` says "4 decks"; the pack has 6 root decks (Essentials, Arrangement, Session, Mix and views, Devices, All commands) [read: `Packs/ableton-live-starter/decks`].

---

## 6. SoundFlow news since 11 December 2026 (facts only)

- **Changelog:** newest entry is still **SoundFlow 6.2.4, published July 7, 2026** (Nuendo 15 support, universal `sfcli`/`sfeucon`, lower idle CPU) [read: https://soundflow.org/changelog]. Nothing newer.
- **News page:** four undated items, newest "SoundFlow 6.0 Released" [read: https://soundflow.org/news]. Nothing new.
- **Forum,** threads -19459 to -19468 (the forum front page is script-rendered, so thread pages were read one by one) [read: https://forum.soundflow.org/-194xx]:
  - -19459 (11 Dec): the Action_MetaProgramming answer; covered in round 21.
  - -19462 (13–14 Dec): on **Windows**, the SoundFlow tab inside Pro Tools stays on "SoundFlow is loading your settings". Staff: quit Pro Tools, restart SoundFlow, relaunch. SoundFlow 6.2.4.
  - -19463 (13–14 Dec): a user can't use an AI Pro trial; staff: quit and relaunch SoundFlow.
  - -19465 (14 Dec): titled "school"; no technical content.
  - -19468 (15 Dec): AI assistant "free credits" claim shows "Success!" but nothing arrives. No reply yet.
  - Still active: -19452 Copy to Send on Pro Tools 2026.11.x (a rewritten `openCopyToSendWindow` posted 15 Dec); -19444 "SoundFlow actions are slow and laggy… for complex / large sessions", passed to a script expert on 15 Dec.
  - -19446 (9 Dec, before the window): "Missing scope Action_MetaProgramming" after buying an AI package; same rule as -19459.
  - -19460, -19461, -19464, -19467 return no title (private or removed) [read]. Others are new store-category descriptions.
- Every report in the window shows SoundFlow 6.2.4 [read: thread system info]. Its macOS versions range from 15.5 to 27.2.1 [read: -19452, -19468].

---

## 7. Prioritized build list for round 22

Everything goes in the one free version. Excludes what's built (see the top).

| # | Item | Size | Linux? | Files |
|---|---|---|---|---|
| 1 | **Site: Logic and Live by job, Needs lines** | S/M | Yes: site build, `site.test.js`, `layout.test.js` at 390 px | `scripts/build-site.mjs` (`packStrip`), `Site/index.html:69-70` (PT Needs line), optionally `Packs/*/pack.json` (`site` field) and `scripts/make-starter-packs.py`, `Site/dist/` |
| 2 | **Live letter keys aware of the Computer MIDI Keyboard** | S/M | Yes: pack build, lint, step tests; Mac to confirm the menu tick | `scripts/make-starter-packs.py` (the `lak` letter commands near l. 999), `Packs/ableton-live-starter/`, `docs/getting-started-live.md`, `docs/research/live-key-commands.md` |
| 3 | **Version-rule fixes** | S | Yes: lint, `StepAppVersionsTests` | `make-starter-packs.py:397-399` (`pt-freeze`: `>=12.4` or none), `:953` (`live-bounce`: `>=12.2`), `docs/compatibility.md` (generated) |
| 4 | **SoundFlow: confirmed ID and plan-aware wording** | S | Constant, copy and tests yes; quitting it needs a Mac | `Triggers/StreamDeckSetup.swift` (add `soundFlowBundleID = "org.soundflow.sfsx"`, new detail text), its tests, `Site/index.html` (keep-SoundFlow FAQ), `docs/migration.md`, `WORKLOG.md` Unverified list |
| 5 | **Pro Tools Commit with settings, and Commit or Freeze up to insert N** | M | Script against the simulated Edit window yes; the Commit window and insert right-click need a Mac | `scripts/make-starter-packs.py` (new `pt-commit-to-insert`, `pt-freeze-to-insert`, `pt-commit-settings`), `Packs/pro-tools-starter/`, `Tests/ScriptAPI/soundflow.test.js` |
| 6 | **Probes for Freeze and Commit** | S | No (Mac only); probe list editable on Linux | `Engine/Probes.swift` / the `pt-edit-window` probe: Track menu titles (Freeze/Unfreeze, Commit…), the track-name context menu, an insert's context menu, the Commit Tracks window's controls |
| 7 | **Docs: stale lines** | S | Yes | `docs/getting-started-logic.md:32`, `docs/getting-started-live.md:3` |
| 8 | **Importer: "Send Assignment X" fallback** | S | Yes (`soundflow.test.js`) | the prelude's `trackInsertOrSendSelect` send path |

What each item involves:
1. Replace the alphabetical list with §5c's paragraphs. Keep counts generated. Add the three Needs lines with "First ten minutes" links. Rebuild `dist`.
2. Per letter command: `menu.isChecked` Options > Computer MIDI Keyboard, then branch as in §4. Add "Computer MIDI keyboard on or off" with a lit key. Say on the page that this is untested.
3. Freeze dates from Pro Tools 12.4 (2015); Bounce to New Track from Live 12.2. Both sourced in §2 and §4.
4. Use the confirmed ID; keep the name and "contains soundflow" rules for the nested helper app. Say SoundFlow Free has no Stream Deck support, and that SoundFlow's setup may have turned off Elgato's app at login.
5. Commit settings: inputs for Commit (Selected Tracks / Edit Selection), Source Tracks (the four options), and the six checkboxes, by the titles in §2. Set pop-ups with Command+arrow keys or by position, then OK. "Up to insert N": show Inserts A-E or F-J, right-click insert N, choose "Commit Up To This Insert" or "Freeze Up To This Insert". For Freeze, answer the Auxiliary Output Stems prompt with a Yes/No input.
6. Run before item 5 ships, so the titles are checked in one Mac pass.
7. Two one-line fixes.
8. Low priority. Only if a Mac shows "Send selector X" doesn't open the menu.

---

## 8. Still unverified
- Which bundle (outer or nested `Helpers/SoundFlow.app`) carries `org.soundflow.sfsx`. Check with `mdls -name kMDItemCFBundleIdentifier` on both.
- Whether SoundFlow relaunches after `terminate()`.
- Pro Tools' exact menu titles: "Commit…" vs "Commit", the track-name item "Commit Tracks" vs "Commit...", and which insert control takes the right-click.
- Whether the Commit Tracks Command+arrow keys wrap.
- Whether Live 11's Options menu item has the same title, and whether M toggles it off while it's on.
- Ableton's help articles 360000093570 and 360000040744 (403; only search summaries read).

## Memory
Nothing from the user's memory was used; it has no note that bears on this research.
