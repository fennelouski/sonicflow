# Round 12 comparison: command editor, first hour, site, missing utilities

Research on 14 December 2026 from SoundFlow's public pages, plus a read of the SonicFlow tree (`WORKLOG.md` through Round 11, `README.md`, `docs/user-guide.md`, `docs/script-api.md`, `docs/actions.md`, `Site/index.html`, `App/Library`, `App/Onboarding`, `Engine`, `ScriptAPI`, `Packs`). Nothing was signed up for, downloaded or installed. forum.soundflow.org pages render client-side and came back empty ("No internet connection"), so forum content comes only from search-result summaries and is marked unverified. SonicFlow is free for everyone, forever. Nothing here proposes tiers, and SoundFlow's plans appear only as facts.

---

## 1. Findings by area

### 1.1 Command editor and building macros

**What SoundFlow does (read directly unless marked)**

- **Making a macro.** New > Macro inside a package. In the Macro Editor you click **Add Action**, then browse by category ("User Interface" > "Menus and Popup Menus") or type in a search field ("Menu Click" finds "Click Menu Item"). Menu paths are typed one level at a time and must match the app's spelling exactly. **Run Macro** sits in the editor header. Triggers sit above the editor: **New trigger** > Keyboard Trigger > **RECORD**, with "When these apps are focused". Source: https://soundflow.org/docs/macros/create-your-first-macro
- **Advanced editing** (https://soundflow.org/docs/macros/advanced-macro-editing):
  - a gear icon for advanced properties;
  - **Reset** a property to its default;
  - a toggle on each action that disables it;
  - **Duplicate**;
  - **return values** shown as a yellow variable name that you *drag* into another action's field;
  - **Copy as JavaScript** per action, and **Convert to Script** for the whole macro;
  - after **Pick**, you can switch to a "static" UI path ("4. Text Field" rather than "2nd Text Field "100"");
  - hold Cmd during Pick to keep picking through popup menus.
- **Finding actions.** Since 5.4.7 the Add Action dialog has action documentation, property tooltips and tooltips in the list. 5.5.0 added documentation comments on script actions and properties. 5.0.4 added drag-and-drop of commands into the Macro Editor. 4.3.1 added **Go to command** on run-command actions. Source: https://soundflow.org/changelog
- **Script editor.**
  - Completion: type `sf.` and each keystroke narrows the list. Completion also walks UI elements (blue icons) and the actions on them (purple icons). Enter then F2 inside `{}` shows an action's arguments. Typing `{` closes the brace. Invalid code gets a red underline, and hovering shows the error, such as a type mismatch. Source: https://soundflow.org/docs/how-to/custom-commands/using-code-completion
  - **Pick** in the code editor inserts an element path. Source: https://soundflow.org/docs/how-to/custom-commands/pick-ui-elements
  - From the changelog: Monaco-based; Cmd-click goes to a definition (5.6.0); `require` for shared code (5.6.1/5.7.0); "Code Search" / "Search in Code" across scripts (3.2.0, 5.0.10); Cmd-K command search (5.0.4); per-script documentation (6.0.9 fix); `elementDebug` to dump a UI hierarchy (4.2.6); `sf.engine.formatError` (5.8.0). Source: https://soundflow.org/changelog
  - Docs gaps: a 2022 forum reply called the official docs thin and recommended building macros and then using Convert to Script. Editor shortcuts were only listed in a right-click command palette (search summaries of forum threads -128 and -8862; **unverified**).
- **Errors in scripts.** try/catch, an error callback as the second argument, or a string as the second argument to set the failure message. `throw 0` stops silently. Source: https://soundflow.org/docs/how-to/custom-commands/error-handling
- **Logs and help.**
  - A log page with a new UI in 3.3.0, and objects passed to `log()` are serialized (4.1.0). Source: changelog.
  - Help: a red **Need help** button or F1 creates a forum thread in "Macro and Script Help" with the macro or script uploaded. **Help/Issue** sends logs and system information to support. A weekly Zoom hangout runs Wednesdays at 11am PT. Source: https://soundflow.org/docs/help
- **Templates and presets.**
  - Command Templates read typed properties through `event.props`. The doc lists about 28 property types: String, String[], Boolean, Int32/Int64/Short/Byte/Double/Float/UInt64, Path/AppPath, PointF, User-Defined Enum, Callback Function, and AX element types such as AxPtTrackHeader, AxPtAudioSuiteWindow, AxDeck and AxStreamDeckDevice.
  - Factory Presets and My Presets, nested preset folders, and "Make Editable Copy".
  - Source: https://soundflow.org/docs/how-to/custom-commands/command-templates
  - From the changelog: custom object types and lists of them, a command property type (5.8.0), an "Advanced" property group (5.9.0), and pinned presets (6.0.7).
- **Flows** (SoundFlow 6): interactive multi-step processes and tutorials with progress bars, shown in the Pro Tools panel. The named Flows are Session Assistant, Select the Best Mic, Bounce Factory, Stream Deck Setup, Upload to Cloud and Cloud Marker Importer. Sources: https://soundflow.org/integrations/pro-tools and the changelog (5.8.0, "progress bar in flows").

**What SonicFlow has (from the code and docs)**

- **Macro editor** (`App/Library/MacroEditor.swift`):
  - **Add step** opens `ActionPicker`: fuzzy search over group, title, summary and name, with grouped results that show only title and summary;
  - per-step Duplicate, Delete, **Copy as script**, disable (`Step.disabled`), retries, optional and **Save as**;
  - If, Repeat, For each and Try blocks;
  - Pick on screen, the UI inspector (Copy as step or script), Dry run, Step through, and the Test menu (Make a script copy, Add to deck, Add keyboard shortcut).
- **Script editor** (`App/Library/CommandParts.swift`, `App/Library/CodeEditor.swift`, `Engine/ScriptCompletion.swift`):
  - completion from `automation.d.ts` and a signature hint line;
  - **Check**, an **Insert** menu of 13 snippets (`Engine/ScriptSnippets.swift`) and "Click the control under the pointer";
  - a console with the last run's steps, and Stop;
  - lint in the CLI.
- **Inputs and presets**: input types are text, number, choice, bool and file (`Engine/Command.swift:111`). Presets are covered, along with My presets for locked commands.

**Gaps, most useful first**

1. **No help inside the action picker.** The picker shows a one-line summary. Settings, defaults, dry-run behaviour and an example exist only in `docs/actions.md`. SoundFlow puts documentation and property tooltips in Add Action.
2. **No variable picker.** `Save as` names and `{{name}}` must be typed from memory, and nothing lists trigger variables (`{{triggerFile}}`, `{{dialSteps}}`, `{{midiValue}}`, `{{surfaceX}}`…) where you type them. Lint doesn't flag a `{{name}}` that nothing sets. SoundFlow lets you drag a return value into a field.
3. **No starting points.** New macro and New script open blank. SoundFlow users start from 1,700+ commands or store templates. SonicFlow has 278 pack commands, but nothing says "start from this pattern for this app".
4. **No search inside commands.** Library search covers name, tags and app (`Engine/Library.swift:476`), not script source, menu paths or labels. SoundFlow has had "Search in Code" since 3.2. This matters most after a DAW update renames a menu item: "which of my commands click Bounce Mix…?"
5. **No custom failure message on a macro step.** SoundFlow scripts take one as a string second argument. SonicFlow's compat layer already honours that (`ScriptAPI/SoundFlowCompat.swift:27`), but native steps can't say "Select a track first".
6. **No Run this step or Run from here.** Step through always starts at step 1. This is not a SoundFlow feature; it fills the debugging gap around Step through.
7. **No shared code between scripts** (`require`). This is lower priority, and JavaScriptCore only runs on a Mac.
8. **Inputs lack a "command" type and an "Advanced" group.** Lower priority.

Where SonicFlow is ahead: dry run, step through, plain-language failures that name the step, run screenshots, and lint with "Did you mean". SoundFlow sends users to the forum to debug.

### 1.2 Onboarding and the first hour (Logic and Live)

**SoundFlow, Logic Pro** (https://soundflow.org/docs/getting-started/logic-pro):

1. Sign up, verify the email, answer a questionnaire, then **Start Free 30-day Trial Now**.
2. Download the installer from the account page, grant Accessibility, sign in from the menu bar.
3. The Quick Start Guide lists global shortcuts (Ctrl-F1 opens the editor).
4. Choose integrations (untick everything but Logic), then pick a phone and install the companion app.
5. You get a Finder deck and **"My Logic Deck"**, a copy of the official deck "with hundreds of commands and icons". Pick your device and click **Show Deck**.
6. Work through the **Get Started with SoundFlow** checklist, starting with the **Intro Tour**.
7. Videos cover the **Plugin Loader**, the **Instrument Loader** and building a macro with the Logic package.

The integration page lists 1,400+ commands, a 5×3 deck with 60+ sub-decks, "Logic Pro Instruments" and a "Plugins Deck". It needs Logic 10.8+, an English macOS and Cloud Pro. Source: https://soundflow.org/integrations/logic-pro

**SoundFlow, Ableton Live** (https://soundflow.org/docs/getting-started/ableton-live, https://soundflow.org/integrations/ableton-live):

1. Same signup and trial; the Quick Start adds no Live content.
2. Install the Live integration (public beta) from the Store.
3. In Live > Settings > Link, Tempo & MIDI, set a Control Surface slot to **SoundFlow Control Surface**, with input "SoundFlow Ableton Output" and output "SoundFlow Ableton Input".
4. Show **"Ableton - Main Deck - 5x3"** (35+ sub-decks).

Features: 850+ commands, a **Device Loader** (instruments, effects, drum racks), scene and clip launch, colours, MIDI transforms, show and hide plug-in windows, all menu items. It needs Live 12.1+ and an English system.

**SonicFlow today**

- Welcome, Permissions, Setup (pick DAWs and starter packs, design, devices, pair a phone in place), then a tour: first two-step macro, Check my DAW, show the DAW's deck on the device. Help adds a self-ticking Get started checklist (`App/Onboarding/Onboarding.swift`, `Engine/GetStarted.swift`). There is no account, trial or download wall.
- **Logic and Live specifics found in the code:**
  - **Check my DAW verifies almost nothing for Logic or Live.**
    - Logic: 111 of 113 steps are `keys.press` and only 2 are `menu.click` (Edit > Bounce or Join > Join; Window > Open Mixer).
    - Live: 74 `keys.press` steps and 2 `menu.click` (Create > Add Locator; File > Collect All and Save).
    - Key presses aren't dry-run-aware, so "found" for these commands means "not checked". Users who changed Logic key commands get silent wrong actions.
  - **Live has no first-command items.** `Engine/FirstCommand.swift:18` lists safe items for Finder, Pro Tools and Logic only, so Live users are offered Finder alone.
  - **No Logic 11 "Enable Complete Features" note.** On Logic 11 it's off by default and hides Autopunch, Quick Swipe Comping, take colouring and similar (Settings > Advanced). Logic 12 reportedly always has it on. The starter pack has `logic-autopunch`, `logic-quick-swipe` and take-folder commands. `Engine/SetupCheck.swift` has notes for Pro Tools and Live but none for Logic. Sources: https://online.berklee.edu/help/en_US/logic/1617594-how-to-turn-on-complete-features-in-logic-pro and https://discussions.apple.com/thread/256269832 (the Logic 12 claim is from community posts, **unverified**).
  - **Deck coverage.** The Logic decks hold 69 keys for 116 commands, and Live's 57 keys for 77. There is no home deck with sub-decks that reaches every command, as SoundFlow's "60+ sub-decks" does.
  - **No Logic or Live phone surface.** Only Pro Tools has one, `pt-tracking-phone`.
  - **No per-DAW getting-started doc.** SoundFlow has one per DAW. SonicFlow's docs list (`scripts/build-site.mjs:35`) has none.
  - **No deep Live link.** SoundFlow installs a Live control surface. SonicFlow only presses keys. AbletonOSC is an MIT-licensed Live 11+ remote script: OSC in on port 11000, replies on 11001, transport, track arm/mute/solo/volume, clip and scene launch, and listeners for state. It would give SonicFlow that depth through its existing `osc.send` and OSC listener. Source: https://github.com/ideoforms/AbletonOSC. Device loading isn't documented there.
  - SonicFlow already makes a virtual MIDI source (`Actions/Mac/MacActions.swift:486`), so surface faders could drive Live's MIDI Map (Cmd-M) or Logic's Learn assignment. Whether Live lists it as a Remote input is **unverified**.

### 1.3 Marketing site

**soundflow.org home** (https://soundflow.org):

- The hero reads "Create more. Click less." / "Have SoundFlow do the boring work for you", with **Get 30 days for free** and **Download now (macOS)**. Release-news cards sit above it.
- Logos follow (Starz, NBC Universal, Spotify, Apple…), then blocks: "Deep Stream Deck integration", "Design your own touch surfaces", "Automate your work with easy macros" (drag-and-drop actions), "With programmable knobs", an integrations grid, "Work like the pros" (artists), social videos ("Print Mixes & Upload Files While You Sleep", Bounce Factory), and "Join the revolution".
- **Features at a glance ("More than macros")**: Stream Deck, a JavaScript scripting engine, cloud sharing, deep DAW integration, advanced triggers, multi-step macros, voice, community and support.
- Testimonials stress time saved: Andrew Scheps "runs scripts hundreds of times a day", and Chris Shaw "saves one or two work days per mix project".
- Docs are organised per DAW ("Getting started with Logic Pro / Ableton Live / Pro Tools") with a YouTube playlist (https://soundflow.org/docs).

**What SonicFlow's page under-sells or lacks**

1. **Making your own.** The one card says only "Drag actions into a list, and point at the button or menu you want on screen". It doesn't mention dry run, step through, Copy as script, the variable `Save as`, or the script editor's suggestions, Check, console and lint. Those are SonicFlow's strongest answer to the most common SoundFlow complaint ("feels like programming", "hard to discover the API"; `docs/research/soundflow-comparison.md`).
2. **The comparison table has no rows on building and debugging commands**, where SonicFlow has a sourced advantage (dry run and plain failures, against a forum thread with F1).
3. **No first-hour promise per DAW.** Logic and Live users get only an FAQ answer. Nothing says what works on day one, what settings matter (Logic 11 Complete Features, default key commands), or that the commands press default keys.
4. **"Do I need to code?"** is not answered, though it's the top objection.
5. **How it works** stops at "put a command on a key". It never shows the setup step that builds your first macro.

### 1.4 Utilities SoundFlow users lean on that SonicFlow lacks

The "Most Popular" order of the store (https://www.soundflow.org/store/popular), first 30 read directly. Checked against `Packs/`:

| SoundFlow (popular rank) | What it does | SonicFlow |
|---|---|---|
| 1 Scheps Bounce Factory; 12 Auto Offline Stem Bounce; 26 Bounce Tracks | Batch mix and stem bounces with naming | Partly: `pt-print-mix`, `pt-print-stems`, `pt-alt-versions` (forEach over buses) |
| **2 Track Data Utilities** (Chris Shaw) | Copy inserts, sends and other data from one track to others; mono to stereo | **None** |
| **3 Teezio's Plugin Loader; 10 Insert Plugin On Next Free Slot (Intelligent)**; Logic "Plugins Deck" and "Instrument Loader"; Live "Device Loader" | Load any plug-in by name on the next free slot, matching channel width | **None generic**: only hard-coded `pt-insert-eq3` and `pt-insert-dyn3` (A–E only) and `live-hot-swap` |
| 7 AudioSuite (Nick Leyers); 20 Pro Tools AudioSuite | One template: open any AudioSuite plug-in by name, set the mode, render | Only invert, normalize and reverse |
| 16 Commit and Freeze (Scheps) | Commit or freeze selected tracks up to a chosen insert | **None**, carried since round 8 |
| 4 Notes; 9 Pro Tools Preference Manager | Session notes with marker export; save and recall Pro Tools settings | None (lower priority) |
| 21 Insert & Send Cycle / Toggle / Bypass | Step through inserts and sends | Partly: open and bypass insert 1–10 |
| 25 Clip Gain Utilities | Clip gain by set amounts | Yes: `pt-clip-gain-up` / `-down` |

**The plug-in loader is the clearest whole-category gap across all three DAWs.** It's ranked 3 and 10 for Pro Tools, and is a named headline feature of both the Logic and Live integrations. Track Data Utilities (ranked 2) is the next biggest.

---

## 2. Site edits (`Site/index.html`)

Each edit quotes the current text exactly. Run `node Tests/Site/site.test.js` afterwards. None of these touch strings the test asserts.

**E1. Hero sub-head (line 20).** Lead with ready-made commands plus making your own.

- Old: `Macros and button decks, on Stream Deck and phones, for Pro Tools, Logic Pro, Ableton Live and other Mac apps. No subscription. No account. Works offline.`
- New: `Ready-made commands and decks for Pro Tools, Logic Pro and Ableton Live, and an editor to make your own for any Mac app. Run them from your keyboard, a Stream Deck or your phone. No subscription. No account. Works offline.`

**E2. How it works, step 3 (line 50).**

- Old: `Put a command on a key, a MIDI pad, a Stream Deck or your phone.`
- New: `Make your own: setup builds a two-step macro with you and puts it on a key, a Stream Deck or your phone. The editor adds more steps.`

**E3. Feature card "Build macros without code" (line 58).**

- Old: `<p class="s">Drag actions into a list, and point at the button or menu you want on screen.</p>`
- New: `<p class="s">Search for an action, add it as a step, and point at the button or menu you want on screen. Dry run checks that every step can find what it needs without clicking anything, and Step through runs one step at a time so you can see where it stops. Steps can ask for a value, repeat, branch, and pass results to later steps.</p>`

**E4. Feature card "Script when you want to" (line 61).**

- Old: `<p class="s">Full JavaScript, plus your AppleScripts, imported as steps or kept whole. Any macro can become a script when it outgrows the step list.</p>`
- New: `<p class="s">Full JavaScript with suggestions as you type, a hint line that shows what each call takes, and a check that catches typos such as <code>keys.pres</code> before you run. The console shows each step of the last run. Any macro can become a script, any step can be copied as a script line, and your AppleScripts import as steps or whole. The editor hasn't been tried on a Mac yet.</p>`

**E5. Comparison table: two new rows** after the "One command, many presets" row (line 102).

Insert:

```html
<tr><th scope="row">Building commands</th><td>Macro editor with an action search, Pick for on-screen controls, Copy as JavaScript and Convert to Script; script editor with code completion and inline errors; Command Templates with typed properties</td><td>Macro editor with an action search, Pick on screen and a UI inspector, Dry run and Step through, Make a script copy and Copy as script; script editor with suggestions, Check, a console and lint; inputs with presets</td></tr>
<tr><th scope="row">When a command fails</th><td>The Need help button (F1) posts the macro or script to their forum; Help/Issue sends logs to their support; weekly Zoom hangout</td><td>The run log names the step that stopped, what it looked for and why, with a screenshot if you allow it; Copy report puts the run on the clipboard to share anywhere; a check after a DAW update lists anything it can't find; no forum yet</td></tr>
```

And extend the "Checked on" sources line (line 117). Before `and <a href="https://soundflow.org">soundflow.org</a>.`, insert:

`, <a href="https://soundflow.org/docs/macros/create-your-first-macro">making a macro</a>, <a href="https://soundflow.org/docs/macros/advanced-macro-editing">advanced macro editing</a>, <a href="https://soundflow.org/docs/how-to/custom-commands/using-code-completion">code completion</a>, <a href="https://soundflow.org/docs/help">getting help</a>`

**E6. FAQ "Does it work with Logic Pro and Ableton Live?" (line 135).**

- Old: `It's built to, through their menus and default key commands. The starter packs have {{LOGIC_COUNT}} Logic Pro and {{LIVE_COUNT}} Ableton Live commands, with decks, and neither has been run against the real app yet. It doesn't add a control surface to Live's MIDI settings; it works from outside, as it does with Pro Tools. Menus must be in English.`
- New: `It's built to. The starter packs have {{LOGIC_COUNT}} Logic Pro and {{LIVE_COUNT}} Ableton Live commands, with decks, and neither has been run against the real app yet. Most of them press each app's default key commands, so if you've changed one, change the step to match. On Logic Pro 11, a few (such as Autopunch and Quick Swipe Comping) need Settings > Advanced > Enable Complete Features. It doesn't add a control surface to Live's MIDI settings; it works from outside, as it does with Pro Tools. Menus must be in English.`
- Once build item 11 ships, add: `See <a href="docs/getting-started-logic.html">Getting started with Logic Pro</a> and <a href="docs/getting-started-live.html">Getting started with Ableton Live</a>.`

**E7. New FAQ entry** after "Does it work with Logic Pro and Ableton Live?":

```html
<details><summary>Do I need to know how to code?</summary><p class="s">No. The starter packs work as they are, and a macro is a list of steps you pick from a search, pointing at buttons on screen. Dry run tells you whether every step can find what it needs before anything is clicked. Scripts are there when you want loops and logic, and any macro can be turned into one to learn from.</p></details>
```

**E8 (optional; only after build item 3 ships).** Add to the Pro Tools pack card (line 66) after "open or bypass inserts 1 to 10 on the selected track,": `insert any plug-in by name on the next free insert,`

---

## 3. Prioritized build list for round 12

Sizes are rough: S is under 2 hours, M is half a day, L is more. Portable parts go in `Engine`/`Core` with tests; `App` and `Actions/Mac` only parse-check on Linux.

1. **Honest Check my DAW for key-press packs, plus Logic and Live setup notes (S).**
   - `Engine/SetupCheck.swift`:
     - add a `keysOnly` bucket to `Summary`, so commands whose steps are all `keys.press` (or other non-dry-run-aware actions) count as "not checkable" rather than "found";
     - in `settingNotes`, add a Logic note for 11.x: "Settings > Advanced > Enable Complete Features, for Autopunch, Quick Swipe Comping and take colours";
     - add a note for Logic and Live: "these commands press default key commands".
   - `Engine/FirstCommand.swift`: give Live safe first-command items, once titles are confirmed (see Unverified).
   - `App/Onboarding/Onboarding.swift` `DAWCheckCard`: show "N commands press keys and can't be checked without running".
   - Tests: `Tests/EngineTests/SetupCheckTests.swift`, `FirstCommandTests.swift`.
2. **Action help in the picker (S).**
   - Add `example: String?` and `notes: String?` to `ActionSpec` (`Engine/ActionCatalog.swift`), with an example for every V1 action.
   - `ActionPicker` (`App/Library/MacroEditor.swift:157`) gets a detail pane for the highlighted action: settings with kinds and required flags, default timeout, what a dry run does (from `sideEffect` and `dryRunAware`), the example, and "Open in reference". Arrow keys and Return choose.
   - `sonicflow-cli actions --markdown` prints the example, and `docs/actions.md` is regenerated.
   - Test that every non-V2 action has an example, and that each example passes `ScriptCheck`.
3. **Plug-in loader for Pro Tools, Logic and Live (M).**
   - Portable `Engine/MenuSearch.swift`: given a popup menu tree (titles and children), find the path to an item by fuzzy name, preferring a width match ("(mono)"/"(stereo)"). Tested.
   - Mac action `ui.popUpFind` in `Actions/Mac/MacActions.swift` plus `ActionCatalog`: open a popup, read its items, return or choose the found path. Parse-check only.
   - Pack commands with a `plugin` input and presets:
     - `pt-insert-plugin.js`: next free slot A–J across both insert banks, replacing `pt-insert-eq3` and `-dyn3` as presets;
     - `logic-insert-plugin.js` and `logic-load-instrument.js`;
     - `live-load-device.js`: Browser search, type the name, load onto the selected track; mark the steps unverified.
   - A "Plugins" deck per DAW. Lint all three packs.
4. **Variables where you type them (M).**
   - `Engine/VariableScope.swift`: for a step's position, list what's available: command inputs, earlier `saveAs`, enclosing `forEach.as`, per-Mac variables, and trigger variables by trigger kind (`triggerFile`, `triggerApp`, `dialSteps`, `midiValue`, `surfaceValue`, `surfaceX`…).
   - Lint warns when `{{name}}` has no source in scope ("Did you mean …").
   - `StepInspector` text fields offer completions after `{{`.
   - Tests in `Tests/EngineTests` plus a lint fixture in `Packs` (CLI `lint`).
5. **Search inside commands, and Used by (S).**
   - `Library.searchCode(_:)` in `Engine/Library.swift`: matches in script source (with line numbers), menu paths, control labels, keys and shell text, returning command, step path or line, and a snippet.
   - `Library.usedBy(commandID)`: decks, surfaces, triggers, `flow.runCommand` and `run("…")`.
   - CLI: `sonicflow-cli grep "Bounce Mix"`.
   - App: an "In steps and code" toggle in the Library search, and a "Used by" list in `CommandSettings`.
   - Tests in `LibraryTests.swift`.
6. **Start from a template (M).**
   - `Engine/CommandTemplates.swift`: about 8 starting points, filled with the chosen app:
     - choose a menu item;
     - click a button in a window and wait for it to close;
     - ask for a name, then type it;
     - for each selected track;
     - bounce and rename the file;
     - run when a file lands;
     - insert a plug-in by name (uses item 3);
     - a toggle whose key lights from app state.
   - The **New command** sheet in `App/Library/LibraryScreen.swift` shows them beside Blank macro and Blank script.
   - Test that every template lints clean and has a dry-run plan.
7. **Step failure message, and Run from here (S).**
   - `Step.failMessage` ("If this fails, say…") in `Engine/Command.swift`. `Runner` and `RunReport` put it first in the failure text, the floating indicator and the phone.
   - Script: `await x.click({ failMessage: "Select a track first" })` in `ScriptAPI/Prelude.swift`, with a prelude test.
   - `Runner.run(…, startAt: stepPath)` drives the step context-menu items **Run this step** and **Run from here** in `MacroEditor.swift`.
   - Tests in `RunnerTests.swift` and `RunReportTests.swift`.
8. **Ableton Live over OSC with AbletonOSC (L).**
   - New pack `Packs/ableton-live-osc` of `osc.send` commands to 127.0.0.1:11000: play, stop and continue; launch scene N and clip T/S (presets 1–8); arm, mute and solo track N; tempo ±1; metronome.
   - A phone surface with 8 track faders (`/live/track/set/volume`) and scene buttons.
   - A pack-level `oscState` map (Core pack manifest), so replies on port 11001 (`/live/song/get/is_playing`, `…/metronome`, `…/record_mode`) set state keys that light deck keys. Wire it through `Triggers/OSCListener.swift` into the state store, and send `start_listen` when the pack loads.
   - A setup note on installing AbletonOSC, which is MIT-licensed and needs Live 11+.
   - Tests with a fake OSC peer in `TriggersTests` and `CoreTests`.
9. **Home decks with sub-decks, and Logic and Live phone surfaces (M).**
   - `scripts/home-deck.mjs` (or `Engine/DeckGenerator.swift` with tests) builds a 5×3 "Home" deck per DAW whose keys open category sub-decks (from command tags), so every pack command is on some deck.
   - Mark Home as each app's default deck.
   - Add `logic-transport-phone.json` and `live-session-phone.json` surfaces with an `app` field (round 11 item 3).
   - Lint, and update the setup deck pick test (Logic: Transport and markers, or the new Home).
10. **Per-DAW getting started docs (S).**
    - `docs/getting-started-pro-tools.md`, `-logic.md` and `-live.md`, each covering:
      - settings: English menus, tool tips, Complete Features, default key commands, Tab focus and the computer MIDI keyboard;
      - your first ten minutes: setup, Check my DAW, show the deck, first macro, a shortcut;
      - five commands to try;
      - what doesn't work yet.
    - Add them to `docs` in `scripts/build-site.mjs:35` and link them from the FAQ (E6). Site test: the pages build and are linked.
11. **Track data and AudioSuite templates for Pro Tools (M).**
    - `pt-copy-inserts.js`: read the source track's insert names A–J, then load each on the selected tracks with item 3.
    - `pt-copy-sends.js`.
    - `pt-audiosuite.js`: an `effect` input (category > name), an optional preset, mode, then Render. It replaces the three hard-coded AudioSuite commands as presets.
    - `pt-commit-to-insert.js` (carried).
    - Lint, plus SoundFlow-compat tests for the calls used.
12. **Site edits E1–E8 (S).** As in section 2, after items 2, 3 and 10 where noted. Re-run the site and layout tests at 390px.

---

## 4. Unverified

- **Live first-command menu titles.** Candidates are View > Browser or Help > Help View in Live 12. Their exact titles, and whether choosing them is harmless, need Live.
- **The Live Browser key flow.** Whether Cmd-F, typing a name, then Return (or Down then Return) loads the device onto the selected track in Live 12 is from memory; Ableton's manual should be checked.
- **Whether Logic's plug-in slot menus can be searched**, or must be walked (Audio Units > maker > plug-in), and how the slot is exposed to Accessibility.
- **Whether Pro Tools' insert menu has a search field** in recent versions, which would make the loader simpler.
- **The Logic 12 claim** that "Complete Features is always on and the Advanced pane is gone" comes from community posts, not Apple. The list of what the toggle hides comes from Berklee and Novation pages.
- **Where Logic stores custom key command files**, if SonicFlow ever wants to detect changed keys (thought to be `~/Music/Audio Music Apps/Key Commands/*.logikcs`).
- **Whether Live lists SonicFlow's virtual MIDI source as a Remote input** for MIDI Map.
- **AbletonOSC.** The `record_mode` and `metronome` listener names are inferred from its `start_listen/<property>` pattern, not read. Device loading isn't documented.
- **Forum-only items**, read as search-engine summaries because the forum pages render client-side: thin docs and the advice to "Convert to Script"; editor shortcuts only in a right-click palette; autocomplete breaking in 5.9.1; plug-in loader timeouts; Logic 10.7.9 being too old for the loader.
- **The Sound On Sound line** that SoundFlow "allows almost any action to be recorded as part of a macro" (2022) is ambiguous; no current SoundFlow page shows a macro recorder.
- **What Flows SoundFlow includes free** in the Pro Tools panel; Avid's page mixes free and subscription wording.
- **The count of about 28 Command Template property types** comes from one doc page, which lists AxPtTrackHeader twice.
- **SonicFlow editor UI behaviour** (picker, completion popup, console) is only parse-checked on Linux, as in earlier rounds.

## Sources read directly

- https://soundflow.org
- https://soundflow.org/docs
- https://soundflow.org/docs/macros/create-your-first-macro
- https://soundflow.org/docs/macros/advanced-macro-editing
- https://soundflow.org/docs/how-to/custom-commands/using-code-completion
- https://soundflow.org/docs/how-to/custom-commands/pick-ui-elements
- https://soundflow.org/docs/how-to/custom-commands/error-handling
- https://soundflow.org/docs/how-to/custom-commands/command-templates
- https://soundflow.org/docs/help
- https://soundflow.org/docs/getting-started/logic-pro
- https://soundflow.org/docs/getting-started/ableton-live
- https://soundflow.org/docs/getting-started/pro-tools
- https://soundflow.org/integrations/logic-pro
- https://soundflow.org/integrations/ableton-live
- https://soundflow.org/integrations/pro-tools
- https://soundflow.org/changelog (first 100,000 characters)
- https://soundflow.org/store
- https://www.soundflow.org/store/popular
- https://www.soundonsound.com/techniques/pro-tools-soundflow-macros
- https://github.com/ideoforms/AbletonOSC
- https://online.berklee.edu/help/en_US/logic/1617594-how-to-turn-on-complete-features-in-logic-pro
- https://discussions.apple.com/thread/256269832
