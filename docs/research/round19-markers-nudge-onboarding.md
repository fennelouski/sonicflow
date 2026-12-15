# Round 19 research: Pro Tools markers, nudge and timecode, onboarding, X-keys lights, surface tables, SoundFlow's site

Written 15 December 2026. Nothing in `/home/user/sonicflow` was changed except this file.

Every fact is marked **[read: source]** (seen on that page or file) or **[inferred]**. "[read: repo]" means SonicFlow's own source. Forum threads are cited by their short URL (`https://forum.soundflow.org/-NNNN`). Each post's author and date come from the thread's HTML. Staff names are Christian Scheuer (CEO), Kitch Membery, Raphael Sepulveda and Chad Wahlbrink, who post as SoundFlow staff. Samuel Henriques, Owen Granich-Young and Dustin Harris are community members [read: post headers]. SonicFlow is free for everyone, forever. Nothing here proposes a tier, plan or trial, and SoundFlow's prices appear only as comparison facts.

This report doesn't repeat rounds 17 and 18 (`round17-search-clips-onboarding-site.md`, `round18-helpers-hid-surfaces-site.md`). For example, round 18 already covers the counter fields, X-keys IDs and report layouts, `sf.surfaces`, and SoundFlow's pricing.

---

## 1. The Pro Tools Memory Locations window, through Accessibility

### SoundFlow's API
- **Calls on `sf.ui.proTools`:** `memoryLocationsCreate`, `memoryLocationsEnsureWindow`, `memoryLocationsGoto`, `memoryLocationsGotoDelta`, `memoryLocationsKeyboard`, `memoryLocationsSearch`, `memoryLocationsSelectBetween`, `memoryLocationsShowWindow`, `memoryLocationsTempCreate` and `memoryLocationsTempGoto`. There are also two properties: `memoryLocationsWindow: AxPtMemoryLocationsWindow` and `newMemoryLocationDialog: AxPtNewMemoryLocationDialog` [read: https://soundflow.org/docs/api/interfaces/axprotools]. None of these has a doc comment [read: same page].
- **Arguments.** Every call also takes `executionMode`, `onCancel` and `onError` [read: each page under https://soundflow.org/docs/api/interfaces/].
  - `GotoMemoryLocationActionArgs`: `memoryLocationNumber: number`, `extendSelection: boolean`, `restoreWindowOpenState: boolean`, `useKeyboard: boolean` [read: …/gotomemorylocationactionargs].
  - `CreateMemoryLocationActionArgs`: `memoryLocationNumber: number`, `name: string` [read: …/creatememorylocationactionargs]. The result has only the common fields [read: …/creatememorylocationresult].
  - `GotoMemoryLocationDeltaActionArgs`: `delta: number`, `extendSelection: boolean` [read: …/gotomemorylocationdeltaactionargs].
  - `MemoryLocationKeyboardActionArgs`: `createMarker`, `extendSelection`, `memoryLocationNumber` [read: …/memorylocationkeyboardactionargs].
  - `EnsureMemoryLocationsWindowActionArgs`: `action: () => void`, `restoreWindowOpenState` [read: …/ensurememorylocationswindowactionargs].
  - `SelectBetween…` and `Search…` take only the common three [read: their pages].
  - `useKeyboard` most likely chooses the numeric keypad route (period, number, period) over clicking a row [inferred from the name].
- **`AxPtMemoryLocationsWindow`** extends `AxElement` and adds three typed children: `table: AxPtMemoryLocationsTable`, `popUpButton: AxPtMemoryLocationsPopUpButton` and `mainTimeScaleSelector: AxPtMemoryLocationsMainTimeScaleSelector`. Otherwise it has only the generic element lists (`tables`, `buttons`, `popupButtons` and so on) and `title` [read: …/axptmemorylocationswindow]. **There is no `rows` property, and no typed row or cell interface.** `AxPtMemoryLocationsTable` adds nothing beyond `AxElement` [read: …/axptmemorylocationstable].
- **`AxPtNewMemoryLocationDialog`** (an `AxDialog`) adds `nameTextField` and `okButton` [read: …/axptnewmemorylocationdialog].
- **Reading the whole list** is a separate call: `sf.proTools.memoryLocationsFetch().collection['List']`, `memoryLocationsFetchFromGui()` and `memoryLocationsFetchFromPtx()`.
  - `FetchMemoryLocationsResult.collection` is an `AxPtMemoryLocationCollection`, with no typed fields [read: …/fetchmemorylocationsresult, …/axptmemorylocationcollection].
  - The items carry `name`, `number`, `MainCounterValue` and others [read: -10150, -11477, -7469].
  - It reads the window. Staff error text from 2023: "Error in EnsureMemoryLocationsWindowAction: Could not Show Main Counter in Memory Locations window … FetchMemoryLocationsFromGuiAction … Could not fetch memory locations from GUI". An earlier line was "Could not get UIElement for AxPtMemoryLocationsMainTimeScaleSelector: Main Time Scale selector not found" [read: https://forum.soundflow.org/-10320, Pro Tools 2023.6].
  - So the fetch opens the window, makes sure the Main Counter column shows, and reads the rows [inferred from that log].
  - Pro Tools 2023.6 "made changes to markers", and SoundFlow 5.4.2 adapted [read: -10320, Kitch, 14 June 2023].
- **The window's open state:** the Window > Memory Locations item is a toggle. Staff close it with `menuClick({ menuPath: ["Window", "Memory Locations"], targetValue: "Disable" })` [read: -10150, Kitch, 25 May 2023; -11175]. Pro Tools' shortcut is Cmd-5 on the numeric keypad [read: -11477, -17086]. A Pro Tools update in November 2025 broke SoundFlow's own toggle, and it was fixed by updating the Pro Tools package [read: https://forum.soundflow.org/-17086, Chad, 19 November 2025].

### The window's Accessibility tree, as users and staff quote it
**Pro Tools 2023.6** (Accessibility Inspector, posted by a user on 22 August 2023) [read: https://forum.soundflow.org/-10150]:
```
Memory Locations (floating window) [DFW_NSPanel]
  Memory Locations (Table) [VO_Table]
    (Row) [VO_Row] …
    Sharing Merging (Column) · Numeration (Column) · Name (Column) · Name (Column) ·
    Main Counter (Column) · Sub Counter (Column) · State (Column) ×9 · Comments (Column)
  Memory Locations (pop up button) [VO_PopupButton]
  Memory Locations (Table) [VO_Table]
  (close button) (zoom button) (minimize button)
  Memory Locations (text)
```
- The window, both tables and the pop-up button are all titled **"Memory Locations"** [read].
- **Two tables.** One is a header and one holds the data. Kitch's script for 2023.x reads `memoryLocationsWindow.tables.allItems[0]` as the header and `allItems[1]` as the rows [read: https://forum.soundflow.org/-11175, Kitch, 2 and 9 November 2023]:
  - `columnTitles = headerTable.children[0].children.map(e => e.children[0].title.value)`;
  - `indexOf("Numeration")`, `indexOf("Main Counter")`;
  - `memoryLocationsTable.childrenByRole("AXRow")`, then `row.children[index].children.first.title.value.replace("Selected. ", "")`.
- **Raphael's path to the first name** [read: -10150, Raphael, 22 August 2023]: "The second Memory Location (Table) → The first element of type Row → The third element of type Cell → The first, and only child element of type StaticText". In code:
  `memoryLocationsWindow.tables.whoseTitle.is("Memory Locations").allItems[1].children.whoseRole.is("AXRow").first.children.whoseRole.is("AXCell").allItems[2].children.whoseRole.is("AXStaticText").first.title.value`.
- **A common mistake:** `tables.whoseTitle.is("Memory Locations").first` is the header table. A user found that its "AXRow" children "returns an array of size 2, while using "AXColumn" returns 12" [read: https://forum.soundflow.org/-14480, 29 January 2025]. With the 2023.6 tree above, that is the header table [inferred].
- **Older layout** (Kitch, May 2023): one table, `tables.first`, with columns read through `table.childrenByRole("AXColumn").map(col => col.title.value.trim())`, and the cells through `row.children[i].children[0].title.value` [read: -10150].

**Pro Tools 2023.12** has a new window. A community script maps it [read: https://forum.soundflow.org/-11477, Samuel Henriques, 13 December 2023]:
- the header names come from `tables.whoseTitle.is("Memory Locations").first.children.whoseRole.is("AXColumn").first.children.whoseRole.is("AXRow").first.children.whoseRole.is("AXCell")`, then each cell's `AXStaticText`'s `title.value`;
- the rows come from `.allItems[1].children.whoseRole.is("AXRow")`, then each `AXCell`'s first `AXStaticText`'s **`value.value`**. So this layout reads the value, where 2023.6 read the title [read].
- The header cell titles are **"Numeration"**, **"Marker Name"** and **"Main Counter"**. The script renames them to Number, Name and MainCounterValue [read: its `.replace` calls].
  - The other columns it lists are "Sharing Merging", "Active Location", "Track Name", "Marker View filter", "Selection Memory Location View filter", "Zoom Settings View filter", "Pre/Post-Roll View filter", "Show/Hide View filter", "Track Heights View filter", "Active Groups View filter", "Window Configuration filter", "Venue Snapshot filter", "Sub Counter" and "Comments" [read: its JSDoc].
  - The renames show which titles are raw. Whether the other titles are raw is [inferred].
- **A selected row's cells start with "Selected. "**. Every script strips it, and the 2023.12 script turns it into `isSelected` [read: -10150, -11175, -11477, -14480].
- After 2023.12, `memoryLocationsFetch()` returned wrong fields: `MainCounterValue -> Marker Ruler` and `StartTime -> null` on SoundFlow 5.5.4 [read: -11477, January 2024; https://forum.soundflow.org/-12597, May 2024].
- The Main Counter cell holds the location's time in the counter's format. Kitch passes it through `Number(...)` next to `selectionGetInSamples`, which suggests the window's own time scale was set to Samples [inferred from -11175].

### Other controls and dialogs
- **New Memory Location:** `memoryLocationsWindow.popupButtons.whoseTitle.is("Memory Locations").first.popupMenuSelect({ menuPath: ["New Memory Location..."] })` [read: https://forum.soundflow.org/-14604, Chris Shaw, 18 February 2025].
- **Clear a location:** go to it, then `popupButtons.first.popupMenuSelect({ menuPath: ['Clear*'], useWildcards: true })` [read: https://forum.soundflow.org/-11586, -7469].
- **The New Memory Location dialog** has `radioButtons.whoseTitle.is("Marker")`, the name in `textFields.allItems[1]`, and `buttons.whoseTitle.is("OK")` [read: -7469, Kitch, May 2022].
- **Edit Memory Location** opens with keypad comma, the number, then keypad Enter. Its controls include `checkBoxes.whoseTitle.is("Update Position")` and "OK". SoundFlow reaches that window as `sf.ui.proTools.newMemoryLocationDialog` [read: https://forum.soundflow.org/-14502, Raphael, 2 February 2025].
- **Focus the window and type to filter:** `memoryLocationsEnsureWindow({ action: () => memoryLocationsWindow.windowFocusClick() })` [read: -11477].

### Is there a reliable way to list markers?
1. **The Window > Memory Locations rows are the only Accessibility route.** No "Edit > Memory Locations" menu item appears in any script or doc read here [read: absence in all threads above]. Every list-reading script opens Window > Memory Locations, reads the rows, and closes the window if it was closed [read: -10150, -11175, -11477]. It has broken twice: 2023.6 changed the columns and 2023.12 changed the window [read: -10320, -11477]. So the column positions must come from the header titles, never from fixed indexes [inferred].
2. **Avid's scripting SDK.** `sf.app.proTools.memoryLocations.invalidate().allItems` gives `number`, `name`, `startTimeInSamples`, `endTime`, `trackName`, `comments` and more without opening the window [read: -11477, Dustin Harris, January 2024; -12597, Owen]. `startTime` came back in samples, and colour isn't given [read: -12597]. SonicFlow doesn't connect to Avid's SDK [read: repo, `Engine/SoundFlowScript.swift`].
3. **Going to a location doesn't need the list.** Pro Tools recalls location N with keypad period, the digits, then period. SonicFlow's `pt-memory-location` already does this [read: repo, `Tests/ScriptAPI/soundflow.test.js:163-168`]. Going to a location *by name* needs the list, or Pro Tools Search (round 17).
4. **The window needs to show the columns you read.** SoundFlow's own fetch failed when it couldn't show Main Counter [read: -10320]. A SonicFlow reader should read whatever header titles exist and report a missing Name or Numeration column by name [inferred].

**SonicFlow today:** the Pro Tools starter has a Memory Locations window command and keypad recall by number. `memoryLocationsGoto`, `memoryLocationsCreate` and `memoryLocationsWindow` are on the importer's "not supported yet" list [read: repo, `Engine/SoundFlowScript.swift:13-15`]. `ui.list` returns flat matching controls, and `ui.dump` returns a tree, but no action returns a table as rows of cell texts [read: repo, `docs/actions.md`].

---

## 2. `selectionSetTimecode` and `nudgeSet`

### `selectionSetTimecode`
- Staff, 2019: "use the selectionSetTimecode action instead, which will quickly switch to Timecode while setting the length and then switch back to whatever Time base you had before". Example: `sf.ui.proTools.selectionSetTimecode({ selectionLength: '00:00:03:00' })` [read: https://forum.soundflow.org/-927, Christian, 8 September 2019].
- `selectionSetTimecode({ selectionStart: timecode, selectionEnd: timecode })` with a `prompt()` value places the cursor at a timecode [read: https://forum.soundflow.org/-5172, Christian, 10 July 2021].
- Its args are the same four strings as `selectionSet`, plus `skipCounter` [read: round 18 §1]. So it is `mainCounterDoWithValue("Timecode", selectionSet)` [inferred]. SonicFlow's compat layer already has both halves: `__ptCounter.withMode` and `__ptCounter.setSelection` [read: repo, `ScriptAPI/SoundFlowCompat.swift:325-356`].

### `nudgeSet` and the Grid/Nudge cluster
- **The typed path** is `sf.ui.proTools.mainWindow.gridNudgeCluster` (`AxPtGridNudgeCluster`), with `gridControls` and `nudgeControls`. `AxPtNudgeControls` has `nudgeValue` and `nudgeValuePopupButton`, both `AxPtGridNudgeButton`. **`AxPtGridNudgeButton` has `searchTitle`, `searchTitleAfter2019` and `value`** [read: https://soundflow.org/docs/api/interfaces/axptgridnudgecluster, …/axptnudgecontrols, …/axptgridnudgebutton]. So the controls' titles changed in a 2019 Pro Tools, and SoundFlow looks for either title [inferred].
- **`SetNudgeValueActionArgs`** has only `value?: string`. There is also `gridSet` with `SetGridValueActionArgs.gridValueName: string` [read: …/setnudgevalueactionargs, …/setgridvalueactionargs].
- **Raw titles in the Edit window:** the group **"Grid/Nudge Cluster"**, its pop-ups **"Grid Value"** and **"Nudge value"** (lower-case v), and the current nudge value at `textFields.first` of the cluster [read: https://forum.soundflow.org/-5014, Samuel, 5 June 2021; -4908; -11255].
- **In the MIDI Editor** the group is **"Grid/Nudge View"** and the grid is a text field titled "Grid Value" [read: https://forum.soundflow.org/-1717, Kitch, March 2020; -11255].
- **The usual recipe:**
  1. pick the time scale from the "Nudge value" pop-up: `popupMenuSelect({ menuPath: [timeScale] })`, with `"Bars|Beats" | "Min:Secs" | "Timecode" | "Feet+Frames" | "Samples"`;
  2. then call `nudgeSet({ value })` [read: -5014].
- **Values seen:**
  - `"00:00:01:00"` and `"00:00:00:01.00"`, Timecode with subframes [read: -5014, -1453];
  - `"000 00 100"` for 100 ms in Min:Secs, checked against a displayed `"0:00.100"` [read: https://forum.soundflow.org/-5755, Samuel, October 2021].
  - The spaced digits suggest `nudgeSet` clicks the field and types the digits, with each space moving on a segment, rather than setting text [inferred]. No source says what typing does.
- **To read the value:** `gridNudgeCluster.nudgeControls.nudgeValue.value.invalidate().value`, compared with `"00:00:00:01.00"` [read: -1453, Owen, August 2023].
- **Conditions:**
  - "the nudge area must be visible";
  - if "the grid and nudge areas are covered with any window … soundFlow won't be able to see access the popups" (`Could not open popup menu … Popup window was not found after waiting 2000 ms`) [read: -5014, -5755].
- **Clip Gain Nudge** is a different setting, in Preferences > Editing [read: https://forum.soundflow.org/-12307, Chris Shaw, March 2024]:
  - `radioButtons.whoseTitle.is("Editing 3 of 9")`;
  - `groups.whoseTitle.is("Clips").first.textFields.whoseTitle.is("4")`;
  - typed digit by digit, then OK.
- Kitch published a store template, "Set Nudge Value: In Edit & MIDI Editor window" (August 2024). Its code wasn't posted [read: https://forum.soundflow.org/-3592].

---

## 3. SoundFlow onboarding today, and SonicFlow's

Round 14 §2 covers the Pro Tools and Logic routes, the Quick Start, the checklist and icon states. Re-read today, they are unchanged [read: https://soundflow.org/docs/getting-started/pro-tools, …/install-soundflow]. What round 14 didn't record:

- **The install page** now starts with "Starting with Pro Tools 2025.10, SoundFlow is now co-installed with Pro Tools". Logic users get a SoundFlow 5.6 video, and others download "from your SoundFlow Account" [read: https://soundflow.org/docs/getting-started/install-soundflow]. Both pages say Pro Tools or Logic must be set to English [read].
- **Ableton Live, step by step** [read: https://soundflow.org/docs/getting-started/ableton-live]:
  1. **Needs** SoundFlow 5.10.5+ "and an active SoundFlow Pro trial or subscription", Live 12.1+, and the system language in English.
  2. **Sign up** at soundflow.org/signup: name, email, password, then **Create Account**, the email link, **Let's Get Started**, a questionnaire, and **Start Free 30-day Trial Now**.
  3. **Download, install** (with the macOS password), then **Step #1**, **Open System Settings**, the Accessibility toggle, and **Step #3**. On macOS 15+ it also needs **Local Network**: without it "the SoundFlow Editor … is blank".
  4. **Sign In** from the menu bar app, then the Welcome screen ("Control + F1 to open the SoundFlow Editor"), then the Official Integrations checkboxes. Live "isn't yet listed" because it is a public beta.
  5. **Quick Start Guide:** pick a device, install the companion app, same Wi-Fi. It adds the **Finder deck** with an app trigger, then the **Get Started with SoundFlow** checklist "beginning with the "Intro Tour"".
  6. **The Live integration** comes from the Store's "Official SoundFlow Integrations". Then restart Live and, in Link, Tempo & MIDI, set a Control Surface slot to **SoundFlow Control Surface**, with input "SoundFlow Ableton Output" and output "SoundFlow Ableton Input".
  7. **Troubleshooting:** on Sequoia, **App Management** must be allowed or the control surface won't install.
  8. **Show** the "Ableton - Main Deck - 5x3" on the phone, or with Show Deck in the editor.
- **Pro Tools 2025.10+:** no installer step. Sign in with Avid or SoundFlow, and the email is verified "using a one-time code" on first account access. Free gives "1700+ commands" and Keyboard, MIDI or OSC triggers [read: …/getting-started/pro-tools].

**SonicFlow, compared** [read: repo, `README.md`, `docs/user-guide.md` "Getting started" and "Making a macro", `App/Onboarding/Onboarding.swift`, `docs/getting-started-live.md`]:
- **No account, password or trial** ("No account · No password · Works offline"). Setup is:
  - Welcome;
  - permissions: Accessibility and Automation, plus optional Input Monitoring, Screen Recording and Local network, each with a reason;
  - Make it yours: DAWs, starter packs, "Bring my SoundFlow scripts", devices, and a phone paired in place;
  - Run your first command: Check my DAW, tours, the two-step **Make your own** macro and **Put it on a deck**;
  - Help > **Get started**, six self-ticking steps, and **Run setup again**.
- **SoundFlow's steps that SonicFlow skips:** sign-up, email verification, questionnaire, trial, installer password, and choosing integrations. Its Quick Start makes a Finder deck; SonicFlow's setup makes a macro in the user's own DAW and shows the DAW's deck [inferred from both].
- **Live:** SoundFlow installs its own MIDI control surface. SonicFlow drives Live through menus and keys, and optionally AbletonOSC, which the user copies into Remote Scripts by hand (three steps in `docs/getting-started-live.md`). Check my DAW then says whether AbletonOSC answers [read: repo].
- **The one gap:** setup could do or open the AbletonOSC step for the user, for example with an "Open Remote Scripts folder" button and the Check [inferred].
- **App Management:** SonicFlow writes nothing into Live, so it doesn't need that permission [inferred].

---

## 4. X-keys lights in SoundFlow

- **No per-key LED feedback, in any source found.**
  - The user who mapped the XK-16 Stick in 2020 asked to "control the LEDs in each key and the green and red LEDs on the side of the unit (for visual feedback)". Christian replied: "I do think that we could add LED support, but the first step would be to make sure the buttons are mapped correctly" [read: https://forum.soundflow.org/-1710, 19 to 21 March 2020].
  - No later thread, changelog entry or docs page mentions X-keys LEDs or backlights. The changelog's X-keys entries end at 4.1.5 (October 2020) [read: https://soundflow.org/changelog, searched for Xkeys, HID, LED and backlight; forum search API for "xkeys", "x-keys", "xk-24" and "xk-80"].
  - So SoundFlow decks and triggers don't light X-keys [inferred from absence].
- **Support has stayed patchy.** Each model needs "custom logic", and the XK-8 wasn't supported in March 2021 [read: https://forum.soundflow.org/-4434]. The XK-16 Stick and X-keys 128 weren't detected or didn't trigger [read: -3483, -3717]. A foot pedal showed as "Pi3 Matrix Board" and didn't trigger [read: -2422]. XK-16 Stick triggers were tracked as SF-490 in February 2022 and still not scheduled in May 2022 [read: https://forum.soundflow.org/-5337].
- **New evidence for SonicFlow's parser.** SoundFlow's own Mac log from an XK-16 Stick reads: `XK-16 HID Received raw report with reportId 0 (without reportID byte): 00 01 01 00 00 00 00 00 67 78 00 …`, which is **32 bytes**. It continues "Data Item 0: Element bits 8, Element count 32" [read: -5337, Christian quoting the user's log, 6 August 2021].
  - This answers round 18's open question: macOS hands over input reports **without** the report ID byte.
  - In this report, index 2, 3, 4 and 5 change one per key press (`01` moves along), and indexes 6 to 9 hold a changing time stamp. That is P.I. Engineering's layout shifted down by two [inferred from the seven quoted reports].
  - SonicFlow's parser already takes 32 or 33 bytes [read: repo, `Triggers/XKeysProtocol.swift:52-54`]. What still needs a test is that only the time stamp changes between "nothing changed" reports [inferred].

**SonicFlow:** backlight reports are written (`0, 181, index, state`), but nothing drives them yet (round 18's item 3) [read: repo, WORKLOG]. Lighting a key from the same state that lights a Stream Deck key would go beyond SoundFlow [inferred].

---

## 5. Tables on SoundFlow surfaces

- **Ordinary users can't use them.** Kitch (May 2025): "Table objects in the Surface editor require developer privileges, unfortunately." [read: https://forum.soundflow.org/-15095]. Christian (2020): "hide the Table component as it's only really usable for our external developers who have extra access to make dynamic surfaces" [read: https://forum.soundflow.org/-2854]. And: "To use the Table object you'll need a crash course in how to create Dynamic surfaces and I'll have to give your account access" [read: https://forum.soundflow.org/-1667].
- **Data source:** data containers. 2.1.0 added "sf.data data containers, both user and shared, plus surface subscriptions to data" and "Surface <-> Data Container realtime updates". 5.5.0 adds "Allow surfaces to know the status of a data container subscription" [read: changelog]. A Table has a "data" cell in the designer: "If text is written into a Table's "data" cell, now we don't break the whole surface" (4.2.0) [read: changelog].
- **Selection:** "Allow Tables to be programmatically selected from the selectedKey form path" (5.0.4) [read: changelog]. `AxSurfaceInstance` has `setState`, `setDefaultState`, `setFormStateIn(propertyName, value)` and `state` [read: https://soundflow.org/docs/api/interfaces/axsurfaceinstance]. So scripts select a row by writing the form state's `selectedKey` [inferred].
- **Styling:** "Control more styles of Table components" (4.2.0), "Improve Table performance by increasing the overscan row count" (4.3.0), "Border Radius property for Tables" (5.5.0), and "Better control border styles for Buttons and Tables" (5.8.0) [read: changelog].
- **Dynamic decks need the Developer Program too.** "Generating/rendering entirely dynamic decks and/or surfaces is possible on the Developer Program" [read: https://forum.soundflow.org/-11170, Christian, October 2023]. For ordinary buttons, staff suggest the **Tag** field with `event.tag` for data [read: https://forum.soundflow.org/-2346].
- **No docs page** covers surfaces or tables. The docs navigation has only Decks pages [read: https://soundflow.org/docs].
- **Correction for SonicFlow's comparison.** `Site/index.html` credits SoundFlow's designer with "tables" and dynamic decks "whose keys come from data". Both need SoundFlow's Developer Program [read: repo, `Site/index.html:94,100`; sources above]. The row should say so [inferred].

---

## 6. SoundFlow's site and changelog, 15 December 2026

Fetched at about 03:45 UTC on 15 December 2026, so "since 15 December" covers only the hours since round 18's check.
- **Changelog:** the newest entry is still **SoundFlow 6.2.4, published July 7, 2026** (Nuendo 15, universal `sfcli`, `sfeucon` and `sfpace`, CPU fixes). Above it there is nothing [read: https://soundflow.org/changelog].
- **Home page:** 161,628 bytes, the same size as in rounds 17 and 18, with the same news cards (6.1, 6.0), "Create more. Click less." and "Get 30 days for free" [read: https://soundflow.org/].
- **News:** newest is "SoundFlow 6.0 Released" [read: https://soundflow.org/news].
- **Prices (comparison facts only), unchanged** [read: https://soundflow.org/pricing/personal, …/business]:
  - SoundFlow Free; SoundFlow AI $10 / month; SoundFlow Pro $12 / month; SoundFlow Pro AI $20 / month;
  - Business $249 / user / year; Business AI "Coming soon"; Enterprise "Ask for a quote";
  - "The first 30 days of SoundFlow Cloud Pro are free".
- **No 6.3 or 7:** a web search found nothing [read: search results].
- **No new products** [read: those pages].

---

## 7. Build list for round 20

Ranked by value to SonicFlow users. "Linux" means it can be built and tested here. "Mac" means a real Mac must confirm it.

### 1. Read a table: the `ui.table` action (M; logic and tests on Linux, Accessibility code needs a Mac)
- **Why:** every marker, track or plug-in list in a DAW is an AX table. Today scripts can only walk `ui.dump`'s tree (§1).
- **Build:** `ui.table` takes a window and a table title, plus an index for the second "Memory Locations" table. It returns `{ columns: [...], rows: [{ <column>: text, selected: bool }] }`:
  - it takes column names from a header table, or from AXColumn titles;
  - it reads cell text from the AXStaticText title, else its value;
  - it strips "Selected. " and sets `selected`.
- **Tests:** the row and column assembly is portable and tested against recorded trees.
- **Files:** `Actions/Mac/AX.swift`, `Engine/ActionCatalog.swift`, `Engine/ActionExamples.swift`, `Engine/UIDump.swift`, `docs/actions.md`, `Tests/EngineTests/`.

### 2. Pro Tools Markers deck and memory location calls (M; Linux with simulated tables, Mac to confirm)
- **Why:** this is round 18's item 4, and §1 now names the window's controls. It matches the Live Markers deck.
- **Build:**
  - A **Refresh markers** script: open Window > Memory Locations if closed, read it with `ui.table`, find Number and Name by header title ("Numeration" or "#", "Marker Name" or "Name"), save `markers` to state, then close the window if it was closed.
  - A **Markers** deck: keys from the list that go to a marker with keypad period, number, period, with More and Refresh. A phone tab too.
  - **In the importer:** `memoryLocationsGoto` (`memoryLocationNumber`, `extendSelection`, `useKeyboard`), `memoryLocationsEnsureWindow` (`action`, `restoreWindowOpenState`), `memoryLocationsShowWindow`, `memoryLocationsCreate` (the pop-up's "New Memory Location...", then `name`), `sf.proTools.memoryLocationsFetch().collection['List']` with `name`, `number` and `mainCounterValue`, and `memoryLocationsGotoDelta`.
  - A probe, `pt-memory-locations`: open the window and dump it.
- **Files:** `Packs/pro-tools-starter/commands/pt-refresh-markers.js`, `Packs/pro-tools-starter/decks/`, `ScriptAPI/SoundFlowCompat.swift`, `Engine/SoundFlowScript.swift` (remove names from `missing`), `Engine/Probes.swift`, `Tests/ScriptAPI/soundflow.test.js`, `docs/soundflow-scripts.md`.

### 3. `selectionSetTimecode`, `nudgeSet` and `gridSet` (S; Linux)
- **Build:**
  - `selectionSetTimecode` is `withMode("Timecode", setSelection)`.
  - `nudgeSet({ value })`: find group "Grid/Nudge Cluster" in `Edit: *`, choose the time scale from the "Nudge value" pop-up when the value's format differs (Samuel's format test in §2), click `textFields.first`, type, then press Return.
  - `gridSet({ gridValueName })` chooses from the "Grid Value" pop-up.
  - If the cluster isn't found, fail with "Show the Grid and Nudge controls in the Edit window toolbar".
- **Starter command:** a Pro Tools **Set nudge** with presets for 1 frame, 1 second, 10 ms and 100 ms.
- **Files:** `ScriptAPI/SoundFlowCompat.swift`, `ScriptAPI/Prelude.swift` (`__ptCounter`), `Engine/SoundFlowScript.swift`, `Packs/pro-tools-starter/commands/`, tests. Add the cluster to the `pt-edit-window` probe's questions.

### 4. A list widget on phone surfaces (M for read-only rows that run a command; Linux, with Playwright e2e)
- **Why:** SoundFlow's Table needs its Developer Program (§5). SonicFlow can give everyone a list of markers, tracks or takes on a phone.
- **Build:** a `list` element bound to a state key that holds an array (such as `markers` or `tracks`):
  - tapping a row runs a command with `{{row.<field>}}`;
  - the row whose key matches a "selected" state is lit;
  - it scrolls.
- **Files:** `Engine/SurfaceLayout.swift`, `Surfaces/src/app.ts`, `Server/`, the surface designer in `App/`, `docs/user-guide.md`, `Tests/Surface/e2e.js`.

### 5. X-keys backlights from state (S/M; Linux for the mapping, Mac and hardware to confirm)
- **Build:**
  - a keypad key lights (on, or flash while running) from the same state that lights its Stream Deck key;
  - a test with the 32-byte report from §4, checking that a changed time stamp alone fires nothing.
- **Files:** `Triggers/XKeysProtocol.swift`, `Triggers/Mac/XKeysManager.swift`, `Tests/TriggerTests/`.
- **Also carried from round 18's item 3:** keypads on Connections.

### 6. Fix the SoundFlow comparison rows (S; Linux)
- Say that SoundFlow's surface tables and dynamic decks need its Developer Program (§5).
- Say that SoundFlow has no X-keys LED feedback (§4).
- **Files:** `Site/index.html`, then the site tests.

### 7. AbletonOSC step in setup (S; Mac UI)
- In setup, once Live is picked: **Open Remote Scripts folder**, which creates `~/Music/Ableton/User Library/Remote Scripts` if missing, plus the AbletonOSC link and the existing check.
- **Files:** `App/Onboarding/Onboarding.swift`, `docs/getting-started-live.md`.

### 8. Design boards (S)
- The Pro Tools Markers deck on a phone.
- The list widget in the surface designer.
- The X-keys trigger editor.

### 9. The real-Mac pass (carried, L)
- Run the probes, including the new `pt-memory-locations`.
- Then try rounds 16 to 19 on a real Mac.

---

## 8. Unverified after this pass
- **The Memory Locations columns in Pro Tools 2024 to 2026.** The newest script that reads cells is from January 2025, and it used `title.value` [read: -14480]. Whether a cell's text is in its title or its value in current versions, and whether "#" or "Numeration" heads the number column, needs the probe.
- **Typing into the Nudge field.** What it does, and whether `"000 00 100"` is typed keys, is [inferred]. So is what `searchTitleAfter2019` holds.
- **Pro Tools Search:** whether it can list every marker, not just find one by name, is unchecked.
- **The X-keys report:** the XK-16 Stick report layout is not confirmed against P.I. Engineering's XK-16 page.
- **SoundFlow X-keys LEDs:** the "no LEDs" finding is from absence across the forum, changelog and docs, not from a statement.
