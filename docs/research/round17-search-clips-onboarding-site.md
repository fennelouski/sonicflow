# Round 17 research: Pro Tools Search, clip loops, window configurations, buffer settings, script onboarding, SoundFlow's site

Written 14 December 2026, about 21:00 UTC. Nothing in `/home/user/sonicflow` was changed except this file.

Every fact is marked **[read]** (seen on the page cited) or **[inferred]**. "[read: repo]" means SonicFlow's own source. SonicFlow is free for everyone, forever: nothing here proposes a tier, plan or trial. SoundFlow's prices appear only as comparison facts.

**Repo state** [read: repo, `git log`, `git status`]:
- The script tour is already committed (`a1191ce`), so round 16's item 8 is done.
- Uncommitted: a Pro Tools inserts phone surface with presets (`pt-inserts-phone`, Insert A to E), and `GetStarted.surface` ranking preset surfaces last. That is the carried "surface variables and presets" item, in progress.

Main sources:
- Avid, *Pro Tools Reference Guide 2025.10*: https://resources.avid.com/SupportFiles/PT/Pro_Tools_Reference_Guide_2025.10.pdf ("PT Ref" below).
- Avid, *Pro Tools Shortcuts 2025.10*: https://resources.avid.com/SupportFiles/PT/Pro_Tools_Shortcuts_2025.10.pdf ("PT Shortcuts").
- Avid, *What's New in Pro Tools 2022.4*: https://resources.avid.com/SupportFiles/PT/Whats_New_in_Pro_Tools_2022.4.pdf ("PT 2022.4").
- SoundFlow's API reference, changelog, docs, forum and site, cited per fact.

---

## 1. Pro Tools Search

### What it is and when it came
- **It came in Pro Tools 2022.4, not 2023 or 2024.** The 2022.4 feature list has "Pro Tools Search: Search for Pro Tools commands and objects by name" [read: PT 2022.4, p. 1 and p. 15].
- It is the same in the 2025.10 guide, word for word except "plug-ins" became "plugins" [read: PT Ref p. 31-32; PT 2022.4 p. 15].

### Menu item and shortcut
- **Menu:** Window > Pro Tools Search [read: PT Ref p. 31].
- **Shortcut:** Control+Shift+S on Mac, Start+Shift+S on Windows [read: PT Ref p. 31].
- The Shortcuts guide lists it under the Window menu as "Pro Tools Search | Control+Shift+S | Start+Shift+S" [read: PT Shortcuts p. 52].
- Since 2022.4, users can reassign keyboard shortcuts ("Assign custom keyboard shortcuts to almost any command") [read: PT 2022.4 p. 1]. So Control+Shift+S may be taken on some systems. The menu item is the safer route [inferred].

### What it searches (quoted list)
"Pro Tools lets you quickly search for commands or objects (such as tracks or clips) by name and do any of the following:" [read: PT Ref p. 31]
- "Search commands by name and execute them."
- "Search tracks by name and select them."
- "Search clips by name and select them."
- "Search Memory Locations by name and recall them."
- "Search Track Groups by name and enable or disable them."
- "Search AudioSuite plugins by name and open them."

### AudioSuite and insert plug-ins
- **AudioSuite: yes.** It opens AudioSuite plug-ins by name [read: PT Ref p. 31]. "Open" means the plug-in's window opens; it doesn't say it renders [inferred].
- **Insert plug-ins: no.** The list has no insert plug-ins [read: PT Ref p. 31]. So Pro Tools Search can't put a plug-in on an insert [inferred from the list]. Inserts have their own search inside the Insert selector (round 16, PT Ref p. 1448-1449).
- **Commands by name** is the wider win: any Pro Tools command can be found and run by its name [read]. That makes it a fallback for menu items whose path moved between versions [inferred].

### The steps, and what Return does
1. "Open the Pro Tools Search field" (menu or shortcut) [read: PT Ref p. 31].
2. "In the pop-up search field, type the name of the command or object you want. As you type all matching results are listed below the search field." [read: PT Ref p. 31-32]
3. "If the command or object you want is already selected in the results list, press Return to execute the command or select the object." Or use Up and Down, then Return, or click the item [read: PT Ref p. 32].

So Return acts on whichever result is selected [read]. The guide implies a result is selected as you type, most likely the first, but never says "first" [inferred]. That must be checked on a Mac before a command relies on it.

### What SoundFlow does
- SoundFlow has its own pop-up searches: `audioSuiteSearchPlugins`, `memoryLocationsSearch`, `trackSelectByNameSearch` and `trackShowOnlyByNameSearch` [read: https://soundflow.org/docs/api/interfaces/axprotools].
- Its Pro Tools package binds "Search AudioSuite Plugins" to Control+S, and the pop-up "should appear and be focused" (SoundFlow staff, February 2022) [read: https://forum.soundflow.org/-6720/soundflow-search-window-does-not-get-focussed-when-we-search-for-audiosuite-plugins-or-output-path].
- A SoundFlow Ambassador pointed a user to Pro Tools' own search (Shift+Control+S) to find and select a track, which then scrolls into view (February 2025) [read: https://forum.soundflow.org/-14601].

---

## 2. How SoundFlow's "for each" helpers work

### What the API has
- Three clip loops on `sf.ui.proTools`: `clipDoForEachSelectedClip`, `clipDoForEachClipInTrack` and `clipDoForEachClip` [read: https://soundflow.org/docs/api/interfaces/axprotools].
- `clipDoForEachClip` takes `scope: "InSelection" | "InTrack"` [read: https://soundflow.org/docs/api/interfaces/doforeachclipactionargs].
- All three take `action: () => void`, `executionMode: "Foreground" | "Background"`, `onError: "ThrowError" | "Continue"` and `onCancel` [read: …/doforeachselectedclipactionargs, …/doforeachclipintrackactionargs].
- The result has only `success`, `error` and `userCancelled`: no clip count or clip list [read: …/doforeachselectedclipresult].
- There is also `clipSelectNextFullClip` [read: axprotools index].
- **There is no `trackDoForEachSelectedTrack`** or any track "for each" method in the API index [read: axprotools index]. Track loops are user code (below).

### What the clip loop does, from staff and users
SoundFlow never documented it. These are the pieces:
- **Staff, July 2020:** it "tries to patch it together to form a whole", "works reliably for 80-90% of cases but not for all corner cases", and is limited by "the lack of information from Pro Tools". Asked for a way to count selected clips: "No, not at this time." [read: https://forum.soundflow.org/-2464]
- **Staff, March 2022:** "SoundFlow needs to be in Samples mode to keep track of the current selection while doing its work." "The clipDoForEachSelectedClip is hugely complex internally." Corner cases are "fades, crossfades, etc., overlapping clips". He suggested switching to another time format inside each step and back to Samples [read: https://forum.soundflow.org/-6880].
- **User error, February 2022:** "could not go to next clip through counter selection". The same user saw it switch the main counter to Samples, and saw the second clip extend the selection instead of replacing it [read: https://forum.soundflow.org/-6740/do-for-each-selected-clip].
- **Users, 2022 and 2024:** it "only works if all selected clips are in the same track", and "it doesn't work with multiple tracks at the same time". It "seems to cycle through the fades as well, rather than the clip including the fade" [read: https://forum.soundflow.org/-11862/apply-clip-do-for-each-selected-clip-on-clips-within-different-tracks; https://forum.soundflow.org/-8492].
- **The fix, 14 December 2025 (6.0.9):** "Implemented clipDoForEach with SFX and made it much more stable than previous versions" [read: https://soundflow.org/changelog]. SFX is SoundFlow's in-Pro Tools extension, closed to others.

### The UI steps, reconstructed
The users' own loops show the keys involved [read: https://forum.soundflow.org/-2464; https://forum.soundflow.org/-3604]:
- set the main counter to Samples (`mainCounterSetValue({ targetValue: 'Samples' })`);
- save the selection with `selectionGetInSamples()`;
- press **Control+Tab** once per clip;
- stop when the position stops moving (`if (lastLocation == location()) break`);
- restore with `selectionSetInSamples(...)` and set the counter back.

Avid's names for those keys [read: PT Shortcuts p. 26-27]:
- Control+Tab: "Go to and select next Clip" (also Command+Control+').
- Control+Option+Tab: "Go to and select previous Clip".
- Tab: "Locate cursor to next Clip-boundary/sync point", only when Tab to Transients is off. Command+Option+Tab toggles Tab to Transients.
- Control+Shift+Tab: "Extend selection to include next Clip".

So the non-SFX loop most likely works like this [inferred from the above]:
1. Switch the main counter to Samples.
2. Read the Edit selection's start and end.
3. Put the cursor at the start.
4. Press Control+Tab to select the next clip, then read the new selection.
5. If it starts at or after the old end, stop. Otherwise run the action.
6. Repeat, then restore the selection and the counter.

It doesn't use the Clips list or Edit > Separate [inferred: no staff or user post mentions them, and staff said in 2020 there was no clip count]. Fades are clips to Control+Tab, which is why users saw fades as steps [inferred from -8492].

**Counter fields.** Scripts reach the Edit window counters as `mainWindow.counterDisplay.textFields.whoseTitle.is("Edit Selection Length")` and `"Main Counter"` [read: https://forum.soundflow.org/-10986/increase-edit-selection-length-by-x-amount; search summary of https://forum.soundflow.org/-7098]. "Edit Selection Start" and "Edit Selection End" are [inferred] by analogy. Setting a field needs a click first and `useMouseKeyboard: true` [read: -10986].

**Counting clips** later moved to the Clip List's selected rows, then to Avid's SDK (`sf.app.proTools.getSelectedClipInfo().clips.length`, November 2024) [read: https://forum.soundflow.org/-3604].

### Track loops (user code)
- Staff helper `doForAllSelectedTracks(action)`, October 2020 [read: https://forum.soundflow.org/-3185/how-to-loop-through-all-selected-tracks-and-repeat-an-action-for-each-track]:
  - save `sf.ui.proTools.selectedTrackNames`;
  - for each of `selectedTrackHeaders`, `track.trackSelect()` then `action(track)`;
  - in `finally`, `trackSelectByName({ names: originallySelectedTrackNames })`.
- Users reported it skipping the second track and repeating the first in April 2022 and October 2024. A user's fix walks the saved names by index with `trackGetByName({ name }).track.trackSelect()` [read: same thread].
- For clips on several tracks, the advice is to loop over `selectedTrackNames`, `trackSelectByName({ names: [track], deselectOthers: true })`, then run the clip loop. It needs "Link Track and Edit Selection" on [read: -11862].

### Reliability, in users' words
- "80-90% of cases" (staff, 2020) [read: -2464].
- Breaks with fades, crossfades and overlapping clips (staff, 2022) [read: -6880].
- One track at a time; slower when done per track (users, 2022 and 2024) [read: -8492, -11862].
- SoundFlow's answer was to move it inside Pro Tools with SFX (6.0.9) [read: changelog].

### Where SonicFlow stands
SonicFlow's SoundFlow importer marks `clipDoForEachSelectedClip`, `selectionGet`, `selectionSet`, `selectionGetInSamples`, `mainCounterDoWithValue` and `mainCounterSetValue` as not supported [read: repo, `Engine/SoundFlowScript.swift:12-15`]. `selectedTrackNames`, `selectedTrackHeaders` and `trackSelectByName` are supported [read: repo, `ScriptAPI/SoundFlowCompat.swift:280-308`]. So the track half of the workaround exists. The clip half needs selection and counter helpers first [inferred].

---

## 3. Window configurations

All from PT Ref p. 274-282 and PT Shortcuts p. 44 and 52 [read].

### Window > Configurations
The guide names these items in the submenu:
- **New Configuration**: "Choose Window > Configurations > New Configuration."
- **Window Configuration List**: "Select Window > Configurations > Window Configuration List." Shortcut Command+Option+J shows or hides it.
- **Update Active Configuration**: "Choose Window > Configurations > Update Active Configuration."
- **Auto-Update Active Configuration**: "Select Window > Configurations > Auto-Update Active Configuration."
- **The stored configurations**: "Select the Window Configuration from Window > Configurations." The active one has "a diamond to the left of the Window Configuration Number … in the Configurations submenu".

The guide never shows an ellipsis. Whether the menu reads "New Configuration…" is [unverified].

**How stored items are titled.** SoundFlow staff match them with `/^(\d+):\s+(.+)$/`. A user's script clicks `["Window", "Configurations", "99: PPA_01_WIN CONFIG"]` [read: https://forum.soundflow.org/-2803/select-window-configuration-by-name, September 2020]. So the format is "number, colon, space, name" [read]. Whether 2025.x still uses it is [unverified].

### The numeric keypad
- **Recall:** "press Period (.), the number of the Window Configuration (1–99), and then Asterisk (*)" [read: PT Ref p. 275].
- **Store or replace at a number:** Period, number, then Slash (/) [read: PT Ref p. 274; PT Shortcuts p. 44].
- **Undo or redo a recall:** Period, 0, Asterisk [read: PT Ref p. 275-276].
- All "numeric keypad only" [read: PT Shortcuts p. 44].
- Up to 99 are stored, saved with the session [read: PT Ref p. 274].

### The List's pop-up menu
View Filter, Show Comments, New Configuration, Update <Name>, Edit <Name>, Clear <Name>, Delete All, Insert Slot Before <Name>, Delete <Name> Slot, and Auto-Update Active Configuration [read: PT Ref p. 281-282].

### SoundFlow
- The API has `windowConfigurationSelect({ number })` [read: https://soundflow.org/docs/api/interfaces/selectwindowconfigurationactionargs].
- Staff: the "Select Window Configuration" command "click[s] a menu item in Pro Tools", through macOS only (May 2024) [read: https://forum.soundflow.org/-12693/window-configuration-macro-crashing-pro-tools].
- A user found recall by number "not consistent", which is why people asked for recall by name [read: -2803].

**For SonicFlow** (`pt-window-config` now only presses keypad keys [read: repo, `scripts/make-starter-packs.py:316-323`]):
- Choose the menu item whose title starts with `N: ` (or contains the name), under Window > Configurations.
- Keep the keypad as a fallback.
- The menu works on keyboards with no keypad, and on any Numeric Keypad mode [inferred].

---

## 4. Buffer size in Logic Pro and Ableton Live

### Logic Pro 11, 12 and 13
- **Opening Settings:** "In Logic Pro, choose Logic Pro > Settings, or press Command-Comma (,), then choose the name of the pane that you want to open." The same sentence is on the current page and the 12.0 and 11.1 versions [read: https://support.apple.com/guide/logicpro/logic-pro-settings-overview-lgcp53689108/mac, …/12.0/mac, …/11.1/mac].
- **Pane and tab:** "Choose Logic Pro > Settings (or Preferences) > Audio, click Devices, then adjust the following settings" (published 15 May 2026) [read: https://support.apple.com/en-us/108295].
  - Also "Choose Logic Pro > Settings (or Preferences), then click Audio. Click Devices. Choose the buffer size from the I/O Buffer Size pop-up menu." (published 27 May 2026) [read: https://support.apple.com/en-us/105040].
- **The control:** "I/O Buffer Size pop-up menu". "Logic Pro shows the resulting latency under the I/O Buffer Size menu." [read: 105040]
- **The Devices pane's other controls**, in Apple's order [read: https://support.apple.com/guide/logicpro/audio-devices-settings-lgcpbb81aca5/mac, the 13.0 page; the 12.0 and 11.1 pages have the same control names]:
  - Core Audio Enabled checkbox; Output Device and Input Device pop-ups; Allow Access button;
  - I/O Buffer Size pop-up; Resulting Latency (Roundtrip/Output) display; Recording Delay slider; Processing Threads pop-up;
  - Process Buffer Range pop-up, "Small (512 samples), Medium (1024 samples), and Large (2048 samples)";
  - Multithreading pop-up; Summing pop-up; an **Apply button**, which "Reloads the audio driver with any adjustments made to settings in this window".
- **Another way in:** the control bar's "Sample Rate / Buffer Size" display shows the buffer, "which you can click to choose a different setting from the pop-up menu" [read: same page].
- **Values offered:** Apple doesn't list them. It names "256 samples" as one setting [read: 108295]. A 2021 script shows the item as a plain "256" [read: https://forum.soundflow.org/-5189, via round 16]. The usual list is 32, 64, 128, 256, 512 and 1024, and depends on the device [inferred].
- **New for the build:** after choosing a size, check whether Apply must be clicked. Apple's text doesn't say [unverified].
- Logic 13.0 is now Apple's default guide version [read: the version list on the same page].

### Ableton Live 12
- **Opening Settings:** "open the Settings menu using the shortcut Ctrl , (Win) / Cmd , (Mac), then use the arrow keys to navigate to the Audio page. You can use Tab to move between the options on the Audio page." Esc closes it [read: https://www.ableton.com/en/live-manual/12/accessibility-and-keyboard-navigation/].
- **The rename:** "Live's Preferences menu has been renamed to "Settings"" (Live 12.0) [read: https://www.ableton.com/release-notes/live-12/].
- **The page:** Ableton's manual calls it "Audio Settings" and doesn't name the buffer control. It points to "the built-in program tutorial on setting up the Audio Settings" [read: https://www.ableton.com/en/live-manual/12/routing-and-i-o/].
- **The control's name:** "Buffer Size" on the Audio tab, "starting at 128 samples" [read: https://online.berklee.edu/help/en_US/ableton-live/1971392-how-to-configure-audio-preferencessettings-for-recording-in-ableton-live, third party, via round 16]. Ableton's help articles still return 403 to fetches.
- **Values:** a release-note fix mentions "the buffer size set to 32 samples", so 32 is offered [read: Live 12 release notes]. A search summary of Ableton's help gives 128, 256, 512 and 1024 for Windows [not read first-hand]. Items read like "512 Samples" [inferred].

---

## 5. SoundFlow's onboarding for script authors

### In the app
- **Intro Tour** in the Learn menu, since 3.4.0 (21 December 2019) [read: https://soundflow.org/changelog].
- **"SoundFlow U - interactive tutorial technology"**, 5.6.0 (20 February 2024). The same release fixed "Navigating back and then forward again in a SoundFlow Editor tutorial", so tutorials run in the Editor [read: changelog].
- **6.1.1** (6 February 2026): "Allow SoundFlow tutorials to work with the Editor more dynamically" [read: changelog].
- **Help inside the editor:**
  - "Macro & Script Action Documentation" (5.4.7, August 2023) and "Documentation comments for script actions and their properties" (5.5.0, November 2023) [read: changelog];
  - "Javascript Type Hints for the script editor" (3.x) [read: changelog];
  - the editor is Monaco [read: changelog, "syntax highlighting system (Monaco)"].
- **Autocompletion** [read: https://soundflow.org/docs/how-to/custom-commands/using-code-completion]:
  - "You start any action by typing sf. and the main categories will show up";
  - UI elements show with "the blue icon" and actions "in purple";
  - "I now hit Enter and F2 (while being between the curly braces) to get the list of possible settings";
  - type errors show as a red underline, and hovering shows "Type '"yes"' is not assignable to type 'boolean'".
- **Pick:** "select a UI element and have its corresponding script code automatically added to your script" [read: https://soundflow.org/docs/how-to/custom-commands/pick-ui-elements].
- **New Macro guidance:** "If "All Commands" is selected… clicking "New Macro" will now guide the user through selecting a package" (6.0.9) [read: changelog].

### What a new script looks like
- **Blank.** "Let's first create a blank script by clicking the "New" button. From the popup, select "Script" and then enter the name of the new script." [read: pick-ui-elements doc]
- **A macro turned into a script** starts with comments, such as `//Macro converted to script` and `//Calling command "Select Window Configuration" from package "Pro Tools" (installed from …)`, then `sf.soundflow.runCommand({ commandId: …, props: { … } })` [read: https://forum.soundflow.org/-12693/window-configuration-macro-crashing-pro-tools].
- **No starter code templates.** "Templates" in SoundFlow means Command Templates: scripts with typed properties and presets [read: https://soundflow.org/docs/how-to/custom-commands/command-templates]. No doc or changelog entry mentions starter scripts [inferred from absence].
- **No tour made for the script editor.** None is named in the docs or changelog. The docs teach scripting through pages: code completion, Pick, error handling, architecture, adapting for SFX, and outside JavaScript tutorials [read: https://soundflow.org/docs nav; https://soundflow.org/docs/how-to/custom-commands/javascript-resources].
- **AI doesn't write scripts.** A search summary of Sound On Sound's SoundFlow 6 review says scripting stays in the full editor, and Session Assistant is a chat that runs actions [not read first-hand: https://www.soundonsound.com/reviews/soundflow-6]. The Session Assistant page lists only actions, such as tracks, routing, markers and "Any Pro Tools menu item, by natural language" [read: https://soundflow.org/session-assistant].

### SonicFlow compared
- SonicFlow already has a script tour: code, Insert, Check, Dry run, console and the API reference [read: repo, `Engine/EditorTour.swift:50-64`, `a1191ce`].
- Its six Command Templates all make macros [read: repo, `Engine/CommandTemplates.swift:28-75`].
- New script opens empty (`.script(source: "")`) [read: repo, `App/Library/LibraryScreen.swift:67`].
- So both start blank. A commented starter script, and a few script templates, would put SonicFlow ahead [inferred].

---

## 6. SoundFlow's marketing site today

Fetched about 20:45 UTC on 14 December 2026.

### Nothing new since November 2026
- The home page HTML is byte-for-byte the same size as at 05:44 UTC today (161,628 bytes), and its text matches round 14's notes [read].
- **Changelog:** the newest entry is still **6.2.4, 7 July 2026**. That release added Nuendo 15, universal binaries for `sfcli`, `sfeucon` and `sfpace`, and CPU fixes [read: https://soundflow.org/changelog].
- **News page:** the newest card is "SoundFlow 6.0 Released" [read: https://soundflow.org/news].
- `/blog` returns 404 [read].
- A search found no SoundFlow 6.3 or 7 [read: web search, no hits].

### Home page, top to bottom [read: https://soundflow.org/]
1. **Nav:** Product, Learn & Docs, Apps & Store, Help, Forum, Pricing, Sign in, **Get started for free**.
2. **Strap line:** "The future of automation is here".
3. **Two news cards:**
   - "SoundFlow 6.1 Released": the Session Assistant and Learning Assistant, "Control Pro Tools with your voice… No learning curve. No scripting required." Button: Read more.
   - "SoundFlow 6.0 Released": "built directly into Pro Tools 2025.10". Button: Read more.
4. **Hero:** "Create more. Click less." / "Have SoundFlow do the boring work for you". Buttons: **Get 30 days for free** and **Download now (macOS)**.
5. **"Trusted by the industry"**, with logos: Apple, Audible, NBC Universal, Nordisk Film, NYT, PS Studios, Sony SPE, Spotify, Starz and WB Studios (logo file names) [read: page HTML].
6. **Four feature blocks:**
   - Deep Stream Deck integration;
   - Design your own touch surfaces ("iPhone, iPad or Android tablet");
   - Automate your work with easy macros;
   - With programmable knobs (Stream Deck +).
7. **"See our official integrations"**.
8. **"Work like the pros"**: "See how our Artists use SoundFlow", @soundflowapp.
9. **"Join the revolution"**, with **Get 30 days for free**.
10. **"SoundFlow features at a glance" / "More than macros"**, eight tiles: Stream Deck Integration, Powerful Scripting Engine, Cloud-Based Sharing, Deep DAW Integration, Advanced Trigger System, Multi-Step Macros, Hands-Free Voice Control, Pro Community & Support.
11. **"SoundFlow Cloud Avid Edition"**: "a free edition of SoundFlow to many users of Pro Tools". Button: Read more.
12. **"Check out our store"**: "Access thousands of free macros, decks and scripts". Button: Store.
13. **Testimonials:** Andrew Scheps, Gavin Whelehan, Chris Shaw, Steve Bissinger.
14. **"Start your free 30-day trial today"**, with **Get me 30 days for free now**.
15. **Older news cards:** 5.8, Logic Pro Integration (5.6), Sibelius Integration (5.7), Sonoma Support.
16. **Footer:** Product, Support, Company, Legal.

Other pages linked from the home page: `/session-assistant`, `/apps/bounce-factory`, `/avid`, `/developers/sfx`, `/integrations/pro-tools`, `/integrations/logic-pro` and `/integrations/sibelius` [read: page links].
- **Bounce Factory 2** says "you'll no longer need to pay for SoundFlow to use Bounce Factory. Bounce Factory is available directly inside of Pro Tools, from the SoundFlow panel", and has a 30-day trial of "Bounce Factory Pro" [read: https://soundflow.org/apps/bounce-factory].

### Prices (comparison facts only)
- **Personal** [read: https://soundflow.org/pricing/personal]:
  - SoundFlow Free;
  - SoundFlow AI, $10 / month;
  - SoundFlow Pro, $12 / month;
  - SoundFlow Pro AI, $20 / month;
  - "The first 30 days of SoundFlow Cloud Pro are free."
- **Business** [read: https://soundflow.org/pricing/business]:
  - SoundFlow Business, $249 / user / year;
  - Business AI, "Coming soon";
  - Enterprise, "Ask for a quote".

These match SonicFlow's comparison table [read: repo, `Site/index.html`]. No site change is needed for prices.

---

## 7. What SoundFlow has that SonicFlow lacks, ranked

Ranked by how much a Pro Tools, Logic or Live user would miss it. "Known" means the WORKLOG or the site already lists it.

1. **For each selected clip, plus selection and counter helpers** (Pro Tools; known, mechanism now found).
   - Post editors run AudioSuite, renames and exports per clip.
   - SoundFlow: three clip loops and `selectionGet/Set(InSamples)` [read: axprotools].
   - SonicFlow: none of them [read: repo].
2. **AudioSuite by name, with render and options** (Pro Tools; partly known).
   - SoundFlow: `audioSuiteOpenPlugin`, `audioSuiteSetOptions`, `audioSuiteRender`, `audioSuiteSearchPlugins` and a Control+S search pop-up [read: axprotools; -6720].
   - SonicFlow: Invert, Normalize and Reverse only [read: repo, `Packs/pro-tools-starter/commands/pt-as-*`].
   - Pro Tools Search gives a route to any AudioSuite plug-in [read: §1].
3. **Pick a track, marker or group by name from a list** (Pro Tools; not mentioned).
   - SoundFlow: `trackSelectByNameSearch`, `trackShowOnlyByNameSearch`, `memoryLocationsSearch`, `groupsActivate` [read: axprotools].
   - SonicFlow: Scroll to Track and recall by number [read: repo, `pt-scroll-to-track`, `pt-memory-location`].
   - Pro Tools Search covers tracks, memory locations and groups by name [read: §1].
4. **Window configuration by name** (Pro Tools; not mentioned).
   - SoundFlow users do it through the "N: Name" menu items [read: -2803].
   - SonicFlow: by number, keypad only [read: repo].
5. **Mix passes, Bounce Factory style** (Pro Tools; partly known).
   - SoundFlow: Bounce Factory 2, now inside Pro Tools [read: bounce-factory page].
   - SonicFlow: Print mix, Print stems and Alt versions [read: repo; round 12 §3].
6. **HID keypads (X-Keys), Eucon and voice triggers** (all DAWs; known: the site says "no HID keypads, Eucon or voice yet") [read: repo, `Site/index.html`].
7. **Show only tracks with active clips; show and hide tracks by name** (Pro Tools; partly known).
   - SoundFlow: `trackShowOnlyTracksWithActiveClips`, `trackShowByName`, `trackVisibilityHideSelected` [read: axprotools].
   - SonicFlow's importer marks `trackShowByName` unsupported [read: repo, `Engine/SoundFlowScript.swift:11`].
8. **Post clip tools: spot dialog, sync clips to markers, field recorder channels** (Pro Tools post; not mentioned).
   - SoundFlow: `clipOpenSpotDialog`, `clipSyncClipsToMarkers`, `clipSelectNextFieldRecorderChannel` [read: axprotools].
9. **Learn-panel tutorials for the DAW itself** (Pro Tools; known): "Welcome to Pro Tools", "Recording Audio" and others (round 14 §2).
10. **Tables on touch surfaces** (all; known: "No tables yet") [read: repo, `Site/index.html`].
11. **AI Session Assistant** (Pro Tools; known). It's paid there. It's left last because SonicFlow has no AI service to offer free.

---

## 8. Prioritized build list for round 17

"Linux" means it can be built and tested here. "Mac" means a real Mac must confirm it before the command is trusted.

### 1. Pro Tools Search commands (S). Linux for packs; Mac to confirm.
- **Why:** one keyboard route to AudioSuite by name, tracks, memory locations, groups and any command, on every Pro Tools since 2022.4. It closes gaps 2 and 3 cheaply.
- **Build:**
  - `pt-search` with input `{{name}}`. Steps: Window > Pro Tools Search (menu first, Control+Shift+S as a fallback), wait for a focused text field, type the name, wait about 300 ms, press Return.
  - Presets: AudioSuite Reverse, Normalize, Gain, Time Shift and Pitch Shift; "Select track…" and "Go to marker…" that ask for the name.
  - A Search key on the Editing deck.
  - In the SoundFlow importer, map `memoryLocationsSearch` and `trackSelectByNameSearch` to it.
  - Tests: pack lint, and the compatibility test.
- **Check on a Mac:**
  - the search field's AX role and focus;
  - whether the first result is selected as you type, and what Return picks;
  - whether an AudioSuite result opens the plug-in window;
  - how results are labelled (by kind?);
  - whether the menu item title is exactly "Pro Tools Search".

### 2. Window configurations by name, through the menu (S). Linux; Mac to confirm.
- **Why:** recall by number is unreliable for users and needs a keypad. Names are what people remember.
- **Build:**
  - `pt-window-config` takes a number or a name. It chooses Window > Configurations > the item matching `^N: ` or containing the name (`ui.popUpFind`-style matching), and falls back to the keypad's `. N *`.
  - New commands: "Window Configuration List" (Command+Option+J), "New window configuration" (menu), "Update active configuration".
  - Compat: map `windowConfigurationSelect({ number })`.
- **Check on a Mac:** the submenu titles and any "…"; the `N: Name` format on 2025.x and 2026.x; whether the keypad route works in every Numeric Keypad mode.

### 3. Probe recipes for the Mac pass (M). Linux to build; run once on a Mac.
- **Why:** about 20 items are unverified, and each is an AX question. One scripted pass answers them together.
- **Build:**
  - `sonicflow-cli probe <recipe> --json`: opens a window, dumps its AX tree (roles, titles, values, menu items), closes it, and writes one JSON file.
  - Recipes: Pro Tools Search pop-up, Playback Engine, an insert selector menu, Window > Configurations, the Edit window counters; Logic Settings > Audio > Devices; Live Settings > Audio.
  - Use the existing UI inspector code. Test the recipe runner with a stand-in tree.
- **Check on a Mac:** nothing first. It is the check.

### 4. Selection and counter helpers (M). Linux engine; Mac to confirm.
- **Why:** this comes before item 5. On their own they let imported scripts save and restore the selection.
- **Build:**
  - Script and compat calls: `selectionGet`, `selectionSet`, `selectionGetInSamples`, `selectionSetInSamples`, `mainCounterSetValue`, `mainCounterDoWithValue`.
  - Read the Edit window's counter fields (`Edit Selection Start`, `End`, `Length`). Set by clicking a field and typing, as forum scripts do with `useMouseKeyboard`.
  - Switch the main counter through View > Main Counter > Samples, and restore it in a `finally`.
- **Check on a Mac:** the counter field titles (only "Edit Selection Length" and "Main Counter" are read); typing into them; the View > Main Counter item titles.

### 5. For each selected clip (L). Linux model tests; Mac to confirm.
- **Why:** the most-asked loop in SoundFlow scripts, and SoundFlow itself rates its non-SFX version "80-90%".
- **Build:**
  - `clipDoForEachSelectedClip`, `clipDoForEachClipInTrack`, `clipDoForEachClip({ scope })` on top of item 4:
    1. save the selection in samples;
    2. go to its start;
    3. press Control+Tab;
    4. read the selection, and stop when the start passes the saved end or stops moving;
    5. run the action;
    6. restore the selection.
  - Options: skip clips shorter than a set length, to step over fades.
  - Per track: loop `selectedTrackNames` with `trackSelectByName`.
  - Test against a simulated timeline with fades, crossfades and gaps.
  - Say plainly on the site that it is one track at a time.
- **Check on a Mac:** what Control+Tab selects next to fades and crossfades; whether "Link Track and Edit Selection" matters; speed.

### 6. Buffer size for Logic and Live (S). Linux packs; Mac to confirm.
- **Why:** carried. The control names are now confirmed for Logic.
- **Build:**
  - **Logic:** Logic Pro > Settings > Audio (accept "Audio" or "Audio…"), the Devices tab, the "I/O Buffer Size" pop-up, an item equal to "64" or starting "64 ", Apply if it's enabled, then close.
  - **Live:** Command+Comma, the Audio tab, a "Buffer Size" element, "64 Samples". If it isn't found, stop with "Set Buffer Size on Live's Audio page".
  - Both confirm before the first change.
- **Check on a Mac:** whether Logic's Apply is needed for the buffer; the item titles; whether "Devices" is a tab or a segment; whether Live exposes "Buffer Size" to AX.

### 7. AudioSuite by name in the compat layer, and more AudioSuite commands (S/M). Linux.
- **Why:** gap 2. Imported AudioSuite scripts fail today.
- **Build:**
  - Map `audioSuiteOpenPlugin({ category, name })` to the AudioSuite menu path, and to Pro Tools Search (item 1) when the category is missing.
  - `audioSuiteRender` clicks Render in the plug-in window.
  - Add Gain, Time Shift, Pitch Shift and Vari-Fi commands with presets.
- **Check on a Mac:** AudioSuite window title and Render button title; menu categories on 2025.x.

### 8. A starter script and script templates (S). Linux engine; Mac for UI.
- **Why:** SoundFlow scripts start blank too. A commented starter and four templates make the script tour land on something useful.
- **Build:**
  - New script opens with a few commented lines (`await` a menu click, a log, where the reference is).
  - Script templates in `Engine/CommandTemplates.swift`:
    - loop over selected tracks with restore (the safe version of the forum helper);
    - ask then type;
    - menu with a fallback;
    - a Pro Tools Search call.
  - Test that each passes Check and dry-runs.
- **Check on a Mac:** the template picker shows script templates.

### 9. Track list on the phone (M). Linux, e2e.
- **Why:** gaps 3 and 10, and the carried "data-driven decks". A tap-to-select list of tracks or markers is what SoundFlow's search pop-ups do.
- **Build:**
  - A `list` surface item fed by a command result (track names) that runs a command with the tapped row as input.
  - A Pro Tools "Tracks" phone surface.
  - e2e: tap a row, check the run's input.
- **Check on a Mac:** reading track names on a large session within a few seconds.

### 10. X-keys and other HID keypads as triggers (M). Linux protocol; hardware needed.
- **Why:** gap 6. Post editors use X-keys, and SonicFlow already reads Stream Decks over HID.
- **Build:** a keypad table like `StreamDeckProtocol` (vendor 0x05F3 [inferred from memory, not read], per-model key maps from P.I. Engineering's public docs), key down and up triggers, a device trigger, and tests. Read the docs first: no IDs are verified here.
- **Check on a Mac:** one real keypad.

### 11. Site refresh (S). Linux.
- **Build:**
  - Comparison rows: window configurations by name, Pro Tools Search commands, and the script tour (shipped).
  - "Checked on" stays 14 December 2026: SoundFlow's site and prices haven't changed.
  - FAQ: say which Pro Tools commands need 2022.4 or later (Pro Tools Search).

**Which need a Mac before shipping as "works":** 1, 2, 4, 5, 6 and 7 (Pro Tools or Logic or Live UI), 8 (UI only), 9 (track names) and 10 (hardware). Items 3 and 11 don't.

---

## 9. Unverified after this pass

- **Pro Tools Search:**
  - whether the first result is selected automatically;
  - what an AudioSuite result does on Return;
  - the pop-up's AX roles;
  - whether results show their kind.
- **Window > Configurations:**
  - ellipses in "New Configuration";
  - the `N: Name` item format on 2025.x and 2026.x;
  - the keypad recall under each Numeric Keypad mode.
- **Counter fields:** the "Edit Selection Start" and "Edit Selection End" titles are inferred, not read.
- **Control+Tab next to fades:** that fades count as clips is inferred from one user report.
- **Logic:**
  - the I/O Buffer Size item titles;
  - whether Apply is needed;
  - whether Settings > Audio carries "…".
- **Live:**
  - the "Buffer Size" title (third-party source only);
  - the item format;
  - AX exposure.
- **Sound On Sound's statement** that Session Assistant doesn't write scripts was read as a search summary only.
- **X-keys:** vendor and product IDs aren't checked here.
- **Not read:** Ableton help articles (403); Avid's web "What's New 2022.4" page (Cloudflare 403). The 2022.4 PDF was read instead.
