# Round 14 research: arithmetic, first run, site, utility gaps

Written 14 December 2026, about 13:50 UTC. Sources were fetched with `curl` (forum posts through the forum's own search endpoint and post pages). Every claim is marked **[read]** with its URL, or **[inferred]**. Nothing in `/home/user/sonicflow` was changed.

**State of the repo when this was written** [read, `git log`]: three round-14 commits landed after the round 13 entry:
- `f707a13` Check my DAW says whether AbletonOSC is answering (`oscFeedback.test`, `sonicflow-cli osc-check`);
- `bda91ba` Calculate step: `system.calculate` in `Engine/Calculation.swift`, used by `aosc-tempo-up`, `aosc-tempo-down` and `aosc-pan`;
- `a16eb9f` setup's first command checks items against the DAW's real menu bar, and offers Live;
- `bfda97e` (13:51) OSC end-to-end test with a stand-in Live; long words on phone and surface keys shrink to fit.

So round 13's "Next round" items 3 (including its e2e stand-in), 4 and 5 are done. Section 5 takes that into account. SonicFlow is free for everyone, forever, and nothing below proposes anything paid.

---

## 1. Arithmetic and variables in SoundFlow macros

### What SoundFlow gives non-coders
- **Return values.** "Some macro actions in SoundFlow will provide an optional return value. This return value is shown as a yellow variable name at the bottom of the macro action. These return values can be dragged to other macro actions and used as variables." The example drags the `text` result of **Text Popup** into the Message of **Show Notification**. [read] https://soundflow.org/docs/macros/advanced-macro-editing
- **Text Popup + Repeat N Times.** Staff answer to "ask me how many times to repeat": search for "Interaction", pick **Text Popup**, then drag its yellow `text` into the **Repetitions** field of **Repeat N Times**. [read] https://forum.soundflow.org/-14045 (Chad Wahlbrink, SoundFlow Team, 2024-12-06). The same pair is recommended in https://forum.soundflow.org/-12821 and https://forum.soundflow.org/-16303 [read].
- **If actions.** A SoundFlow staff post (July 2025) lists the macro conditions: "If App is Frontmost, If App is Running, if Menu Item is Enabled, If File or Directory exists, and if Global State Variable is (Boolean)". It asks for a friendlier If/Then with several conditions. [read] https://forum.soundflow.org/-15494. In 2021 the founder said if/else "not yet ready… convert the macro to a script". [read] https://forum.soundflow.org/-3776
- **Global state.** It's script-only: `globalState.x = …`, kept in memory, "whenever SF is restarted you get an empty object". [read] https://forum.soundflow.org/-6345. The API also has `GlobalStateGetValueActionArgs` (a "get" action with `propertyName`); I found no "set" counterpart in the API index. [read] https://soundflow.org/docs/api/interfaces/globalstategetvalueactionargs
- **Maths is answered with JavaScript every time.**
  - Incrementing a variable: `i++`, `i = i + 1`, and the canonical `for` loop with an offset (`startingNumber + i`). [read] https://forum.soundflow.org/-8997 (solution by Christian Scheuer, SoundFlow Team)
  - "Increase number in a piece of text by 1", for a bounce name `…_HS1_48k24` → `HS2`: a regex function. [read] https://forum.soundflow.org/-13839
  - Save session as new version: regex `/^(.+?)(\d+)$/`, then `Number(grps[2]) + 1`, then File > Save Session As…. [read] https://forum.soundflow.org/-11541. The two-digit version is in https://forum.soundflow.org/-7646 [read]. Both are scripts from SoundFlow's "Pro Tools Utilities" package.
  - A prompted repeat count: `Number(prompt("How many?"))` plus a `for` loop. [read] https://forum.soundflow.org/-9707
  - A staff idea for a macro action that updates number fields shows only a script. [read] https://forum.soundflow.org/-4843
- **No maths, counter or "set variable" macro action** turned up in the docs, the changelog (whole page grepped for "macro action", "variable", "math") or forum searches ("macro math", "macro add number", "increase tempo by 1", "counter macro"). [inferred from absence; see Unverified]
- **Conclusion** [inferred]: SoundFlow's non-coder story for numbers stops at "drag a returned value into a field". Counting, +1 and version numbers push people into JavaScript. A tiny calculate step is a real, demonstrable difference.

### What SonicFlow now has (read from the repo)
- `system.calculate` with `expression`:
  - operators `+ - * / %` and brackets;
  - functions `min`, `max`, `round(x[, places])`, `floor`, `ceil`, `abs`, `clamp`;
  - bare variable names resolved with `Template.lookup`, so dotted names work.

  The result is a number saved with `saveAs` (`Engine/Calculation.swift`, `Actions/PortableActions.swift`, `docs/actions.md`). [read]
- Step settings are rendered with `{{…}}` before the handler runs (`Engine/Runner.swift:548`). [read]
- `flow.repeat` and `flow.forEach` set `index` from 0 (`Engine/Runner.swift:688,699`). [read]

### Suggested shape and small fixes (keep it tiny)
1. **Bare names only inside `expression`, and say so.** `tempo + 1`, not `{{tempo}} + 1`. [inferred from code] Because settings are rendered first, `{{tempo}} + 1` with `tempo` unset becomes ` + 1`, which evaluates to **1** with no error: silently wrong. Two fixes:
   - skip rendering for `expression` (add it to `skipKeys`), so bare names are the only form; or
   - reject an expression that contained `{{` and rendered to something that differs only by missing values.

   The first is simpler. Also, an expression that is exactly `"{{x}}"` renders to a number, so `stringValue` is nil and the step says "Write what to calculate". This is another reason to skip rendering.
2. **Unset names fail loudly**: already done ("…has no number. Set it in an earlier step"). Lint should apply the same "Did you mean" check to bare names in `expression` that it applies to `{{name}}`. [inferred]
3. **One formatting option, not string functions:** `digits: 2` on the step (zero-pad the integer part: 7 → "07"). Version names and track numbers need it (https://forum.soundflow.org/-11507 asks for exactly "01, 02… but not 010" [read]). Keep the result a number when `digits` isn't set. [inferred]
4. **Counting from 1 in loops:** document `index + 1` with a Calculate step inside `flow.repeat`, or add a read-only `number` variable (= index + 1) alongside `index` in both loops. The second saves a step in the common case. [inferred]
5. **Text numbers ("Mix v12") stay out of `calculate`.** Add one small text step instead, `text.nextNumber`:
   - input `text`;
   - it finds the last run of digits, adds `by` (default 1) and keeps its zero padding;
   - `ifNone` sets the suffix to add when there's no number (default ` 2`);
   - result: the new text.

   This covers version-up saves and bounce names, the two most-asked forum cases above, without regex in the UI. [inferred]
6. **What not to add:** variables that persist between runs, string maths, comparison operators (the `flow.if` conditions already have `greaterThan` and `lessThan`), and user-defined functions. Anything beyond this is a script. [inferred]

---

## 2. SoundFlow onboarding and first run, 2025–2026

### Pro Tools users (SoundFlow 6, Pro Tools 2025.10+)
1. "SoundFlow is automatically installed with Pro Tools 2025.10+. Simply install Pro Tools from Avid.com, no other action is needed." [read] https://soundflow.org/docs/getting-started/pro-tools
2. Sign in with **Avid** or **Sign in with SoundFlow** (in a browser). "The first time you access your SoundFlow account, you will be required to verify your email address using a one-time code." The Free tier gives "the included 1700+ commands for Pro Tools" and custom Keyboard, MIDI or OSC triggers on them. [read] same page.
3. The right-hand side panels of the Edit window hold the **SoundFlow panel** (deck plus Command Search) and the **Learn panel**. The Learn panel has interactive tutorials that "highlight relevant areas of the Pro Tools interface and perform actions automatically": *Welcome to Pro Tools, Recording Audio, Editing Audio, Working with MIDI*. "Flows" include Session Assistant, Select the Best Mic, Bounce Factory, **Stream Deck Setup**, Upload to Cloud and Cloud Marker Importer. [read] https://soundflow.org/integrations/pro-tools
4. **Session Assistant first run** [read] https://soundflow.org/docs/getting-started/session-assistant:
   1. Install PT 2025.10+ and SF 6.1.2+.
   2. Open the SoundFlow panel ("next to the Clip List") and sign in.
   3. Click Session Assistant and type a request.
   4. **Claim Your Credits Now** ("you may have to send your request again").
   5. Mic input, then **Select Audio Input Device**, then **Set up shortcut…** (hold to talk).
   6. **Send feedback** under each conversation.

   It needs a SoundFlow AI or Pro AI subscription. [read] https://soundflow.org/session-assistant

### Standalone install (their Logic page; the clearest full walk-through) [read] https://soundflow.org/docs/getting-started/logic-pro
1. Go to soundflow.org/signup (name, email, password), then **Create Account**, then the verification link, then the wizard's **Let's Get Started**, then a questionnaire, then the account page with **Start Free 30-day Trial Now**.
2. **Download**, then run the installer (macOS password if asked). A green check mark appears, then the menu bar app.
3. **Step #1**, then **Open System Settings**, then turn on SoundFlow under Accessibility, then **Step #3**.
4. **Sign In** from the menu bar app. The Editor opens on a **Welcome** screen listing global shortcuts ("Control + F1 to open the SoundFlow Editor"), then **Next**.
5. Choose **Official Integrations** (untick the ones you don't use), then **Get Started**.
6. **Quick Start Guide**: pick a device (Stream Deck, iPad, iPhone, Android), install the companion app, same Wi-Fi. It adds a **Finder deck** with an app trigger ("launch and switch between Finder, Safari, Pro Tools, and Logic Pro").
7. Then the **Get Started with SoundFlow** checklist, "beginning with the Intro Tour". The copied **My Logic Deck** is shown through the **Device** dropdown, then **Show Deck**.

Supporting evidence:
- **Changelog** [read] https://soundflow.org/changelog:
  - 5.0.4 (Jan 2022): "Improved onboarding with a Quick Start guide… with minimal user interaction";
  - "New Getting Started Checklist and interactive guides (user flows)";
  - "Remove the 'choose features' step when onboarding users";
  - "New 'Intro Tour' in the 'Learn' menu";
  - 5.6.0 (Feb 2024): "SoundFlow U – interactive tutorial technology";
  - 6.1.1 (Feb 2026): "Allow SoundFlow tutorials to work with the Editor more dynamically".
- **Stream Deck setup** [read] https://soundflow.org/docs/how-to/stream-deck/setting-up:
  1. menu bar icon, then **Set up Stream Deck**, then "Use your devices directly from SoundFlow";
  2. **Quit your Stream Deck app**, then stop it launching at boot (admin password), then **Restart SoundFlow**;
  3. tell devices apart by clicking coloured buttons ("green for Stream Deck Left…");
  4. names and a brightness slider, then **DONE**.
- **Icon states** are documented [read] https://soundflow.org/docs/getting-started/soundflow-basics/the-icon-app:
  - grey: working;
  - dark red: missing system settings;
  - pink: not signed in;
  - flashes blue while a command runs;
  - struck through: bypassed.

  Bypass is Ctrl+Esc. "Advanced > Stop all running commands" is in the icon's menu.
- **SoundFlow 6 config panels**: Statistics, Stream Decks ("new setup Flows"), Phones & Tablets, Keyboard & Mouse ("all keyboard shortcuts… from a single location"), Control Surfaces, Advanced – Log. [read] https://soundflow.org/news/soundflow-6
- **Friction seen in the forum** [read]: users who delete the Default Package must re-run the Quick Start to get the Finder deck back, and one says the checklist restore fails.
  - https://forum.soundflow.org/-9454
  - https://forum.soundflow.org/-12069
  - https://forum.soundflow.org/-14595
  - The checklist can be dismissed ("Dismiss checklist"): https://forum.soundflow.org/-10793

### SonicFlow today (read from `App/Onboarding/Onboarding.swift`, `docs/user-guide.md`)
1. **Welcome**: name; **Start solo** or join a team (invite code or file); migration guide link. Tags: "No account · No password · Works offline".
2. **Permissions**: Accessibility, Automation, then optional Input Monitoring, Screen Recording and Local network, each with a reason.
3. **Make it yours**:
   - pick DAWs, which picks the starter packs, with an English-menus note;
   - a design;
   - starter packs, including "Bring my SoundFlow scripts" and "Import my AppleScripts";
   - devices found: Stream Deck with the Elgato notice (Quit Elgato's app, Login Items), MIDI, and a phone paired in place.
4. **Run your first command**: Check my DAW card; tour list (run, palette, deck, Stop everything, Pause shortcuts); **Open my home folder**; show the setup deck; **Make your own** (two-step macro, Save and run, shortcut, Put it on a deck).
5. **Help > Get started**: a six-item checklist that ticks itself, with **Hide**. Identify and brightness per Stream Deck are on Connections. [read `App/Studio/ConnectionsScreen.swift:279-305`]

**Comparison** [inferred]: SonicFlow's flow is already shorter (no signup, trial, email code or installer password) and does more in place. SoundFlow's remaining advantages:
- per-DAW docs linked from setup;
- a canonical first macro inside the DAW (Playback Engine);
- a way to re-run setup;
- interactive "Intro Tour" and Learn tutorials;
- documented icon states.

### Small improvements for SonicFlow (3–6)
1. **Run setup again** (Help and Settings). It keeps everything you have and only re-offers starter packs, the setup deck and pairing. SoundFlow users need this when the default content is gone (threads above). Files: `App/AppScreens/HelpScreen.swift`, `App/AppModel.swift` (`prefs.onboarded`), `App/Onboarding/Onboarding.swift`. Size S. [inferred]
2. **Pro Tools first command: Setup > Playback Engine….** It's the exact macro SoundFlow teaches first ("open the Pro Tools playback engine window… 'Setup', 'Playback Engine...'") [read] https://soundflow.org/docs/macros/create-your-first-macro. It only opens a window. Add it to `safe` in `Engine/FirstCommand.swift` as confirm-only (the new real-menu-bar check), with a test in `Tests/EngineTests/FirstCommandTests.swift`. Size S. [inferred]
3. **Link the DAW's getting-started page from setup**: under "What do you work in?" once a DAW is picked, and on the Check my DAW card. Use `model.openHelp("getting-started-pro-tools")` and the same for `-logic` and `-live`. The docs exist; setup doesn't link them (only `openHelp("migration")` is called in onboarding). [read `Onboarding.swift:85`] Size S.
4. **"Watch one run" item in Get started.** It runs a starter command in Step through, with the UI inspector's highlight on each target before it's clicked. It's SonicFlow's honest, offline answer to SoundFlow's Learn tutorials and Intro Tour. Files: `Engine/GetStarted.swift`, `App/AppScreens/HelpScreen.swift`. Size S/M. [inferred]
5. **Document the menu bar icon states** in `docs/user-guide.md`: normal, `play.square.fill` while running, pause sign, and warning when Accessibility is missing or a key light can't read its menu (`App/SonicFlowApp.swift:41`, `App/AppModel.swift:263`). SoundFlow has a page for this. Size S. [read code / inferred]
6. **Show the Stop and Pause keys on the Permissions step**, before any command can run. SoundFlow's Welcome screen leads with global shortcuts. SonicFlow shows them only on step 4. Size S. [inferred]

---

## 3. Marketing site comparison

### soundflow.org home [read] https://soundflow.org
- **Nav**: Product, Learn & Docs, Apps & Store, Help, Forum, Pricing, Sign in, **Get started for free**.
- **Top**: release-news cards (6.1 "Session Assistant and Learning Assistant… No learning curve. No scripting required."; 6.0 "built directly into Pro Tools 2025.10").
- **Hero**: "Create more. Click less." / "Have SoundFlow do the boring work for you". CTAs: **Get 30 days for free**, **Download now (macOS)**.
- **Proof**:
  - "Trusted by the industry" (logos);
  - "Work like the pros / See how our Artists use SoundFlow";
  - four named testimonials (Andrew Scheps, Gavin Whelehan, Chris Shaw "saves me one or two work days per mix project", Steve Bissinger).
- **Blocks**:
  - Deep Stream Deck integration;
  - Design your own touch surfaces;
  - "Automate your work with easy macros… drag and drop";
  - programmable knobs;
  - integrations;
  - "More than macros" (eight features);
  - Avid Edition;
  - store ("thousands of free macros");
  - CTA "Start your free 30-day trial today".
- **Pro Tools page** [read] https://soundflow.org/integrations/pro-tools: "Now co-installed with Pro Tools 2025.10", with feature cards for the panels, Learn, Flows, Session Assistant and Bounce Factory 2.
- **Business pages** stress per-seat plans [read] https://soundflow.org/faq. (For the comparison only: SonicFlow proposes no tiers.)

### SonicFlow `Site/index.html` [read]
- **Hero**:
  - eyebrow "Free for macOS · pre-release";
  - H1 "Studio automation you own.";
  - a three-sentence lead;
  - pre-release status line;
  - CTAs "See what's built" and "Check a SoundFlow script";
  - an HTML drawing of the Pro Tools Mixing deck. Its labels match `Packs/pro-tools-starter/decks/3-mixing.json`. [read]
- Promises bar, then How it works (3 steps), seven feature cards, pack strips, the phone section with two real e2e screenshots, the SoundFlow comparison table (about 20 rows, sourced), Teams, FAQ (10), and the final CTA "Not released yet".
- **Proof**: test-captured screenshots, the script checker and sourced comparison rows. No testimonials or logos, and none may be invented. [read]

**Differences** [inferred]:
- SoundFlow sells outcomes (time saved) with third-party proof.
- SonicFlow sells ownership and is honest about status.
- SonicFlow's lead repeats the promises bar.
- The hero art isn't labelled as a drawing.
- The "building" card doesn't yet mention the calculate step.
- The comparison table doesn't credit SoundFlow's macro return values, Repeat N Times and If actions. Crediting them makes the table more trustworthy.

### Edits to `Site/index.html` (6 required, 1 conditional)
None touch strings asserted by `Tests/Site/site.test.js` (checked against its `includes(...)` list). [read]

**E1. Hero lead: drop the repeat of the promises bar.**
- Current: `Ready-made commands and decks for Pro Tools, Logic Pro and Ableton Live, and an editor to make your own for any Mac app. Run them from your keyboard, a Stream Deck or your phone. No subscription. No account. Works offline.`
- Proposed: `Ready-made commands and decks for Pro Tools, Logic Pro and Ableton Live, and an editor to make your own for any Mac app. Run them from your keyboard, a Stream Deck or your phone.`
- (The promises bar directly below says "Free forever, no tiers · No account · Works offline", and the meta description keeps "No subscription".)

**E2. Say the hero deck is a drawing.**
- Current: `The Mixing deck from the Pro Tools starter pack. <a href="packs.html">See every command</a>.`
- Proposed: `The Mixing deck from the Pro Tools starter pack, drawn from its deck file rather than a screenshot: the app hasn't run on a Mac yet. <a href="packs.html">See every command</a>.`

**E3. Mention the calculate step (built in `bda91ba`).**
- Current: `Steps can ask for a value, repeat, branch, pass results to later steps, and say in your words what went wrong.`
- Proposed: `Steps can ask for a value, repeat, branch, work out simple sums such as tempo + 1, pass results to later steps, and say in your words what went wrong.`

**E4. Credit SoundFlow's macro features fairly** (comparison row "Building commands", SoundFlow cell).
- Current: `Macro editor with an action search, Pick for on-screen controls, Copy as JavaScript and Convert to Script; script editor with code completion and inline errors; Command Templates with typed properties`
- Proposed: `Macro editor with an action search, Pick for on-screen controls, return values you drag into later actions, Repeat N Times and If actions (app, menu item, file, global state), Copy as JavaScript and Convert to Script; script editor with code completion and inline errors; Command Templates with typed properties`
- Add https://soundflow.org/docs/macros/advanced-macro-editing (already cited) and https://forum.soundflow.org/-15494 to the sources paragraph.

**E5. New comparison row after "Building commands".**
- Insert: `<tr><th scope="row">Counting and sums</th><td>Done in JavaScript: their forum answers for counters, +1 and version numbers are scripts</td><td>A Calculate step (+ − × ÷, round, min, max, clamp) in the macro editor; scripts for more</td></tr>`
- Cite https://forum.soundflow.org/-8997 and https://forum.soundflow.org/-11541 in the sources paragraph.
- Ship only with the Calculate step in a release build.

**E6. Answer "who has used it?" honestly, in place of testimonials.** New FAQ entry after "Do I need to know how to code?":
```
<details><summary>Has anyone used it yet?</summary><p class="s">Not on a real Mac or with a real DAW yet, so there are no reviews, quotes or customer logos here. What is checked on every build: the engine's automated tests, a lint of every pack file, and the phone page in a real browser, which is where the two phone pictures on this page come from. <a href="changelog.html">See what's built</a> and what's still untested.</p></details>
```

**E7 (conditional, `scripts/build-site.mjs`, not `index.html`): a way to hear about the release without email.**
- Current prerelease `CTA_TEXT`: `It hasn't run on a Mac yet. Read <a href="changelog.html">what's built</a>, browse <a href="packs.html">the packs</a>, or <a href="check.html">check a SoundFlow script</a> now.`
- Proposed, once an Atom feed of the changelog exists (build item 10): append ` There's no mailing list: follow <a href="changelog.xml">the changelog feed</a> to hear when it's released.`

---

## 4. Utility gaps: 8 common command kinds the starter packs don't cover

Already on the plan, so not repeated here: the plug-in loader, copying inserts and sends, AudioSuite by name, and Commit/Freeze. These are store "Most Popular" ranks 2, 3, 7, 10, 16 and 20, as listed in round 12. [read] https://soundflow.org/store/popular. Avid lists **Commit Track = Option+Shift+C**, so a basic Commit is a key press. [read] Avid shortcuts PDF below.

**Sources used below:**
- **AV** = Avid, *Pro Tools Shortcuts 2025.10*, Mac column, read today: https://resources.avid.com/SupportFiles/PT/Pro_Tools_Shortcuts_2025.10.pdf
- **LG** = Apple Logic Pro global key commands: https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac
- **LK** = Ableton Live 12 keyboard shortcuts: https://www.ableton.com/en/live-manual/12/live-keyboard-shortcuts/

Everything below was checked absent from `Packs/*/commands` by grep. [read]

| # | Kind of command | Evidence of demand | Portable to SonicFlow steps? Menus and keys |
|---|---|---|---|
| 1 | **Buffer size: tracking vs mixing** | Five forum threads ("How to set the Playback Engine buffer size?", "toggle… H/W Buffer size…") [read] https://forum.soundflow.org/-1171, https://forum.soundflow.org/-2251 | **Yes, menus plus a pop-up.** PT: **Setup > Playback Engine…**, then set the buffer pop-up to `"<N> Samples"`, then **OK** (forum scripts by SoundFlow's founder [read] -1171, -2251; the menu is in https://soundflow.org/docs/macros/create-your-first-macro [read]). Logic: Settings (Cmd+, [read LG "Open Settings Command-Comma"]) > **Audio** > Devices, **I/O Buffer Size** pop-up [read] https://support.apple.com/guide/logicpro/audio-devices-settings-lgcpbb81aca5/mac. Apple's own tip mentions people "often switch the I/O buffer size between a higher value (for mixing) and a lower value (for recording)". Live: Settings Cmd+, [read] https://www.ableton.com/en/live-manual/12/first-steps/, Audio tab "latency settings"; the exact "Buffer Size" label is **unverified**. Build as one command with presets 64 / 1024. |
| 2 | **Save as next version** (Mix v3 → v4) | "Save Session as New Version" is in SoundFlow's Pro Tools Utilities package; several threads [read] https://forum.soundflow.org/-11541, -7646, -10753, -17134, https://forum.soundflow.org/-13514 | **Yes, with `text.nextNumber` (section 1).** PT: **File > Save As…**, Cmd+Ctrl+S ("Save As (sessions)" [read AV File menu]; older versions show "Save Session As…" with a real "…" [read] -11541). Logic: **File > Save As…** [read] https://support.apple.com/guide/logicpro/save-projects-lgcpce128e82/mac; "Save Project as" Shift-Cmd-S [read LG]. Live: **File > Save Live Set As…** Cmd+Shift+S [read LK]. The name comes from the front window's title or the Save dialog's name field [inferred]. Then type the new name and press Save. |
| 3 | **Move selected tracks to a new folder** (PT) | Store: "Barry Weir Pro Tools 2020 Folders", "CW Pro Tools Utilities" (moving tracks to folders) [read] store/popular; https://forum.soundflow.org/-1926 [read] | **Yes, a key.** PT **Track > Move to New Folder** = Cmd+Opt+Shift+N [read AV Track Menu]; the track name's context menu has **Move To** (> New Folder… / folder names [read -1926]). Logic (Track Stack) and Live (Group) are already covered. |
| 4 | **Hide all floating windows** (PT) | Threads https://forum.soundflow.org/-8511, -12293, -521 [read]. SoundFlow has built-in `viewCloseFloatingWindows` [read -8511] | **Yes, a key.** PT **Window > Hide All Floating Windows** = Cmd+Opt+Ctrl+W [read AV Window Menu]. Logic: Show/Hide All Plug-in Windows = V [read LG], already `logic-plugin-windows`; Live: already `live-plugin-windows`. |
| 5 | **Recall window layouts** (PT Window Configurations, Logic screensets) | https://forum.soundflow.org/-14814, -8511 [read] | **Yes, keys.** PT: recall = keypad **. N *** (N = 1–99); store = **. N /**; Show Window Configuration List Cmd+Opt+J [read AV "Window Configuration" and Window Menu]. SonicFlow has `num.`, `num1`…`num*` key names [read `Engine/KeyboardMap.swift:14-19`]. Logic: Recall Screenset 1–9 = **1–9**, 1x–9x = Ctrl+1–9 [read LG]; "press any numeric key except 0", "Shift while entering the first digit" for two digits [read] https://support.apple.com/guide/logicpro/create-recall-and-switch-screensets-lgcp9bbbcb23/mac. Build 1–5 as presets of one command per DAW. |
| 6 | **Batch rename / number tracks** (Audio 1…n, sequential names) | https://forum.soundflow.org/-3168 ("Duplicate track and rename sequentially") [read] | **Partly.** PT has its own **Batch Rename** on the track name context menu, with a dialog that has Replace Cmd+R, Trim Cmd+T, Add Cmd+D and **Numbering Cmd+N** [read AV "Batch Track Rename and Batch Clip Rename Dialogs", track menu list]. Batch Rename selected Clips = Ctrl+Shift+R [read AV Clip List]. So "open Batch Rename, tick Numbering" is portable. SonicFlow's own loop rename needs `index + 1` (section 1). Logic and Live: per-track rename, already covered; sequential numbering needs a loop [inferred]. |
| 7 | **Session clean-up** (select unused clips, clear them; clear clip gain) | Store: Clip Gain Utilities, "Session Prep Helpers" [read store/popular] | **Yes, keys, with a confirm dialog.** PT Clip List: Select Unused Clips Cmd+Shift+U, Clear selected Clips Cmd+Shift+B; Clear Clip Gain Ctrl+Shift+B [read AV Clip List and Clip Gain]. The Clear dialog's button titles (Remove / Delete) are **unverified**; mark the command `destructive`. |
| 8 | **Tempo up/down or set tempo** (beyond Live OSC, done) | https://forum.soundflow.org/-1689 ("Entering value into Tempo Operations 'Tempo' field") [read] | **Partly.** PT: **Event > Tempo Operations** window = Opt+2 on the keypad [read AV Event Menu], then set its Tempo field (a `ui.setValue` target, **unverified**). Logic: double-click the LCD tempo and type, or the Tempo List [read] https://support.apple.com/guide/logicpro/set-the-project-tempo-lgcpce0ff024/mac; no default key; AX exposure of the LCD is **unverified**. Use `state.get` or `ui.getValue`, then `system.calculate`, then `ui.setValue`. |

**Small extras with exact sources** (S each, PT):
- **Export session info**: the menu path "File > Export > Session Info" is quoted on https://soundflow.org/session-assistant [read] (the full title may end "as Text…", **unverified**). It backs a "session notes" command; the Notes package is store rank 4.
- **Scroll to Track**: Cmd+Opt+F [read AV Track Menu].
- **Open or close folder tracks**: Shift+F [read AV].

---

## 5. Prioritised build list for the next round

Merged with round 13's "Next round": item 3 (AbletonOSC check) is done in `f707a13`, and its e2e stand-in for Live in `bfda97e`; item 4 (arithmetic) is done in `bda91ba`, with follow-ups below; item 5 (Live first-command items) is done in `a16eb9f`. Pack commands are generated by `scripts/make-starter-packs.py` (the JSON in `Packs/` is its output). [read]

1. **Calculate follow-ups (S).**
   - Stop `{{…}}` rendering inside `expression`, which fixes the silent ` + 1` → 1 and the exactly-`"{{x}}"` cases.
   - Add `digits` padding.
   - Add `number` (index + 1) in `flow.repeat` and `flow.forEach`.
   - Lint bare names with "Did you mean".
   - Files: `Actions/PortableActions.swift`, `Engine/Runner.swift:548` (`skipKeys`), `Engine/Calculation.swift`, the lint code, `Tests/EngineTests/CalculationTests.swift`, `docs/actions.md`.
2. **`text.nextNumber` step plus "Save as next version" for all three DAWs (M).**
   - Gap 2. Engine: `Actions/PortableActions.swift`, `Engine/ActionCatalog.swift`, `Engine/ActionExamples.swift`.
   - Commands `pt-save-next-version`, `logic-save-next-version` and `live-save-next-version` in `scripts/make-starter-packs.py`. They're destructive-safe: Save first.
3. **Plug-in menus: `ui.popUpFind` (M).** Carried as round 13 item 1: exact paths first, then the menu tree, then a "search…" item; Pro Tools' "change the existing insert?" dialog. `Actions/Mac/`, `Engine/MenuMatch.swift`.
4. **Insert-any-plug-in commands and a Plugins deck per DAW (M).** Carried as round 13 item 2. Pro Tools first free slot or slots A–J; Logic Mix > Search and Add Plug-in (Ctrl-Cmd-P); Live Cmd+F. `scripts/make-starter-packs.py`, `Packs/*/decks`.
5. **Buffer size commands (S).** Gap 1. PT Playback Engine pop-up, Logic I/O Buffer Size, Live Audio settings; presets "Tracking 64" and "Mixing 1024", each a confirm-only first run. `scripts/make-starter-packs.py`.
6. **Pro Tools session set (S).**
   - Move to New Folder (Cmd+Opt+Shift+N);
   - Hide All Floating Windows (Cmd+Opt+Ctrl+W);
   - Window Configuration recall 1–5 (`num.`, `numN`, `num*`);
   - Batch Rename (track context menu) and Clip Batch Rename (Ctrl+Shift+R);
   - Select Unused Clips (Cmd+Shift+U);
   - Clear Clip Gain (Ctrl+Shift+B);
   - Commit Track (Opt+Shift+C);
   - Scroll to Track (Cmd+Opt+F).

   All are from AV. Add them to a "Session" deck. `scripts/make-starter-packs.py`, `Packs/pro-tools-starter/decks/`.
7. **Logic screensets 1–5 (S).** Keys 1–5 from LG, as presets of one command, on the Logic Tracking deck.
8. **Setup touches (S).**
   - Run setup again;
   - Playback Engine as a confirm-only Pro Tools first command;
   - getting-started links in setup;
   - Stop and Pause keys on the Permissions step.

   Files: `App/AppScreens/HelpScreen.swift`, `App/Onboarding/Onboarding.swift`, `Engine/FirstCommand.swift`, `Tests/EngineTests/FirstCommandTests.swift`.
9. **Site edits E1–E6 (S).** `Site/index.html`; re-run `node Tests/Site/site.test.js` and the layout test.
10. **Changelog Atom feed (S).** `scripts/build-site.mjs`, giving `Site/dist/changelog.xml`. Then E7.
11. **Home decks with sub-decks (M).** Carried as round 13 item 7. `Packs/*/decks`, `App/Decks/`.
12. **Still carried (L, unchanged):**
    - the Live 12 Shift+letter keys after clash checks (S);
    - a surface on the Mac screen;
    - surface variables and presets;
    - `sf.surfaces` compatibility;
    - numbered-key presets and the icon picker;
    - the Live view check;
    - Logic keys by version;
    - Pro Tools copy inserts and sends, AudioSuite by name, and Freeze;
    - the real-Mac pass and universal build.

---

## 6. Unverified

- **No SoundFlow maths, counter or set-variable macro action.** This is an absence finding from the docs, the changelog, the API index and forum searches. SoundFlow's in-app action list (or the "Learn panel" in 2025.10+) wasn't seen, since that would need an account.
- **Whether `GlobalStateGetValue` appears as a macro action** in the editor (only the API type was read).
- **The content of SoundFlow's YouTube onboarding videos** ("How to get started with SoundFlow 6"): not watched. The Learn panel tutorial steps are known only from the integration page's list.
- **Whether SoundFlow 6's standalone first run still has the questionnaire and Quick Start steps** exactly as the Logic getting-started page shows. That page's screenshots may predate 6.0.
- **Live 12 menu and setting titles:**
  - the Audio tab's exact "Buffer Size" label;
  - whether File's item is spelled "Save Live Set As…" (the shortcut table says so; the menu itself wasn't seen).
- **Pro Tools 2025.10 titles:**
  - the Playback Engine buffer pop-up's item titles (`"512 Samples"` comes from forum scripts, 2020–2022);
  - whether Save As is "Save As…" or "Save Session As…" in the menu (Avid's table says "Save As (sessions)");
  - the Clip List Clear dialog's buttons;
  - the Tempo Operations Tempo field's accessibility;
  - "File > Export > Session Info as Text…" (full title).
- **Pro Tools "Show Only Selected Tracks"**: not in the Avid shortcuts guide, so left out.
- **Logic LCD tempo field accessibility**: whether `ui.setValue` can set it.
- **The two silent-wrong `{{…}}` cases in `system.calculate`** are read from the code (`Engine/Runner.swift:548`, `Engine/CommandFile.swift` `Template.render`). They were not run.
- **SonicFlow's app views** still haven't run on a Mac. Every "S" in section 5 for `App/` is parse-check-only on Linux.

## Sources read directly (this round)

- **soundflow.org:**
  - https://soundflow.org
  - /docs
  - /docs/getting-started/install-soundflow
  - /docs/getting-started/pro-tools
  - /docs/getting-started/session-assistant
  - /docs/getting-started/logic-pro
  - /docs/macros/create-your-first-macro
  - /docs/macros/advanced-macro-editing
  - /docs/how-to/stream-deck/setting-up
  - /docs/getting-started/soundflow-basics/the-icon-app
  - /docs/api/globals
  - /docs/api/interfaces/globalstategetvalueactionargs
  - /changelog
  - /news/soundflow-6
  - /session-assistant
  - /integrations/pro-tools
  - /avid
  - /faq
  - /pricing
  - /store/popular
- **forum.soundflow.org** posts -14045, -15494, -3776, -6345, -8997, -9707, -4843, -11541, -7646, -13839, -1171, -2251, -1926, -8511, plus search-result excerpts named above.
- **Avid:** https://resources.avid.com/SupportFiles/PT/Pro_Tools_Shortcuts_2025.10.pdf
- **Apple:**
  - https://support.apple.com/guide/logicpro/global-commands-lgcp02bf31b6/mac
  - …/audio-devices-settings-lgcpbb81aca5/mac
  - …/save-projects-lgcpce128e82/mac
  - …/set-the-project-tempo-lgcpce0ff024/mac
  - …/create-recall-and-switch-screensets-lgcp9bbbcb23/mac
- **Ableton:**
  - https://www.ableton.com/en/live-manual/12/live-keyboard-shortcuts/
  - …/first-steps/
  - …/audio-clips-tempo-and-warping/
  - …/computer-audio-resources-and-strategies/
- **AbletonOSC README** (tempo and panning addresses): https://github.com/ideoforms/AbletonOSC
