# Round 15 research: Save As fields, session menus, decks and surfaces, site

Written 14 December 2026, about 18:10 UTC. Nothing in `/home/user/sonicflow` was changed. Each claim is marked **[read: URL]** or **[inferred]**. "[read: repo]" means read from the SonicFlow source. SonicFlow is free for everyone, forever: nothing here proposes a tier, plan or trial.

Repo state when this was written [read: repo, `git log`]: round 15 commits `1f97729` (pad to digits, For each `iteration`), `0f1d68f` (Pro Tools 1.9.0 Session deck), `e0030f5` (Logic 1.4.0 screensets), `93d3529` (Atom feed; round 14's E7 is also done, in `scripts/build-site.mjs:363`), `c7adee4` (Run setup again, getting-started links) and `4735416` (Next number, Save as next version). Lint already checks bare names in Calculate (`Engine/VariableScope.swift:90`).

---

## 1. Verifying what this round assumed

### 1a. The Save panel's name field: is it "Save As:"?
- **Apple's default is "Save As:".** `NSSavePanel.nameFieldLabel` is "the label text displayed in front of the filename text field", and "The default value of this property is 'Save As:'". [read: https://developer.apple.com/documentation/appkit/nssavepanel/namefieldlabel] Because it's a settable property, an app can change it [read: same page]. Apple's text is localized too [inferred]. SonicFlow already requires English menus.
- **The panel runs out of process.** "In macOS 10.15, the system always displays the Save dialog in a separate process, regardless of whether the app is sandboxed." [read: https://developer.apple.com/documentation/appkit/nssavepanel] Scripts still reach it through the app's AX tree, which the code below shows [read: forum posts below].
- **Code that targets it by that name (May 2026, Sequoia):** `if (value of attribute "AXIdentifier" of sheet 1 of window 1) = "save-panel" then set value of text field "Save As:" of sheet 1 of window 1 to fileName` [read: https://www.macscripter.net/t/gui-scripting-safari-export-as-pdf-dialog/77871].
  - In the same thread, a tester on **macOS Tahoe 26.5 beta 3** got an error, and the poster suspected "Apple changed the order of the GUI elements".
  - `text field 1 of sheet 1 of window 1` worked on Sequoia; nobody reported a Tahoe result for it.
  - A third poster said setting the value directly "did not reliably insert the name" in Safari.
- **SonicFlow's matcher** compares a target's `label` with AXTitle, AXDescription, the title UI element's title or value, and AXHelp (`Actions/Mac/AX.swift:147-152`) [read: repo]. So a field named "Save As:" through either AXDescription or AXTitleUIElement matches. AppleScript's `text field "Save As:"` resolves by the element's name [inferred]. That is the strongest evidence that one of those attributes holds "Save As:" on Sequoia.
- **Verdict:** "Save As:" is Apple's default label and works as a name on Sequoia [read]. It may fail on Tahoe (26.x) [read: one report], and on any app that sets its own `nameFieldLabel` [inferred]. A fallback is needed (build item 1).

### 1b. Pro Tools 2024/2025: File > Save As and its dialog
- **Menu title.** Avid's *Pro Tools Reference Guide 2025.10* (REV B, created 18 October 2025) says: "To save a session with a new name: 1. Choose File > Save As. 2. Type a new name for your session. 3. Click Save." It also gives "Command+Control+S (Mac)… for the Save As command". [read: https://resources.avid.com/SupportFiles/PT/Pro_Tools_Reference_Guide_2025.10.pdf, "Saving the Session File with a New Name"]
  - The shortcuts guide lists "Save As (sessions) or Save As New Version (projects)". [read: https://resources.avid.com/SupportFiles/PT/Pro_Tools_Shortcuts_2025.10.pdf]
  - So `["File", "Save As..."]` is right for sessions. The guide leaves out the ellipsis, and `AX.normalize` treats "…" and "..." as the same [read: repo].
- **History.** A December 2023 script using `'File', 'Save Session As...'` broke after an update ("newer updates have changed the PT menu items") [read: https://forum.soundflow.org/-11541]. SoundFlow staff said "The File menu was slightly changed in Pro Tools 2023.12.0" [read: https://forum.soundflow.org/-11601]. SoundFlow 6.1.0 (5 February 2026) fixed "fileSaveAs Pro Tools action on newer versions of Pro Tools, and add cross language support" (SF-3311) [read: https://soundflow.org/changelog]. Older Pro Tools versions (2022 and earlier) used `["File", "Save As..."]` too [read: https://forum.soundflow.org/-6589].
- **Is it the standard macOS panel?** Yes, as far as the scripts show. They find it as a **window titled "Save"**, not a sheet:
  - its name field is reached with `windows.whoseTitle.is('Save').first … textFields.first.value.value = name`, and its button with `buttons.whoseTitle.is('Save')` [read: -6589, -11541];
  - the window has `splitGroups` (the sidebar) [read: https://forum.soundflow.org/-7440];
  - it has the standard Go to Folder sheet: `windows.whoseTitle.is("Save").first.sheets.first.textFields.whoseValue.is("/")` (January 2026) [read: https://forum.soundflow.org/-17729].

  No forum script looks the field up by "Save As:". They all use the first text field.
- SoundFlow staff: "OS-style dialogs such as Save dialogs are not supported via SFX", so SoundFlow drives this panel through Accessibility as SonicFlow does [read: -17729].
- **Verdict:** the menu is right. The window is standard, titled "Save", and its first text field is the name. Adding `window: "Save"` and an index fallback would make the step much safer [inferred].

### 1c. Logic Pro 11: File > Save As
- Apple's current guide says: "Save the project with a different name or location: In Logic Pro, choose File > Save As. In the Save dialog, enter a new name for the project…", followed by the "Organize my project as:" options. [read: https://support.apple.com/guide/logicpro/save-projects-lgcpce128e82/mac] Its version menu lists 10.7 to 13.0; the default page is the newest guide.
- The 11.0 page itself wasn't readable as text, so "Save As…" in Logic 11 is [inferred] from the current page and round 14's reading. Logic 13 exists by now (13.0 is in the version menu) [read: same page].
- The panel is Apple's own, with an accessory view, so the default "Save As:" label is very likely [inferred].

### 1d. Live 12: "Save Live Set As…"
- The Live 12 shortcuts table: "Save Live Set As… | CtrlShiftS | CmdShiftS" [read: https://www.ableton.com/en/live-manual/12/live-keyboard-shortcuts/].
- The manual: "the Save Live Set As command can store the current Set under a new name or folder" [read: https://www.ableton.com/en/live-manual/12/managing-files-and-sets/].
- So `["File", "Save Live Set As..."]` is right [read].
- **Risk:** whether Live's Save window exposes a text field labelled "Save As:" is unverified. A Keyboard Maestro user (Live 12, macOS Sonoma, October 2024) said Live "doesn't allow you to use system hotkeys while in the Save dialog". Their incremental-save macro read the name from the **window title**, or from "Open Recent Set", not from the field. [read: https://forum.keyboardmaestro.com/t/incremental-save-as/27264]

### 1e. Pro Tools session menus and keys
- **Hide All Floating Windows: title right, but it's a toggle.** "Select or deselect Window > Hide All Floating Windows… Control+Option+Command+W… to hide or show all floating windows." [read: Reference Guide 2025.10, "Hiding All Floating Windows"]
  - `pt-hide-floating` clicks it every time, so a second press **shows** the windows again [inferred].
  - Fix: wrap it in `flow.if not menu.isChecked`, as `pt-loop` does (`scripts/make-starter-packs.py:68`) [read: repo]. Or call it "Floating windows on or off" and give it a state watch.
- **Move To New Folder:** the guide spells it "Track > Move To New Folder", Command+Option+Shift+N. Then "In the resulting Move To New Folder dialog… Select Basic Folder or Routing Folder… Name the new Folder track. Click Create." [read: Reference Guide 2025.10, p. 383]
  - SonicFlow's description ("Moves the selected tracks into a new folder track") leaves out the dialog [read: repo `make-starter-packs.py:248`].
  - The key is right [read].
- **Commit:** "Choose Track > Commit… Press Option+Shift+C… Configure the resulting Commit Tracks dialog… Click OK." [read: Reference Guide 2025.10, "Commit Tracks"] SonicFlow's description already mentions the dialog [read: repo].
- **Scroll to Track** Cmd+Opt+F [read: shortcuts PDF]. "The Scroll To Track dialog lets you type the name of the track" [read: Reference Guide].
- **Batch Rename selected Clips** Control+Shift+R [read: shortcuts PDF, Clip List].
- **Window configurations:**
  - "press Period (.), the number of the Window Configuration (1–99), and then Asterisk (*)" on the numeric keypad; "Period (.), 0, and then Asterisk (*)" undoes the last recall [read: Reference Guide, "Recalling Window Configurations"];
  - also **Window > Configurations** lists them [read: same];
  - a menu fallback would help a Mac with no keypad if synthesized keypad codes ever fail [inferred].

### 1f. Logic screensets by number key (Logic 11)
- The **Logic 11.0** key command table, read today: "Recall Screenset 1 … 9" are on 1 to 9, and "Recall Screenset 1x … 9x" on Control-1 to Control-9 [read: https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/11.0/mac].
- **Caveat:** that table puts the same glyph (𝍖) before both "Recall Screenset 1" and "Go to Marker Number 1", and before "Stop 𝍖 0". Both can't share one key, so the glyph can't say which keys are on the numeric keypad [read: same page; inferred].
  - SonicFlow's split, screensets on the main number keys and markers on the keypad (`make-starter-packs.py:545,566`), matches long-standing Logic behaviour [inferred]. Apple's older page says "Type the number of the screenset (1 to 9)", "using only the 1 to 9 computer keys" [read: https://help.apple.com/logicpro/mac/10.4.5/en.lproj/lgcp9bbbcb23.html].
  - Round 14 read "press any numeric key except 0" on the current page.
- Two-digit screensets: older guides say Control with the first digit [read: 10.4.5 page], and round 14 read "Shift" on the current page. SonicFlow only does 1 to 9, so it isn't affected [read: repo].

---

## 2. Stream Deck and phone or tablet gaps (SoundFlow vs SonicFlow)

What SonicFlow has [read: repo, `docs/user-guide.md` "Decks" and "Phones and tablets"]:
- **Decks:** keys with icons, sub-decks with Back, state rules, app and window decks, Choose on the Stream Deck, Plus dials, Pedal, Identify and brightness.
- **Phones:** decks as tabs, plus designed surfaces with buttons, faders, XY pads, text fields, labels, images and groups.
- **Devices:** `Triggers/StreamDeckProtocol.swift:26-35` lists original v1 and v2, MK.2 (0x0080), Mini (two models), XL (two models), + and Pedal.

The five most useful gaps:

1. **Phones don't follow the app in front (M).**
   - SoundFlow shows a deck on a phone or tablet when an app activates, with an Application Trigger on an "Open Deck (Show on Device)" macro [read: https://soundflow.org/docs/decks/mobile-devices].
   - Its phone app opens on a Home grid of decks and surfaces, and "Decks can now be hidden from the Home Screen on mobile devices" (5.1.10) [read: https://soundflow.org/changelog].
   - SonicFlow sends phones every top-level deck from every pack as a tab, sorted by file name. `activeDeckID` is simply the first deck (`Core/Workspace.swift:442-478`), so phones never switch with the app [read: repo]. With three starters installed, that's a long tab bar [inferred].
   - Fix:
     - send the front app's default deck as `activeDeckID`, which phones follow until the user taps a tab;
     - add a per-deck `phones: false` flag, or show only the front app's decks plus "All".
   - Files: `Core/Workspace.swift`, `Server/SurfaceServer.swift`, `Surfaces/src/app.ts`, `Engine/Models.swift`, `App/Decks/DecksScreen.swift`, `Tests/Surface/e2e.js`.
2. **Newer Stream Deck hardware (S).**
   - SoundFlow supports the "Stream Deck mk2 Scissor" and the "Stream Deck 5x3 Module" [read: https://soundflow.org/docs/getting-started/install-soundflow/system-requirements]. Both were added in 5.10.7, July 2025 [read: changelog].
   - SonicFlow lists neither, so a new MK.2 may not be recognised at all [read: repo; inferred].
   - The MIT python-elgato-streamdeck library treats MK.2 Scissor `0x00A5` and MK.2 Module `0x00B9` as `StreamDeckOriginalV2`. It treats Mini Module `0x00B8` and Mini Discord `0x00B3` as Mini, and XL Module `0x00BA` as XL. [read: https://raw.githubusercontent.com/abcminiuser/python-elgato-streamdeck/master/src/StreamDeck/DeviceManager.py and …/ProductIDs.py]
   - So these are table rows, not new protocols [inferred]. Neo (`0x009A`), Studio (`0x00AA`) and + XL (`0x00C6`) aren't supported by SoundFlow either [read: system requirements], so they're not gaps.
   - Files: `Triggers/StreamDeckProtocol.swift`, `Tests/TriggersTests/TriggersTests.swift`, the Site FAQ and comparison row.
3. **Decks and surfaces in a window on the Mac screen (M).**
   - SoundFlow: "Decks can be displayed on … your Mac's computer screen", and a Surface "can also be displayed on your Mac's computer screen" [read: https://soundflow.org/docs/glossary].
   - In SoundFlow 6, panels "detach them into floating windows which can be placed on another screen" [read: https://www.soundonsound.com/reviews/soundflow-6]. A named user runs "SoundFlow Surfaces on my 2nd monitor" [read: https://soundflow.org home].
   - SonicFlow's floating strip is a list of commands, not a deck grid (`App/Compact/CompactViews.swift:267-290`), and surfaces are phone-only [read: repo].
   - Cheapest route: a floating `NSPanel` with a `WKWebView` that loads the same phone page from the local server, paired automatically. That reuses every surface feature and its e2e tests [inferred].
   - Files: `App/Compact/`, `App/AppModel.swift`, `Server/`.
4. **Data-driven keys: tables and dynamic decks (L).**
   - SoundFlow surfaces have Tables (5.5.0, "Border Radius property for Tables") [read: changelog].
   - Dynamic decks render keys from data and can subscribe to cloud data (5.1.0, 5.4.1) [read: changelog].
   - SonicFlow's site already says "No tables yet" [read: Site/index.html].
   - A first step: a "deck from a list" key source, such as markers from a `state` key or tracks from a script, one key per item, with paging. It would make Go to marker and track select scale past fixed presets [inferred].
   - Files: `Engine/Models.swift`, `Core/Workspace.swift`, `Triggers/` (rendering), `Surfaces/src/app.ts`, `App/Decks/`.
5. **Icons from the clipboard and from apps (S/M).**
   - SoundFlow's deck designer: "click on the icon box and choose 'Paste from Clipboard'" after a screenshot, and "Set icon from Clipboard" with an app icon copied from Finder's Info window [read: https://soundflow.org/docs/decks/designing-decks].
   - SonicFlow takes SF Symbols, emoji or library image paths. The icon picker is still on the carried list [read: repo, WORKLOG].
   - Pasting would save the image into the library's icons folder and set `icon` [inferred].
   - Files: `App/Decks/DecksScreen.swift`, `App/Decks/SurfaceDesigner.swift`, `Core/Library` helpers.

Also seen, smaller:
- **Devices matched by name** rather than serial number, "easier to travel with your setup" (5.8.0) [read: changelog]. SonicFlow keys Starts on by serial [read: user guide]. S.
- **Add to Deck** and pinning [read: SoundFlow docs]. SonicFlow already has "Add to deck" in the library (`App/Library/LibraryScreen.swift:361`) [read: repo], so not a gap.
- SoundFlow's Stream Deck power and KVM advice [read: https://soundflow.org/docs/help/stream-deck] is already in `docs/known-issues.md:53` [read: repo].

---

## 3. Marketing site: edits to `Site/index.html`

soundflow.org's home page hasn't changed since round 14. It still has:
- the 6.1 and 6.0 news cards;
- "Create more. Click less.";
- a 30-day-trial CTA;
- four named testimonials;
- "More than macros".

[read: https://soundflow.org, diffed against round 14's copy] Nothing new to answer. The edits below keep SonicFlow's pages honest and up to date with this round's work.

**Strings `Tests/Site/site.test.js` asserts (none of these edits touch them):**
- present: `Not released yet · will need macOS 14 or later`, `See what's built`, `href="changelog.html"`, `Yes, for everyone, forever`, `Free forever, no tiers`, `Free for macOS · pre-release`, `href="check.html"`, `To be published at release`, `the license is being chosen`, `href="docs/getting-started-{pro-tools,logic,live}.html"`, `href="changelog.xml"` with `application/atom+xml`, `id="switch"`, `id="faq"`;
- absent: `Download for Mac`, `View on GitHub`, `open source under`, `notarized by Apple`, `Apple silicon and Intel`, and **no "open source" anywhere** (case-insensitive);
- no `src`/`href` to other hosts except soundflow.org, example.org and the site.

[read: repo]

**F1. The Pro Tools pack card lists this round's commands.**
- Current: `…edit modes and tools, track height and track view. Decks for tracking, editing, mixing, delivery, inserts, tools, the Stream Deck&nbsp;+ and the Stream Deck Pedal, and a tracking layout for phones.`
- Proposed: `…edit modes and tools, track height and track view, save as the next version (Mix v12 becomes Mix v13), hide floating windows, move tracks to a new folder, commit, and window configurations. Decks for tracking, editing, mixing, delivery, inserts, tools, the session, the Stream Deck&nbsp;+ and the Stream Deck Pedal, and a tracking layout for phones.`

**F2. Say what "follow you" means on phones** ("Decks that follow you" card).
- Current: `Decks change with the app and window in front.`
- Proposed: `On a Stream Deck, decks change with the app and window in front. Phones show each deck as a tab, and a Show deck step can switch them.`
- Revert this once gap 1 is built.

**F3. Credit the new number steps** (comparison row "Counting and sums", SonicFlow cell).
- Current: `A Calculate step in the macro editor (+ − × ÷, round, min, max, clamp), and scripts for more`
- Proposed: `A Calculate step in the macro editor (+ − × ÷, round, min, max, clamp, pad to digits) and a Next number step (Mix v12 becomes Mix v13); scripts for more`

**F4. Make the SonicFlow side of "Stream Deck and phones" as specific as SoundFlow's.**
- Current: `Included; phones use a browser page on your Wi-Fi`
- Proposed: `Original, MK.2, XL, Mini, + and Pedal, written from the device protocol and not yet tried on hardware; not yet the scissor-key MK.2 or the Modules. Phones and tablets use a browser page on your Wi-Fi, with nothing to install`
- Drop "not yet the scissor-key MK.2 or the Modules" when build item 2 lands.

**F5. FAQ "Which Stream Decks work?": the same honesty.**
- Current: `There's no Neo, Studio or Stream Deck + XL support yet.`
- Proposed: `There's no Neo, Studio, Stream Deck + XL, Module or scissor-key MK.2 support yet.`
- After build item 2: `Written for the original, MK.2 (including the scissor-key model), XL, Mini, the Modules, Stream Deck + and Pedal…` and `There's no Neo, Studio or Stream Deck + XL support yet.`

---

## 4. Prioritized build list for round 16

What's left of round 14's list [read: docs/research/round14…md §5, repo]:
- item 3 (`ui.popUpFind`) and item 4 (plug-in commands);
- item 5 (buffer size);
- from item 6: Select Unused Clips and Clear Clip Gain;
- from item 8: Playback Engine as a first command, and Stop and Pause keys on Permissions;
- item 11 (home decks with sub-decks) and item 12 (carried).

1. **Harden Save as next version (S).**
   - Give the name field a fallback: `{"role": "textField", "label": "Save As:"}`, then the first text field of a window titled "Save" (Pro Tools), then the first text field of a sheet (Logic and Live). This needs alternatives in `wait.element` and `ui.getValue`, or a `ui.find` with a list.
   - Read the value back after `ui.setValue`. If it differs, select all and type.
   - For Live, take the name from the window title when no field is found.
   - Files: `scripts/make-starter-packs.py` (`SAVE_FIELD`, `save_next`), `Actions/Mac/AX.swift` or `Actions/PortableActions.swift`, `Tests/`.
2. **Stream Deck MK.2 Scissor and the Modules (S).**
   - Add `0x00A5` and `0x00B9` as MK.2, `0x00B8` and `0x00B3` as Mini, and `0x00BA` as XL. Check the Modules' rotation against the python library's classes first.
   - Files: `Triggers/StreamDeckProtocol.swift`, `Tests/TriggersTests/TriggersTests.swift`, Site F4/F5, `docs/user-guide.md`.
3. **Pro Tools session fixes (S).**
   - `pt-hide-floating`: run only when `menu.isChecked ["Window","Hide All Floating Windows"]` is false, or rename it to a toggle with a state watch.
   - `pt-move-to-folder`: say a dialog opens (Type, name, Create).
   - Add Select Unused Clips (Cmd+Shift+U) and Clear Clip Gain (Ctrl+Shift+B), marked destructive.
   - Window configurations: add a fallback through Window > Configurations.
   - Files: `scripts/make-starter-packs.py`, `Packs/pro-tools-starter/`.
4. **Phones follow the front app (M).** Gap 1. Files: `Core/Workspace.swift`, `Server/SurfaceServer.swift`, `Surfaces/src/app.ts`, `Engine/Models.swift`, `App/Decks/DecksScreen.swift`, `Tests/Surface/e2e.js`.
5. **Plug-in menus with `ui.popUpFind` (M).** Carried: exact paths, then the menu tree, then a "search…" item, plus Pro Tools' "change the existing insert?" dialog. Files: `Actions/Mac/`, `Engine/MenuMatch.swift`.
6. **Insert-any-plug-in commands and a Plugins deck per DAW (M).**
   - Carried: Pro Tools slots A to J; Logic Mix > Search and Add Plug-in (Ctrl-Cmd-P); Live Cmd+F.
   - Files: `scripts/make-starter-packs.py`, `Packs/*/decks`.
7. **Buffer size: Tracking 64 and Mixing 1024 (S).** Carried: Pro Tools Setup > Playback Engine…, Logic I/O Buffer Size, Live Audio settings. Each one checks its target the first time before it changes anything. File: `scripts/make-starter-packs.py`.
8. **Setup touches left (S).**
   - Playback Engine as a confirm-only Pro Tools first command.
   - Stop and Pause keys shown on the Permissions step.
   - Files: `Engine/FirstCommand.swift`, `Tests/EngineTests/FirstCommandTests.swift`, `App/Onboarding/Onboarding.swift`.
9. **Decks and surfaces in a Mac window (M).** Gap 3, through a `WKWebView` panel on the local phone page. Files: `App/Compact/`, `App/AppModel.swift`, `Server/`.
10. **Site edits F1–F5 (S).** File: `Site/index.html`. Re-run `node Tests/Site/site.test.js` and the 390px layout test.
11. **Icon from the clipboard or an app, plus the icon picker (S/M).** Gap 5 and the carried picker. Files: `App/Decks/DecksScreen.swift`, `App/Decks/SurfaceDesigner.swift`.
12. **Still carried (L):**
    - home decks with sub-decks (M);
    - data-driven decks and tables (gap 4);
    - surface variables and presets;
    - `sf.surfaces` compatibility;
    - Live 12 Shift+letter keys;
    - the Live view check;
    - Logic keys by version;
    - copying inserts and sends, AudioSuite by name, and Freeze;
    - devices matched by name;
    - the real-Mac pass and universal build.

---

## 5. Unverified

- **Save panel on macOS 26 Tahoe:** the field's name and element order there. One beta-3 report of failure [read: macscripter 77871], nothing on 26.x releases.
- **Whether AX exposes "Save As:"** as AXDescription or through AXTitleUIElement on Sonoma (macOS 14). Only Sequoia AppleScript evidence was found. No Accessibility Inspector write-up or Apple page names the attribute.
- **Whether Pro Tools, Logic or Live change `nameFieldLabel`.** No source either way.
- **Whether the name field's value includes the extension** (".ptx", ".logicx", ".als"), and whether "Hide extension" changes that. Next number keeps an extension, so either should work [read: CHANGELOG], but the case isn't tested.
- **Live 12's Save window:** whether it's a standard NSSavePanel and whether its name field is reachable by AX at all [read: KM thread only hints at a modal loop].
- **The exact Pro Tools 2025.10 menu string:** "Save As…" with an ellipsis is inferred. Avid's guide writes "File > Save As" [read]. What 2023.12 changed in the File menu isn't documented by Avid; Avid's What's New page returned 403.
- **Logic 11's own "Save projects" page** wasn't readable as text, so "Save As…" in Logic 11 is inferred from the current guide.
- **Logic screensets:** the 11.0 table's glyph doesn't say main keys or keypad. That screensets are on the main number keys in Logic 11 is from older pages and convention.
- **Logic two-digit screensets:** Control (10.4.5 page) or Shift (round 14's reading of the current page).
- **Stream Deck Module rotation and image format** for `0x00B8`, `0x00B9` and `0x00BA`: only inferred from the python library's class mapping. No hardware was tried.
- **SoundFlow's Neo support:** the changelog says "basic Stream Deck Neo support (no touch display yet)" in 5.8.0, but the system requirements page says Neo is "not currently supported" [read both]. The site follows the requirements page.
- **SoundFlow's mobile app in 2025–2026:** no App Store version history was found, so surface features added only to the phone app may be missing above.
- **Whether keypad key codes** for window configurations work on a Mac without a numeric keypad.
