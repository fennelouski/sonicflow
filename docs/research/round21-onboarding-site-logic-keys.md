# Round 21 research: first ten minutes, the site, forum post -19459, Logic 12.x keys

Written 15 December 2026. Each claim is marked **[read]** (seen in the source cited) or **[inferred]**. "repo:" means a path in `/home/user/sonicflow`. SonicFlow is free for everyone, forever. Nothing here proposes a tier, trial or paywall, and SoundFlow's prices appear only as facts for comparison.

This report builds on round 14 §2 (SoundFlow's onboarding), round 19 §3 (the install page, the Live walk-through) and round 20 (the 11.2/12.3/13.0 key tables, the first read of -19459). It doesn't repeat them. It also accounts for work done since round 20's entry: commits `96e98bd` (steps for an app version range; version-aware Logic and Live keys), `0e5c4e7` (reproducible pack zips) and `fcc4e39` (`selectedTracks`, `toolsSelect`, `editModeSet`, `memoryLocationsWindow`) [read: `git log`].

---

## 4 (answered first). Logic Pro 12.0 and 12.2 key commands: no rate limit this time

Apple's tables were fetched with curl, about 4 seconds apart, and parsed from the HTML. All returned HTTP 200 [read].
- **MWT** = Main Window Tracks: `https://support.apple.com/guide/logicpro/main-window-tracks-lgcpb99be9c5/{11.2,12.0,12.2,12.3,13.0}/mac`
- **TE** = Main Window Tracks and Various Editors: `https://support.apple.com/guide/logicpro/main-window-tracks-and-various-editors-lgcpe8314fe2/{11.2,12.0,12.2,12.3,13.0}/mac`
- **U** = Undo and redo edits: `https://support.apple.com/guide/logicpro/undo-and-redo-edits-lgcp1dbd67ab/{12.2,12.3}/mac`
- **G** = Global Commands 12.3: `https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/12.3/mac`
- **RN** = Logic Pro 12 release notes: `https://support.apple.com/en-us/149604`

| Command (Apple's name) | 11.2 | 12.0 | 12.2 | 12.3 | 13.0 | Source |
|---|---|---|---|---|---|---|
| Individual Track Zoom In | Ctrl-Opt-Cmd-Down | Ctrl-Opt-Cmd-Down | Ctrl-Opt-Cmd-Down | **Opt-Cmd-Down** | Opt-Cmd-Down | MWT, all five [read] |
| Individual Track Zoom Out | Ctrl-Opt-Cmd-Up | Ctrl-Opt-Cmd-Up | Ctrl-Opt-Cmd-Up | **Opt-Cmd-Up** | Opt-Cmd-Up | MWT [read] |
| Toggle Individual Track Zoom | Ctrl-Opt-Cmd-Z | Ctrl-Opt-Cmd-Z | Ctrl-Opt-Cmd-Z | **Opt-Cmd-Z** | Opt-Cmd-Z | MWT [read] |
| Reset Individual Track Zoom | Ctrl-Opt-Cmd-Delete | Ctrl-Opt-Cmd-Delete | Ctrl-Opt-Cmd-Delete | **Opt-Cmd-Delete** | Opt-Cmd-Delete | MWT [read] |
| Individual Track Zoom Reset for All Tracks | Ctrl-Opt-Delete | Ctrl-Opt-Delete | Ctrl-Opt-Delete | **Opt-Shift-Cmd-Delete** | Opt-Shift-Cmd-Delete | MWT [read] |
| Loop Regions/Cells/Folders On/Off | L | L | L | L | **Control-L** (spelt "Folder") | TE, all five [read] |
| Convert Loops to Regions | Control-L | Control-L | Control-L | Control-L | **Control-Command-L** | MWT [read] |
| Undo History window | — | — | Opt-Cmd-Z | Opt-Cmd-Z | (round 20: Opt-Cmd-Z) | U 12.2 and 12.3 [read] |
| Toggle Autopunch Mode | — | — | — | Ctrl-Opt-Cmd-P | — | G 12.3 [read] (11.2 also, repo: `docs/research/logic-key-commands.md:35`) |

What this settles:
- **Track zoom moved in 12.3, not 12.0.** 12.0 and 12.2 still use Control-Option-Command [read: MWT 12.0, 12.2]. So the ranges are `<12.3` and `>=12.3` [inferred from the table].
- **Loop Regions moved in 13.0.** It is L through 12.3 and Control-L in 13.0 [read: TE]. On 12.x, **Control-L is Convert Loops to Regions** [read: MWT 12.0–12.3]. A Control-L step on 12.x would convert loops instead of toggling them, so a `<13` range must press L [inferred].
- **From 12.3, Option-Command-Z appears twice in Apple's pages:** Toggle Individual Track Zoom (MWT 12.3) and Undo History (U 12.3) [read]. Which one wins in the U.S. preset is unknown. Leave Toggle Individual Track Zoom out on `>=12.3`, or mark it unconfirmed, until it's tried on a Mac [inferred].
- **The release notes don't mention these key changes.** The 12.3 section mentions key commands only for Join Regions, repeating looped regions and the tool menu, plus a marquee zoom fix [read: RN, "Logic Pro for Mac 12.3"].
- **Repo status:** `scripts/make-starter-packs.py:833-842` ships version-aware Smart Controls, Flex and Browser, and says the 11.2, 12.3 and 13.0 tables were used [read]. Track zoom and Loop Regions are still left out (`make-starter-packs.py:1228`) [read]. The boundaries above are what was missing.

Not rate-limited: 13 support.apple.com pages, all 200 [read].

---

## 1. Onboarding: the first ten minutes

### 1a. SoundFlow today (re-read 15 December 2026)

**Route A: Pro Tools 2025.10 and later** [read: https://soundflow.org/docs/getting-started/pro-tools]
1. "SoundFlow is automatically installed with Pro Tools 2025.10+. Simply install Pro Tools from Avid.com, no other action is needed."
2. Sign in "with your Avid Account or an existing SoundFlow account". Signing in with Avid "will automatically enable… 1700+ commands accessible from the SoundFlow panel and interactive tutorials on the Learn panel". Signing in with SoundFlow happens in the browser.
3. The SoundFlow panel sits "on the right-hand side bar next to the Clips List". Its icon has **Open SoundFlow** to reach the editor.
4. The free tier runs "the included 1700+ commands" and lets you "assign custom Keyboard, MIDI, or OSC triggers" to them.
5. The first time you open the account, you "verify your email address using a one-time code".

**Route B: standalone install (the Logic page)** [read: https://soundflow.org/docs/getting-started/logic-pro; the Live page is the same up to its control-surface step, round 19 §3]
1. **Account:** sign up (name, email, password), then **Create Account**, the email link, **Let's Get Started**, a questionnaire, and **Start Free 30-day Trial Now**.
2. **Install:** **Download** from the account page, run the installer ("If you are asked for your macOS password…"), green check mark, the menu bar app pops up, **Close**.
3. **Permissions:** **Step #1**, then **Open System Settings**, then the Accessibility toggle ("You may need to click the lock icon"), then **Step #3**.
4. **Sign In** from the menu bar app. "If the SoundFlow Editor doesn't open automatically, click… Open SoundFlow."
5. **Welcome screen** "displays some global shortcuts… Control + F1 to open the SoundFlow Editor", then **Next**.
6. **Official Integrations:** untick the apps you don't use, then **Get Started**.
7. **Quick Start Guide:** choose a device (Stream Deck, iPad, iPhone, Android), install the companion app, same Wi-Fi, "you should see your computer name on the mobile app's main page". It adds a **Finder deck** with an app trigger.
8. **Get Started with SoundFlow checklist**, "beginning with the 'Intro Tour'".
9. **Show the deck:** "My Logic Deck" in the Default Package, then **Device** dropdown, then **Show Deck**.

**First macro** [read: https://soundflow.org/docs/macros/create-your-first-macro]
- Pick a package, then **New > Macro**, named "Open Playback Engine...".
- **Add Action**, search "Menu Click", Application **Pro Tools**, Menu Path "Setup" then "Playback Engine...". "It's important to use the exact spelling capitalization and special characters." **Run Macro**.
- **New trigger > Keyboard Trigger**, **RECORD**, the example keys are **"Control + Option + Command + P"**, limited with "When these apps are focused" to Pro Tools.
- **Convert to Script**.

**Stream Deck setup** [read: https://soundflow.org/docs/how-to/stream-deck/setting-up]
1. Menu bar icon, then **Set up Stream Deck**, then "Use your devices directly from SoundFlow".
2. **Quit your Stream Deck app**. The next step stops Elgato's app starting at boot ("Enter your administrator password when asked"), then **Restart SoundFlow**.
3. Tell devices apart by colour ("green for 'Stream Deck Left'…"), then names and a brightness slider, then **DONE**. You can go back to it from the same menu.
4. Also on that page: "a script can take temporary control of your Stream Deck and use it to show dynamic content".

**The menu bar icon** [read: https://soundflow.org/docs/getting-started/soundflow-basics/the-icon-app]
- "When SoundFlow is installed, it automatically runs in the background."
- Its states: grey when working; dark red for "missing system settings"; pink when signed out; flashing blue while a command runs; struck through when bypassed.
- Bypass is Ctrl+Esc. **Advanced > Stop all running commands** is in the icon's menu.

**Install page:** unchanged since round 19. Pro Tools users get it co-installed, Logic users get a 5.6 video, and others "download the installer from your SoundFlow Account". English is required [read: https://soundflow.org/docs/getting-started/install-soundflow].

### 1b. SonicFlow today (read from the repo)

- **Step 1, Welcome** [read: `App/Onboarding/Onboarding.swift:48-110`]:
  - "Macros, decks and control surfaces… Free, and yours to keep.";
  - tags "No account · No password · Works offline";
  - name (optional);
  - **Start solo**, or **Join a team** (paste a code or **Open invite file**);
  - migration guide link.
- **Step 2, Permissions** (`:114-233`):
  - Accessibility (Needed, **Open System Settings**);
  - Automation (asked when needed);
  - Input Monitoring, Screen Recording and Local network, each optional with **Turn on**;
  - the **If a command goes wrong** card, with the Stop and Pause keys (`:159-187`);
  - a warning, and **Continue without it**, if Accessibility is off.
- **Step 3, Make it yours** (`:237-347`):
  - DAW chips, which also pick starter packs, with an English-menus note;
  - **Pick a design** (4 cards);
  - starter pack chips;
  - **Devices found**: Elgato notice; Stream Deck rows with name, **Identify** and brightness (`App/Studio/ConnectionsScreen.swift:302-312`); MIDI; **Pair one** for a phone, in place.
- **Step 4, Run your first command** (`:368-420`):
  - **Check my DAW**, for the *first* picked DAW only (`:378`);
  - a five-item tour list;
  - **Open my home folder**;
  - Put your DAW's deck or phone surface on a device;
  - **Make your own** (two-step macro, Save and run, **Give it a shortcut**, **Put it on a deck**);
  - **Open the library**.
- **Afterwards:**
  - Help > **Get started**: six self-ticking items, **Open** buttons for four of them, and **Hide** [read: `Engine/GetStarted.swift`, `App/AppScreens/HelpScreen.swift:226-268`];
  - **Run setup again** (`HelpScreen.swift:138`);
  - **Editor Tour** (`App/SonicFlowApp.swift:22`).

### 1c. Gaps in SonicFlow's first ten minutes (no accounts, no servers)

Steps missing:
1. **No "open at login", and setup doesn't say SonicFlow keeps running in the menu bar.**
   - There's no `SMAppService` or login-item code in `App/` [read: grep].
   - SoundFlow "automatically runs in the background" [read: icon page].
   - Without it, a Stream Deck or phone is dead after a restart until the user opens SonicFlow [inferred].
   - Fix: an **Open SonicFlow when I log in** toggle on step 4 and in Settings, plus one tour line: "SonicFlow stays in the menu bar when you close this window."
2. **Check my DAW can't be found after setup, and only checks one DAW.**
   - `DAWCheckCard` is used only in `Onboarding.swift:379`, for `.first(where:)` of the picked DAWs [read].
   - The Get started item "Check your DAW" has no **Open** button: `screen(for: "daw")` returns nil [read: `HelpScreen.swift:259-266`].
   - Yet all three getting-started pages tell users to "choose **Check my DAW**" [read: `docs/getting-started-*.md`].
   - Fix: show a Check card per picked DAW in setup, and add the same cards to Troubleshooting (or Help), with the Get started item opening it.
3. **Shortcuts made in setup may silently do nothing.**
   - Global keys come from a `CGEvent` tap [read: `Triggers/Mac/MacInputs.swift:55`]. SonicFlow's own text says they work "from any app once Input Monitoring is on" [read: `Onboarding.swift:171-174`].
   - But the tour line says "Press Ctrl Opt Space in any app" without that condition (`:415`). **Give it a shortcut** (`:475`) and `AddShortcutSheet` (`App/Library/LibraryScreen.swift`) don't check `model.hotkeysActive` [read: grep found no Input Monitoring check there]. Only the Triggers screen offers **Allow** (`App/Triggers/TriggersScreen.swift:41`).
   - Fix: when hotkeys aren't running, the sheet and the tour say "Shortcuts need Input Monitoring" with **Turn on**.
4. **The default Pause key takes Logic's Autopunch key.**
   - SonicFlow's `pauseShortcutsKey` defaults to `ctrl+opt+cmd+p` [read: `App/AppModel.swift:40`], and the tap consumes it (`AppModel.swift:387` returns true).
   - Logic's Toggle Autopunch Mode is Control-Option-Command-P [read: G 12.3]. It's also the key SoundFlow's first-macro tutorial uses as its example [read].
   - So with Input Monitoring on, a Logic user pressing Autopunch pauses SonicFlow's shortcuts instead [inferred].
   - The pack's own `logic-autopunch` command still works, because the tap ignores SonicFlow's own synthetic events [read: `Packs/logic-pro-starter/commands/logic-autopunch.json`; `MacInputs.swift:80`].
   - `KnownShortcuts.apps` has no Logic Autopunch entry and isn't checked against the panic, palette or pause keys [read: `Triggers/TriggerResolver.swift:132-172`].
5. **No install step.**
   - Nothing tells a user to move the app to Applications before granting permissions [read: grep found no install text in `docs/` or `README.md`, and no translocation check in `App/`].
   - An unzipped app opened from Downloads runs from a randomized, read-only path (App Translocation) [inferred, from general macOS knowledge; verify on a Mac]. Moving it after granting Accessibility can confuse the grant, which `docs/known-issues.md:31-38` already warns about for rebuilt apps [read].
   - Fix: a Welcome-step card, "Move SonicFlow to Applications first", shown when `Bundle.main.bundlePath` isn't under `/Applications` or contains `AppTranslocation` [inferred].
6. **SoundFlow can hold the Stream Deck, and setup doesn't say so.**
   - SonicFlow only looks for Elgato's app (`com.elgato.StreamDeck`) [read: `Triggers/StreamDeckSetup.swift:6`, `App/AppModel.swift:773`].
   - SoundFlow's direct integration also drives Stream Decks [read: SoundFlow Stream Deck page], and it now comes with every Pro Tools 2025.10+ install [read: install page]. A switching user may well have it running [inferred].
   - `docs/migration.md:58` mentions only Elgato's app [read].
   - SoundFlow's bundle ID wasn't found online [read: web search, no result]. Check it on a Mac with `mdls -name kMDItemCFBundleIdentifier`.
7. **Menu bar icon states aren't documented** (round 14 #5, still open).
   - The icon is the grid normally, `play.square.fill` while running, `pause.rectangle` while paused, and `exclamationmark.triangle.fill` when Accessibility is missing or a key light can't read its menu [read: `App/SonicFlowApp.swift:55-57`, `App/AppModel.swift:340-346`].
   - `docs/user-guide.md` mentions only the pause change (line 104) [read].

Unclear wording:

8. Step 2's lead says "Only the first one is needed today." Say "Only Accessibility is needed now." [read: `Onboarding.swift:126`; wording inferred].
9. The getting-started pages say "The other permissions are only needed for the features that use them" [read: `docs/getting-started-pro-tools.md`]. They don't say that step 3 (a shortcut) is one of those features.
10. The Pro Tools and Logic pages head a list of six bullets **"Five commands to try"** [read: `docs/getting-started-pro-tools.md`, `-logic.md`]. Retitle it "Commands to try".
11. **Getting-started pages vs Logic 13:**
    - the Logic page says nothing of Logic 13, where Smart Controls, Flex and Browser keys moved (now handled per version in the pack, `96e98bd`);
    - or of 12.3's track zoom keys [read: `docs/getting-started-logic.md`; §4].

Steps that could be dropped or deferred:

12. **Join a team on the first screen.** A solo user sees an invite-code field and **Open invite file** before anything else [read: `Onboarding.swift:73-81`]. Collapse it behind a link, "Joining a studio's shared library?" [inferred].
13. **Pick a design in step 3.** It's an extra decision in the first ten minutes, with four cards. SoundFlow's setup has no equivalent [read both]. Default it and leave a line "Change the look in Settings" [inferred].

SonicFlow still skips everything SoundFlow requires before a first run: sign-up, email code, questionnaire, trial, installer password and integration choice [read: §1a]. Don't add any of them.

---

## 2. Marketing site

### 2a. What soundflow.org shows (fetched 15 December 2026)

**Home** [read: https://soundflow.org/]
- Opens on 6.1 and 6.0 news cards: Session Assistant, "built directly into Pro Tools 2025.10".
- Then "Create more. Click less.", **Get 30 days for free**, **Download now (macOS)**.
- Then a logo wall ("Trusted by the industry") and features: Stream Deck, touch surfaces, macros, Stream Deck + knobs.
- Then integration tiles, a "features at a glance" grid (scripting, cloud sharing, voice), the Store, and four named customer quotes.

**Pro Tools page** [read: https://soundflow.org/integrations/pro-tools]
- SFX "Replacing the legacy macOS Accessibility layer", with Windows support.
- The SoundFlow and Learn panels. "SoundFlow Pro subscribers can also display… their own custom decks right from the panel."
- Command Search; four tutorials; Flows (Session Assistant, Select the Best Mic, Bounce Factory, Stream Deck Setup, Upload to Cloud, Cloud Marker Importer).

**Logic page** [read: https://soundflow.org/integrations/logic-pro]
- "over 1400 commands", a 5x3 deck "with over 60 sub-decks", Instruments and Plugins decks.
- A "Comprehensive Control" list of jobs.
- A **Requirements** box: "active SoundFlow Cloud Pro subscription", "Logic Pro 10.8 or higher", macOS language English.
- "Learn how to install SoundFlow for Logic in 10 minutes".

**Live page** [read: https://soundflow.org/integrations/ableton-live]
- "public beta", "over 850 ready-to-use commands", a 5x3 deck with "over 35 sub-decks", Device Loader.
- A Key Features list of jobs, a FAQ, and Requirements: "SoundFlow 5.10.5+ and an active SoundFlow Pro trial or subscription", "Ableton Live 12.1+", English.

**Pricing FAQ** [read: https://soundflow.org/pricing/personal; https://soundflow.org/faq]
- Free trial; system requirements; online ("Generally, yes").
- Seats ("paid per person"); team sharing (Business, Enterprise, Facility).
- Education discounts; Store needs Pro, Business or Enterprise.
- "Can I pay once for a perpetual license? No, all of SoundFlow's products are subscription based."
- VAT; pause or cancel.
- "Does SoundFlow work on Windows?": partial; "custom workflows, scripting, UI control… only on macOS".
- "If I pay for Pro Tools Ultimate, do I need to continue to pay for SoundFlow Cloud Pro? Yes."

### 2b. What SonicFlow's page already answers
Read from `Site/index.html` and `Site/dist/index.html`:
- the pre-release status in the hero ("the app hasn't been tested on a Mac or with a real DAW yet"); "Not released yet · will need macOS 14 or later";
- free forever and no account; offline; no telemetry; permissions; Stream Deck models;
- "Has anyone used it yet?", with no reviews, quotes or logos;
- importing SoundFlow scripts; team sharing; a long comparison table.

This covers most of SoundFlow's FAQ topics, and honestly [inferred].

### 2c. What a switching user is still unsure about, with copy

1. **"Can I keep SoundFlow? It came with Pro Tools."** Neither the site nor `docs/migration.md` covers running both [read: grep found no "alongside" or "both"]. Proposed FAQ [inferred content; nothing in it is untested beyond what it says]:
   > **Can I keep SoundFlow installed?** Yes. Pro Tools 2025.10 and later installs SoundFlow with it, and {{APP_NAME}} doesn't touch it. Two things to know. Only one app can drive a Stream Deck at a time: if SoundFlow is set up to use your Stream Decks, quit it (or stop it using them) before {{APP_NAME}} can. And if both apps have a shortcut on the same keys, both may run, so give each its own keys. We haven't tried the two side by side on a Mac yet.
2. **"Which versions of my DAW?"** The FAQ names Logic 11 and 12 only, Live not at all, and no Pro Tools version [read: `Site/index.html` FAQ]. The packs now handle version ranges: Logic 13's Smart Controls, Flex and Browser keys; Live 11's Follow; and Metronome needing Live 12 [read: `Packs/logic-pro-starter/commands/logic-smart-controls.json`, `Packs/ableton-live-starter/commands/live-follow.json`, `live-metronome.json` `requires: {appVersion: ">=12"}`]. Proposed FAQ:
   > **Which versions of Pro Tools, Logic Pro and Live?** The Pro Tools pack follows Avid's shortcuts guide for 2025.10 and knows that versions before 2024.10 spell "plug-in". The Logic Pro pack is for Logic 11 and later. Where Logic 13 moved a key, such as Smart Controls to Y, a command presses the key your version uses. The Live pack is written for Live 12; on Live 11 it uses Live 11's Follow key, and commands Live 11 doesn't have, such as the Metronome key, say they need Live 12. None of this has been tried on a real Mac yet.

   After the track zoom work (build item 1), add Logic 12.3's zoom keys.
3. **"How do I install it, and how do updates work?"** The site has no install or update answer [read]. Proposed FAQ, only once a download exists (until then, keep "Not released yet"):
   > Unzip it, move {{APP_NAME}} to Applications, and open it. To update, replace the app with the new one; your commands, decks and settings live in `~/Library/Application Support/SonicFlow` and stay where they are. Follow the changelog feed to hear about new versions.

   The library path is real [read: `docs/user-guide.md`, "The library"]. No auto-updater exists [inferred: none found in `App/`].
4. **"Windows? Intel Macs?"** Windows is only in the comparison row ("macOS 14 or later") [read]. The release scripts show no `arm64`/`x86_64` or universal flags [read: grep of `scripts/build-app.sh`, `scripts/release-app.sh`, `docs/building.md` found none]. Proposed FAQ: "**Does it run on Windows?** No, it's a Mac app; it drives apps through macOS Accessibility." Add Apple silicon and Intel only once a universal build is confirmed [inferred].
5. **"Can a script make commands or dynamic decks?"** See §3 for the verified quote. The table says dynamic decks need SoundFlow's Developer Program [read: `Site/index.html:95`], but there's no row for script-made commands. Proposed comparison row, **Commands and decks made by scripts**:
   - SoundFlow: "Meta commands, Dynamic Decks and Surfaces are reserved for its Developer Program, according to their staff (December 2026)."
   - SonicFlow: "Decks and phone lists whose keys and rows come from live state, set by any script or step. There's no script call yet that creates or edits commands; commands are plain JSON files in your library folder."

   This is accurate to the script API: `state.set`, `showDeck`, `files.*`, and no library calls [read: `docs/script-api.md:31-72`]. Don't say a script can make commands.
6. **The Logic and Live sections read as alphabetical lists** ("Automation latch or read, automation mode for all tracks…, and 106 more") [read: `Site/dist/index.html`]. The Pro Tools paragraph is written by job, and so are SoundFlow's "Comprehensive Control" and "Key Features" lists [read]. Rewrite Logic and Live by job in the `{{DAW_PACKS}}` generator, from what's in the packs. For example:
   - Logic: tracking with autopunch and capture, comping and take folders, bounce in place, track stacks, automation modes for all tracks, screensets, add a plug-in by name, version-aware keys;
   - Live: Arrangement and Session, locators, clip edits, collect all and save, track on/off 1–8, AbletonOSC lists and lit keys.
7. **A requirements line per DAW,** as SoundFlow has. For example: "Needs: menus in English, default key commands, Logic 11 or later; on Logic 11, Enable Complete Features. First ten minutes →" linking `docs/getting-started-logic.html`. The facts are from `docs/getting-started-*.md` [read].
8. **Stale numbers:** the built site says 120 Logic Pro commands [read: `Site/dist/index.html`]. `docs/compatibility.md` now says 123 [read]. Rebuild `Site/dist` after `96e98bd`.
9. **Keep as it is:** the honest hero status, "Has anyone used it yet?" with no quotes or logos, and "Free forever, no tiers". SoundFlow's home leans on logos and named testimonials [read]. SonicFlow must not imitate that, and doesn't.

---

## 3. Forum post -19459: verified

- **URL:** https://forum.soundflow.org/-19459, which redirects to `/-19459/which-plan-includes-the-actionmetaprogramming-scope-macroupdateaction-is-refused-on-cloud-pro` [read].
- **Thread:** a user's support question, posted 11 December 2026 at 17:40 UTC, titled "Which plan includes the Action_MetaProgramming scope? MacroUpdateAction is refused on Cloud Pro". The user says they're on SoundFlow Cloud Pro and quotes "Access denied: Missing scope Action_MetaProgramming for action MacroUpdateAction" [read].
- **Reply:** by a **SoundFlow staff member**, tagged "SoundFlow Team" on the forum, at 17:55 UTC on 11 December 2026 [read]. The exact sentences:
  > "Please also note that programmatically updating and/or moving scripts is not currently supported in SoundFlow."
  >
  > "The creation of meta commands and the use of methods that require the Action_MetaProgramming scope, along with the creation of Dynamic Decks and Surfaces, are reserved for those who have gone through the SoundFlow developer program, which is designed specifically to teach a hand-picked set of developers to create premium apps for the SoundFlow store, not for accessing developer features for personal use."
- **How to read it:**
  - "Dynamic Decks and Surfaces" could mean dynamic surfaces, or making surfaces from scripts [inferred]. It doesn't mean the surface designer: SoundFlow's home page offers "Design your own touch surfaces" [read: https://soundflow.org/].
  - The site should quote the sentence and link it, not paraphrase it as "surfaces need the Developer Program" [inferred].
- **Round 20's reading holds** [read: `docs/research/round20-keys-inserts-missing-calls.md` §3]. The site's existing "dynamic decks… need SoundFlow's Developer Program" is supported [read].

---

## 5. Prioritized build list for round 22

Everything goes in the one free version. There are no tiers, trials or paywalls.

| # | Item | Size | Linux? | Files |
|---|---|---|---|---|
| 1 | **Logic track zoom and Loop Regions, by version** | S | Yes, fully (pack build, lint, `StepAppVersionsTests`) | `scripts/make-starter-packs.py`, `Packs/logic-pro-starter/{commands,decks,pack.json}`, `docs/research/logic-key-commands.md`, `docs/compatibility.md` (generated), `docs/getting-started-logic.md` |
| 2 | **Global keys vs DAW keys** | S/M | Logic and tests yes; Settings UI needs a Mac | `Triggers/TriggerResolver.swift` (`KnownShortcuts`), `App/AppModel.swift:38-40`, `App/AppScreens/SettingsScreen.swift`, `App/Onboarding/Onboarding.swift` (StopKeysCard), `docs/shortcuts.md`, `Tests/` |
| 3 | **Check my DAW after setup, for every picked DAW** | S | Engine parts yes; UI needs a Mac | `App/Onboarding/Onboarding.swift:378-380`, `App/AppScreens/HelpScreen.swift:259-266`, `App/AppScreens/TroubleshootingScreen.swift`, `docs/getting-started-*.md` |
| 4 | **Open at login, and the menu bar explained** | S | Docs yes; toggle needs a Mac | `App/AppModel.swift` (pref), `App/AppScreens/SettingsScreen.swift`, `App/Onboarding/Onboarding.swift` (TourStep), `docs/user-guide.md` |
| 5 | **Input Monitoring where it's needed** | S | No (UI); docs yes | `App/Onboarding/Onboarding.swift:413-419, 474-483`, `App/Library/LibraryScreen.swift` (`AddShortcutSheet`), `docs/getting-started-*.md` |
| 6 | **Install location check** | S | Path rule and tests yes; card needs a Mac | new `Engine/InstallLocation.swift` (or in `Engine/GetStarted.swift`), `Tests/EngineTests/`, `App/Onboarding/Onboarding.swift` (WelcomeStep), `docs/user-guide.md`, `docs/known-issues.md` |
| 7 | **SoundFlow alongside** | S | Constant, names and tests yes; UI needs a Mac | `Triggers/StreamDeckSetup.swift`, `App/AppModel.swift:773`, `App/Studio/ConnectionsScreen.swift` (`ElgatoNotice`), `docs/migration.md` |
| 8 | **Site pass for switchers** | S/M | Yes (site build, site tests, 390 px layout check) | `Site/index.html`, the `{{DAW_PACKS}}` generator (the site build script), `Site/dist/` (rebuilt) |

What each item involves:

1. **Logic track zoom and Loop Regions, by version.**
   - Add Track zoom in, out and reset:
     - `<12.3`: Control-Option-Command-Down, Up and Delete;
     - `>=12.3`: Option-Command-Down, Up and Delete.
   - Add Reset all tracks: `<12.3` Control-Option-Delete; `>=12.3` Option-Shift-Command-Delete.
   - Add Loop regions on/off: `<13` L; `>=13` Control-L. Never press Control-L below 13, where it's Convert Loops to Regions.
   - Leave Toggle Individual Track Zoom out on `>=12.3`, because of the Option-Command-Z clash with Undo History.
   - Source: §4.
2. **Global keys vs DAW keys.**
   - Add Logic's Ctrl-Opt-Cmd-P (Autopunch) to `KnownShortcuts.apps`.
   - Check the panic, palette and pause keys against those tables, and warn in Settings > Shortcuts.
   - Pick a new default Pause key that no starter pack presses and no table lists. Check `docs/research/daw-shortcuts.md` and the three key-command docs before choosing.
   - Keep existing users' chosen keys.
3. **Check my DAW after setup, for every picked DAW.**
   - One `DAWCheckCard` per DAW in setup.
   - The same cards on Troubleshooting.
   - Get started's "Check your DAW" gets **Open**.
   - The docs say where to find it, and "Five commands" becomes "Commands to try".
4. **Open at login, and the menu bar explained.**
   - An **Open SonicFlow when I log in** toggle (`SMAppService.mainApp`) on setup's last step and in Settings.
   - A tour line: "SonicFlow stays in the menu bar when you close this window."
   - The four icon states in the user guide.
5. **Input Monitoring where it's needed.**
   - The tour's palette line is conditional on Input Monitoring.
   - **Give it a shortcut** and the shortcut sheet show "Needs Input Monitoring" with **Turn on** when `hotkeysActive` is false.
   - Step 2's lead becomes "Only Accessibility is needed now."
6. **Install location check.**
   - A pure function classifies the bundle path: in Applications, App Translocation, or elsewhere.
   - A Welcome card: "Move SonicFlow to your Applications folder, then open it again."
   - An "Installing and updating" section in the docs. The library stays in `~/Library/Application Support/SonicFlow`.
7. **SoundFlow alongside.**
   - Detect a running SoundFlow by its bundle ID, which must be confirmed on a Mac first, or by app name until then.
   - Show "SoundFlow is open and may be using your Stream Decks", with **Quit SoundFlow**.
   - The migration guide gets a "Keeping SoundFlow installed" section: Stream Deck ownership, separate shortcuts, SoundFlow's bypass (Ctrl+Esc, per its docs).
8. **Site pass for switchers.**
   - New FAQs: keeping SoundFlow, DAW versions, install and update (after release), Windows.
   - A comparison row "Commands and decks made by scripts", with a link to -19459.
   - Job-based Logic and Live paragraphs, and a requirements line and getting-started link per DAW.
   - Rebuild `dist` so the Logic count (123) matches.
   - Keep the pre-release status, with no testimonials.

Carried, not in the list: the real-Mac pass, the importer's track insert and send calls, Freeze and Commit (round 20 items 2, 5, 6, 9 and 10).

---

## 6. Unverified after this pass
- Which command Option-Command-Z runs in Logic 12.3 and later with the U.S. preset: Toggle Individual Track Zoom or Undo History.
- Whether 12.2.x point releases match 12.2. Apple publishes one guide per minor version [read: version links], so `>=12.3` is the boundary [inferred].
- SoundFlow's bundle ID, and whether SoundFlow holds Stream Decks for free-tier Pro Tools users. The pricing table's per-plan marks didn't survive text extraction [read: WebFetch of /pricing/personal, "unclear"].
- Whether a `.defaultTap` keyboard tap needs Input Monitoring or Accessibility on macOS 14–27. SonicFlow's own UI assumes Input Monitoring [read: `Onboarding.swift:171-174`].
- App Translocation behaviour for an unzipped, notarized SonicFlow, and whether moving it keeps the Accessibility grant.
- Whether both SoundFlow and SonicFlow fire on the same keyboard shortcut, or the first event tap swallows it.
