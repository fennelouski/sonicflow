# Round 24 research: Logic patches, onboarding, utility gaps, Cubase and Nuendo, the site

Written 15 December 2026. Each claim is marked [read: source] or [inferred]. "repo:" is a path in `/home/user/sonicflow`.
SonicFlow is free for everyone, forever. Nothing here proposes a tier, trial or paywall. SoundFlow's plans appear only as facts.
Round 23's findings are not repeated (see repo `docs/research/round23-rx-live-logic-site.md`). Apple's guide pages answered this time (no 429).

Short names for sources:
- **G13** = Logic Pro User Guide 13.0, `https://support.apple.com/guide/logicpro/<topic>/mac`. Topics: `load-patches-into-your-project-lgcp99b1d91a`, `save-and-manage-your-sounds-lgcpfc33eb3c`, `search-for-sounds-in-the-browser-lgcp2f2c0c15`, `browser-interface-lgcpe9cc40af`, `work-with-channel-strip-settings-lgcp35966da6`, `track-header-overview-lgcpe53c68af`, `global-commands-lgcp02bf31b6`.
- **G12** = the same guide at 12.3 (`…/<topic>/12.3/mac/26.0`): `library-interface-lgcpe9cc40af`, `search-for-patches-by-name-lgcp462df305` (11.2's text is identical [read: diff]), `global-commands-lgcp02bf31b6`. **G11** = 11.2: `save-custom-patches-lgcpe0e71c76`, `global-commands-lgcp02bf31b6`.
- **RN** = `https://support.apple.com/109503` (latest listed: Logic Pro 13.0.1).
- **F-n** = `https://forum.soundflow.org/-n`.

---

## 1. Logic Pro patches

### 1a. Logic 11.x and 12.x: the Library
| Job | How | Source |
|---|---|---|
| Show/Hide Library | **Y** (key table row "Show/Hide Library") | [read: G11, G12 global commands] |
| Menu | **View > Show Library**; while shown, **View > Hide Library** | [read: G12 library-interface; F-12810 script, 5 March 2026] |
| Control bar | a Library button; SoundFlow's object calls it `controlBar.viewLibraryButton`, a checkbox (value 0 or 1) | [read: G12; F-12810] |
| Search field | "located just below the patch icon in the Library". Type, and "Search results appear below the Search field. You can audition patches by clicking them" | [read: G12 search-for-patches-by-name] |
| Load a patch | select the track, then click a patch in the results or the category and patch columns; Up and Down Arrow move through the list | [read: G12; round 23 §3] |
| Save | "Click the **Save** button in the lower-right corner of the Library", name it in the dialog; it goes to **User Patches** | [read: G11 save-custom-patches] |
| Other buttons | **Revert**, **Delete**, **Save**, a **View** pop-up (all or by sound pack), an **Options** pop-up (default patch, merge) | [read: G12 library-interface] |
| Next/previous patch | **]** and **[** ("Next Patch, Plug-in Setting or Sampler Instrument"); same keys in 13 | [read: G11, G12, G13 global commands] |

**Accessibility, from a SoundFlow staff script that loads Library patches by name** [read: F-12810, post of 30 August 2024]:
- The path is `mainWindow` > group described "Library" > group described "Library" > first group > first split group > its groups. Item 1 holds the **search text field**. The script sets its value, then performs **AXConfirm**. Item 2 holds a scroll area with a table; each `AXRow`'s first child's first child has the patch name as its value.
- Selecting a row "needs a mouse click": "the UI elements are not responding to the .elementClick() method". The script clicks the row's position.
- A 2026 version walks the columns of an `AXBrowser` described "Library". Cell values can start with "downloadable ". The Library group is the main window's group 2 when the inspector is shown, otherwise group 1 [read: F-12810, 5 March 2026].
- For SonicFlow: one `ui.setValue` on the search field, a confirm (Return), then `mouse.click` on the found row. A `ui.click` alone may not select it [inferred from the staff note]. A Mac probe should confirm.

### 1b. Logic 13: the Browser replaces the Library
- **B** shows or hides the Browser; **Y** is now Smart Controls; **Command-F** is "Search in Browser" [read: G13 global commands; RN]. Menu: **View > Show Browser** [read: G13 browser-interface].
- Browser controls: **Search field**, **Link to Selection** button, **Replace Mode** button, **All Filters**, results list, **More** button (…), navigation sidebar (All, Loops & One-Shots, Instruments, Effects, Locations) [read: G13 browser-interface, search-for-sounds].
- **Typing in the search field opens a list.** Choose **"Name Contains"** near the top to search by name. Pressing **Return** instead picks **"Sounds like"**, a natural-language search. It needs Apple silicon and returns up to 1,000 results sorted by similarity [read: G13 search-for-sounds]. So a "load patch by name" command must not press Return after typing. It should choose Name Contains [inferred].
- **Replace mode is on by default.** "Selecting a patch from the Browser's results list automatically replaces the patch on the selected track if the track and the patch you select have the same type." Link to Selection is also on by default [read: G13 load-patches]. So moving the selection with an arrow key loads each patch it passes [inferred].
- Load onto the selected track: **Command-Enter** (guide) or **Command-Return** (RN). Also: Control-click > **Replace Patch**, or drag onto the track header. New track with the patch: **Enter** (guide), **Return** (RN), or Control-click > **New Track with Patch** [read: G13 load-patches; RN]. The guide and RN name different keys. Try Return first and fall back to keypad Enter [inferred].
- **Save a track as a patch:** Control-click the track header and choose **Save as Patch**. Or, in a patch view, open **More** (…) below the results and choose **Save Patch for Selected Track**. Name it, then click **Save**. It appears under **Your Patches** in Locations [read: G13 save-and-manage].
- Region to Browser: **File > Export > Add to Browser**, or Control-Shift-O [read: G13 save-and-manage].
- Patch merging: More > **Enable Patch Merging**. The buttons are MIDI Effects, Instruments, Audio Effects and Sends [read: G13 load-patches].
- In the inspector channel strip, the "Browser Focus triangle next to a plug-in slot or the Setting button" opens the Browser on its presets or patches [read: RN].

**Track header context menu in 13, as documented** [read: G13 save-and-manage, track-header-overview]:
- **Save as Patch**;
- **Track Header Components** (a submenu of ticks);
- **Configure Track Header** (also Track > Configure Track Header, Option-T).

Other items aren't in the pages read. Probe the menu with `ui.rightClick` and `@menu` [inferred].

### 1c. The channel strip "Setting" pop-up (11 to 13)
- Apple calls it "the **Setting** button at the top of the channel strip" [read: G13 work-with-channel-strip-settings].
- Its fixed items: Next / Previous Channel Strip Setting, Copy / Paste Channel Strip Setting, **Paste Plug-ins Only**, **Paste Sends Only**, **Remove All Effect Plug-ins**, **Remove Empty Insert Slots**, **Remove Bypassed Plug-ins**, **Remove All Sends**, **Reset Channel Strip**, "**Save Channel Strip Setting as**", **Delete Channel Strip Setting**, **Save as Performance**. Saved performances sit in a Performance folder [read: same].
- Setting paths in staff examples: `["Vocals", "Vocal Startup1"]` and `["User Channel Strip Settings", "Reverb Startup1"]`. SoundFlow's **Recall Track Preset** template takes "Inspector Left" or "Inspector Right" plus such a path [read: F-12080, 11 March 2024]. Leave out a leading "Channel strip settings" level, as in `["Legacy", "1 FM Synth"]` [read: F-13874].
- **Accessibility name: not found in any public script.**
  - A 2022 staff script finds Mixer channel-strip buttons by `AXDescription` inside a group described "Mixer" and an `AXLayoutArea` described "Mixer". It picks the output button by its 58×18 size, so the buttons may have no telling title [read: F-8201; inferred].
  - Staff then said "I don't believe we support Logic popup menus… they had a bunch of issues" [read: F-8201].
  - A 2025 staff script does use `popupMenuSelect` on the Mixer's `AXMenuButton` described "Options". Its comment: "When a popup menu is open in Logic Pro it's first child element is an AXMenu" [read: F-16168].
  - Track headers: a group described "Tracks header"; `AXSelectedChildren` gives the selected one; its `AXDescription` holds the name in curly quotes [read: F-16168].
- Not on Keyboard Maestro's forum or in AppleScript posts that could be found [read: web search, no hit].
- For SonicFlow: `ui.popUpFind` must find the menu as a child of the button, not as a separate window. It also needs a Mac probe for the button's description (`logic-setting-popup`, round 23 item 8) [inferred].

### 1d. What to add to the Logic starter (all free)
- **Show Library**: Y, with `appVersions <13`. **Next/Previous patch**: ] and [, all versions; the pack has neither [read: repo `Packs/logic-pro-starter/commands/` list; the Smart Controls command already uses step `appVersions`].
- **Load patch by name**:
  - 13: Cmd-F, type `{{patch}}`, choose "Name Contains", Down Arrow (Replace mode loads it), or Cmd-Return.
  - 11/12: Y if hidden, set the search field, Return, then click the row whose name matches.
- **Save track as patch**: 13 through right-click > Save as Patch; 11/12 through the Library's Save button. Then fill in the name and press Save.
- **Setting pop-up items** with no default key (each a `ui.popUpFind`/menu path on the Setting button): Reset Channel Strip, Remove Bypassed Plug-ins, Remove Empty Insert Slots, Remove All Sends, Paste Plug-ins Only, Paste Sends Only. Also **Recall channel strip setting by path** [inferred; all titles read from G13].
- **Add region to Browser** (13): Control-Shift-O [read: G13].

---

## 2. Onboarding: SoundFlow's first run against SonicFlow's

**SoundFlow** (unchanged since round 21, re-checked) [read: repo `docs/research/round21-onboarding-site-logic-keys.md` §1a; https://soundflow.org/docs/getting-started/install-soundflow]:
- Pro Tools 2025.10+ installs it. Other users download it after an account, an email link, a questionnaire and a trial.
- Then Accessibility, **Sign In**, a Welcome screen with global keys (Ctrl+F1 opens the Editor), and Official Integrations ticks.
- Then the Quick Start (device and Finder deck), and Stream Deck setup from the menu bar: quit Elgato's app, stop it starting at login with an admin password, restart, identify by colour.
- **SoundFlow Free** (with Pro Tools) gives 1,700+ Pro Tools macros and Keyboard, MIDI & OSC triggers. Stream Decks, the phone app, the Logic/Live content and the Store need a paid plan or the trial. Prices: AI $10, Pro $12, Pro AI $20 a month; the first 30 days of Cloud Pro are free [read: https://soundflow.org/pricing/personal; repo round 22 §1].
- SoundFlow "automatically runs in the background" once installed. Its bypass key is Ctrl+Esc [read: round 21 §1a, icon page].

**SonicFlow** [read: repo `App/Onboarding/Onboarding.swift`, `docs/user-guide.md`]:
- Welcome, Permissions, Make it yours, then Run your first command, with Check my DAW, Make your own and Open at login. Round 21's gaps are built: login item, menu-bar line, check per DAW, translocation, SoundFlow holder.

**Five gaps left, each with a small change:**
1. **iZotope RX isn't in setup, though its pack ships.**
   - Setup's DAW chips are Pro Tools, Logic Pro, Ableton Live and Something else. `packChips`, `dawPacks` and `bundled` lack `izotope-rx-starter` [read: `Onboarding.swift:250,331-338`]. `SetupCheck.englishMenus` has no RX entry, so there's no "Check my RX" [read: `Engine/SetupCheck.swift:13-17`].
   - The guide's "New here?" lists three getting-started pages, and "comes with starter packs for Pro Tools, Logic Pro and Ableton Live" leaves out RX and Live over OSC [read: `docs/user-guide.md:5,13`].
   - **Change:** add an "iZotope RX" chip mapped to `izotope-rx-starter`, add it to `bundled`, add `"com.izotope.RX": ["Modules"]` to `englishMenus` (RX has a Modules menu, round 23 §1c [read]), and fix both guide lines.
2. **"Something else" leads nowhere.**
   - The Make your own card offers only Finder and picked DAWs that a pack covers (`FirstCommand.apps(daws:)`) [read: `Engine/FirstCommand.swift:36-40`]. A Cubase, Nuendo, Reaper or Studio One user's first macro can't target their own app.
   - **Change:** when Something else is picked, add the running regular apps whose menu bar can be read, with their File/Window items checked the same way, using `AXFinder.allPaths` as for open DAWs [inferred].
3. **SoundFlow can take the Stream Deck back at the next login.**
   - `ElgatoNotice` shows **Login Items** only when the holder's name starts with "Elgato" [read: `App/Studio/ConnectionsScreen.swift:280`]. SoundFlow runs in the background from login [read: round 21].
   - **Change:** show Login Items for SoundFlow too, with "Remove SoundFlow from Login Items, or it takes the Stream Deck again after a restart". Whether SoundFlow uses a login item or a launch agent needs a Mac [inferred].
4. **Both apps can answer the same key.**
   - SoundFlow Free keeps Keyboard/MIDI/OSC triggers active while it runs [read: pricing rows]. SonicFlow's conflict warning knows macOS's and the DAW's keys, not SoundFlow's [read: round 21 §1c item 4 on `KnownShortcuts`].
   - **Change:** if `org.soundflow.sfsx` is running at step 3, say: "SoundFlow is open. Its shortcuts still run; if a key does two things, quit SoundFlow or bypass it with Ctrl+Esc" [inferred; bypass key read].
5. **The import chip assumes scripts.**
   - "Bring my SoundFlow scripts" fits paid users who wrote scripts. A SoundFlow Free user has built-in commands and triggers, not scripts [read: pricing table; `Onboarding.swift:334`].
   - **Change:** relabel it "Paste SoundFlow scripts I wrote". Add a migration-guide section, "From SoundFlow Free", that maps common built-in Pro Tools jobs to starter commands and says triggers must be re-learned (Learn) [inferred].

---

## 3. Utility gaps against soundflow.org, by how often users would need them

Already matched, so not gaps [read: repo `docs/user-guide.md`; `Engine/ActionCatalog.swift`]:
- Command Templates (inputs and presets);
- macros;
- surfaces (designer with XY pads, lists and presets);
- deck designer;
- Stream Deck + dials;
- MIDI triggers and output (`midi.sendNote`/`sendCC`, a virtual source);
- app and window triggers.

| Pri | Gap | SoundFlow fact | Who needs it | Cheap version for SonicFlow |
|---|---|---|---|---|
| 1 | **Logic patches and Setting pop-up** | "Recall Track Presets and Channel Strip settings" [read: round 23] | music, daily | §1d |
| 2 | **Cubase and Nuendo** | "New Official Packages for Pro Tools, Cubase & Nuendo" (5.0.4, January 2022); Cubase 15 (6.0.2), Nuendo 15 (6.2.4) [read: https://soundflow.org/changelog]. A 6 December 2026 report says "Cubase 16 not recognized" on 6.2.4 [read: F-19426]. Store: four community Cubase/Nuendo packages, none by SoundFlow [read: https://soundflow.org/store/tag:app:nuendo] | post (Nuendo), music (Cubase) | below |
| 3 | **Voice** | "Hands-Free Voice Control: Use voice commands to trigger SoundFlow scripts" [read: soundflow.org home]; the AI assistants take speech on paid AI plans [read: pricing] | both, occasional | A docs page: macOS Voice Control's custom commands can press a keyboard shortcut, so "Print mix" can press a SonicFlow trigger, offline and free [inferred; check on a Mac]. Then the site's "no voice yet" can change |
| 4 | **Ask in plain words** (Session/Learning Assistant) | Pro Tools only, paid AI plans after starter credits [read: pricing; repo round 17] | both | No AI service. A palette that also matches words in descriptions and a synonym list ("louder" finds clip gain) [inferred] |
| 5 | **Sibelius** | "900+ Sibelius commands" [read: repo `Site/index.html` row]; `/integrations/sibelius` is linked from the home page [read] | composers | Starter pack later (L); bundle ID unverified |
| 6 | **Eucon** | `sfeucon` binary; "Eucon Integration" pricing row [read] | post with Avid S-series | Needs Avid's SDK; leave it [inferred] |

**Cubase/Nuendo: the cheap win.**
- **Bundle IDs carry the major version**:
  - `com.steinberg.cubase13` and `com.steinberg.nuendo11` [read: https://doesitarm.com/app/cubase, …/nuendo];
  - `cubase12` to `cubase15`, `nuendo14`, `nuendo15`, plus `com.steinberg.cubasepro` and bare `com.steinberg.cubase` / `nuendo` [read: https://raw.githubusercontent.com/sp80808/XPadInput/HEAD/Sources/XPadCore/HostMIDIContext.swift:404-412];
  - `cubase14` and `cubase13` [read: https://raw.githubusercontent.com/create-collective/create-companion/HEAD/catalog/cubase.json].
  - `cubase16` (released 4 November 2026 [read: search summaries of soundonsound.com and sonicstate.com]) follows the pattern [inferred].
- **So:**
  - (a) Add `com.steinberg.cubase` and `com.steinberg.nuendo` to `AppFamily.families` (repo `Engine/AppFamily.swift:7-9`).
  - (b) Better, let a family match `prefix + digits`, so Cubase 17 works on its first day. SoundFlow currently needs a release per version [read: changelog entries per version; inferred].
  - Add names to `AppNames` and Connections.
- **Default keys** (Cubase Pro 14 Operation Manual, Steinberg writes "Ctrl/Cmd") [read: https://steinberg.help/r/cubase-pro/14.0/en/cubase_nuendo/topics/key_commands/key_commands_{file,edit,transport}_category_c.html]:
  - **File:** Save Cmd-S, Save As Shift-Cmd-S, **Save New Version Opt-Cmd-S**.
  - **Edit:**
    - Undo Cmd-Z, Redo Shift-Cmd-Z;
    - **Split At Cursor Opt-X**, Split Range Shift-X;
    - Duplicate Cmd-D, Repeat Cmd-K;
    - Mute M, Solo S, Record Enable R, Snap J, Auto-Scroll F;
    - Rename Selected Events F2;
    - Find Track/Channel Cmd-F;
    - Group Cmd-G;
    - Delete Time Shift-Backspace, Insert Silence Shift-Cmd-E.
  - **Transport:**
    - Start/Stop Space, Record Num \*, Stop Num 0, Cycle Num /;
    - Metronome C, Punch In I, Punch Out O;
    - Locators to Selection P, Loop Selection Opt-P;
    - Previous/Next Marker Shift-B / Shift-N;
    - Set Marker 1–9 Cmd-1…9, To Marker 1–9 Shift-1…9;
    - Enter Tempo Shift-T;
    - Go to Left/Right Locator Num 1/2.
  - SonicFlow's key names include the keypad (`num*`, `num/`, `num0`…) [read: repo `Engine/KeyboardMap.swift:14-17`].
- A ~35-command **Cubase and Nuendo starter** can come from this table alone, Linux-testable. Cubase's app and window accessibility is untested, so the pack should start with keys only [inferred].

---

## 4. Marketing site: improvements not on round 23's list

Compared: the live page https://sonicflow.nathanfennel.com/ (fetched about 15:45 UTC) and https://soundflow.org [read both].

1. **The hero and meta descriptions leave out iZotope RX.**
   - The hero says "Ready-made commands and decks for Pro Tools, Logic Pro and Ableton Live"; `meta description` and `og:description` say the same or less. Yet the page has an RX card and FAQ answer [read: live HTML].
   - SoundFlow's home names "iZotope RX" in its surfaces card [read].
   - **Change:** "Pro Tools, Logic Pro, Ableton Live and iZotope RX" in the hero, description and og tags. `site.test.js` can assert each pack's app name appears in the hero.
2. **Stream Deck + dials aren't on the home page.**
   - SoundFlow gives them a card ("With programmable knobs… Stream Deck Plus") [read].
   - SonicFlow has dials with `{{dialSteps}}` and a Pro Tools deck with zoom, nudge, clip gain and clip-edge dials [read: `docs/user-guide.md`, Decks], but mentions "+" only in the FAQ's model list [read: live HTML].
   - **Change:** one sentence in the "Decks that follow you" card.
3. **No linkable anchor per pack.**
   - The page has ids only on `features`, `switch`, `teams` and `faq` [read: live HTML]. SoundFlow gives each app a URL (`/integrations/logic-pro`, `/pro-tools`, `/sibelius`) [read: home links].
   - **Change:** `id="pro-tools"`, `logic-pro`, `ableton-live` and `izotope-rx` on the four cards, so getting-started pages, the app's Help and posts can link to them.
4. **Nothing for Cubase, Nuendo or other DAW users.**
   - SoundFlow's column says "Cubase and Nuendo supported" [read: live comparison row]. SonicFlow's page doesn't say what works there.
   - **Change:** FAQ "Does it work with Cubase, Nuendo or another DAW?" Now: "Any Mac app's menus and keys work from the editor; there's no starter pack yet." After build items 2 and 3: name the pack and say new Cubase versions are recognised without an update. Don't mention SoundFlow's Cubase 16 report on the page [inferred: facts about the competitor stay in the comparison].
5. **No structured data.**
   - Neither site has `application/ld+json` [read: grep of both]. A `SoftwareApplication` block (`operatingSystem: macOS 14`, `offers.price: 0`, `isAccessibleForFree: true`, license GPL-3.0) helps search show "free" [inferred].
   - Add it only from `site.json` values; leave out `downloadUrl` until released.

---

## 5. Prioritized build list for rounds 24 and 25
Everything below goes in the one free version; nothing is a paid tier. Round 23's open items (Live menu and context commands, RX Modules menu, proof strip, short comparison, Mac probes) still stand and are not repeated.

| # | Item | Size | Testable on Linux? | Files |
|---|---|---|---|---|
| 1 | **Logic patches**: Show Library (Y, <13); Next/Previous patch (] [); Load patch by name (13: Cmd-F, type, Name Contains, Down/Cmd-Return; 11/12: search field, Return, click row); Save track as patch (13 right-click Save as Patch; 11/12 Save button) | M | Pack files and lint yes; behaviour needs a Mac | `scripts/make-starter-packs.py`, `Packs/logic-pro-starter/`, `docs/getting-started-logic.md` |
| 2 | **Logic Setting pop-up commands**: Reset Channel Strip, Remove Bypassed Plug-ins, Remove Empty Insert Slots, Remove All Sends, Paste Plug-ins Only, Paste Sends Only, Recall setting by path; probe `logic-setting-popup` and `logic-track-context` | M | Packs and probe definitions yes; titles need a Mac | same, plus `Engine/Probes.swift` |
| 3 | **Cubase/Nuendo families**: `com.steinberg.cubase`/`nuendo`, ideally prefix-plus-digits matching; names; Connections | S | Yes (AppFamily tests) | `Engine/AppFamily.swift`, `Engine/AutomationError.swift` (AppNames), `App/Studio/ConnectionsScreen.swift`, `Tests/EngineTests` |
| 4 | **Cubase and Nuendo starter** (~35 key commands from §3, Save New Version, a deck, All commands) | M | Yes | `scripts/make-starter-packs.py`, new `Packs/cubase-nuendo-starter/`, `docs/getting-started-cubase.md`, `Site/site.json`, `scripts/build-site.mjs` |
| 5 | **Onboarding: RX in setup** (chip, bundled, `englishMenus`, guide lines) | S | Engine/test yes; UI by `swiftc -parse` | `App/Onboarding/Onboarding.swift`, `Engine/SetupCheck.swift`, `docs/user-guide.md` |
| 6 | **Onboarding: SoundFlow running** (Login Items for SoundFlow, two-apps-one-key note, import chip relabel, "From SoundFlow Free" section) | S | Text yes; detection needs a Mac | `App/Studio/ConnectionsScreen.swift`, `App/Onboarding/Onboarding.swift`, `docs/migration.md` |
| 7 | **Onboarding: Something else** offers running apps in Make your own | S/M | `FirstCommand` tests yes | `Engine/FirstCommand.swift`, `App/Onboarding/Onboarding.swift` |
| 8 | **Site**: RX in hero and meta, dials sentence, pack anchors, Cubase FAQ, JSON-LD | S | Yes (`site.test.js`, `layout.test.js`) | `Site/index.html`, `Site/site.json`, `scripts/build-site.mjs` |
| 9 | **Voice through macOS Voice Control** (docs page; then the site row) | S | Docs yes; needs a Mac to confirm | new `docs/voice-control.md`, `Site/index.html` |

---

## 6. Still unverified
- Logic 13: the key that loads onto the selected track, Cmd-Return (RN) or Cmd-Enter (guide).
- Logic 13: where focus lands after choosing "Name Contains", and whether Down Arrow reaches the results.
- Logic 13: whether the "Name Contains" row can be chosen by keys.
- The Setting button's accessibility role and description, and whether its menu opens as a child `AXMenu`.
- The Logic 13 Browser's control descriptions (Search, More, Replace Mode).
- Logic 13's full track header context menu beyond Save as Patch, Track Header Components and Configure Track Header.
- Logic 11/12: whether selecting a Library result row still needs a real mouse click (staff note from 2024).
- Logic 13 RN line "load a patch onto a Drum Machine Designer pad by dragging it from the Library": "Library" may be a leftover name.
- `com.steinberg.cubase16`, Nuendo 16, and the IDs of Cubase Artist and Elements.
- Cubase's accessibility (menus, MixConsole), and keys outside File, Edit and Transport (MixConsole, Export Audio Mixdown, Add Track); the Devices page returned 404.
- Whether SoundFlow starts from a login item or a launch agent.
- Whether macOS Voice Control custom commands can press a global shortcut that another app's event tap catches.
- RX's English menu titles, for `englishMenus`.
- Sibelius's bundle ID.

## Memory
- Nothing in this report came from the user's memory, and none was needed.
- Worth saving [read: https://forum.soundflow.org/-12810]: Logic's Library rows don't answer an AXPress-style click, according to SoundFlow staff, so patch loading needs a mouse click on 11/12. Unless the main session prefers to keep it in the repo's research docs.
