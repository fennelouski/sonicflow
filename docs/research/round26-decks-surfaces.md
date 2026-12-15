# Round 26 research: decks, Stream Deck and phone surfaces vs SoundFlow

Claims are marked [read: source] or [inferred]. Repo paths are relative to the repository root.

## Comparison

| Area | SoundFlow | SonicFlow | Verdict |
|---|---|---|---|
| Stream Deck setup | A wizard from the menu bar icon: choose direct integration, quit Elgato's app, restart, match device names, set brightness [read: /docs/how-to/stream-deck/setting-up] | Direct HID. Elgato's app and SoundFlow are detected, with a Quit button. Names, brightness, Identify and a "Starts on" deck per serial number [read: Triggers/StreamDeckSetup.swift, docs/user-guide.md] | Par, and no restart |
| Models | Original, MK.2, scissor MK.2, Mini, Mini MK2, XL and XL v2, +, Pedal, 5×3 Module, and basic Neo since 5.8.0 ("no touch display yet") [read: soundflow.org/changelog]. Studio is not supported [read: search snippet of forum -14586] | The same set without Neo, plus the 6- and 32-key Modules. None of it has been tried on hardware [read: Triggers/StreamDeckProtocol.swift:24-45] | SoundFlow is ahead on Neo |
| Deck editing | Select a key, then Add Existing Command, or pin the deck and drag. Three sizes in the editor, plus Cut, Copy and Paste [read: /docs/decks/designing-decks, /docs/decks/pinning-decks, changelog 4.3.0] | Drag commands or keys, an icon picker, Stream Deck + dials, notes about keys a smaller device won't show, and Add to deck from the Library [read: App/Decks/DecksScreen.swift, App/Library/LibraryScreen.swift:527] | Better, but no copy, paste or undo for keys [read: DecksScreen.swift:218-223] |
| Templates and generated decks | "Dynamic Decks & Templates/Presets (for SoundFlow Developers)" since 4.2.0 [read: changelog]. Staff say fully dynamic decks need the Developer Program, so users build a static deck per show [read: forum -11170, -12522] | List decks for everyone: free keys fill from live state, with More to page and the selected item lit [read: Engine/DeckList.swift]. All commands decks are generated when the packs are built, by a Python script [read: scripts/make-starter-packs.py:1264] | Better. Decks have no presets, though surfaces do |
| Phone and tablet | Native iOS and Android app with a home grid of decks and surfaces. Decks can be hidden from it, and decks go up to 30×30 [read: /docs/decks/mobile-devices, changelog 5.1.10]. Surfaces need Pro [read: /docs/glossary] | A browser page (PWA) with QR pairing, decks as tabs, designed surfaces, Mixer and Search, and a Mac Deck window [read: Surfaces/src/app.ts, App/Compact/DeckWindow.swift] | Par. Nothing to install, but every top-level deck becomes a tab |
| Key labels and live state | Staff say icon states are for developer-made premium packages, and they turned down general toggles because the key's state can drift from the app's (SF-999, still open in 2026) [read: forum -13659, -11329] | State rules on every key: colour, label and icon change from state. Packs read ticked menu items such as `protools.loop`, so the key follows the app rather than a copy of its state. Running and failed looks are built in [read: Engine/Models.swift:178-235, docs/user-guide.md] | Clearly better. But `{{key}}` in a deck key's label is not filled (see gap 1) |
| First working deck | A Quick Start for Stream Deck or iPad since 5.0.4, or an app trigger set up by hand [read: changelog, /docs/decks/designing-decks] | Setup installs the DAW's pack, then offers to show its deck or phone surface, and a Get started checklist ticks itself [read: App/Onboarding/Onboarding.swift:672-705, Engine/GetStarted.swift] | Better flow, but on a 15-key deck it picks the wrong deck (see gap 2) |

## Gaps and fixes

1. **Live values don't show on deck keys.** `SurfaceItem.liveText` fills `{{protools.tempo}}` only for items on designed surfaces [read: Core/Workspace.swift:525,538]. The Stream Deck draws `b.label` as it is [read: App/AppModel.swift:861], and the phone's deck view does the same [read: Core/Workspace.swift:484]. Yet the "Count up and show it on a key" script template says "A key or label with {{take.number}} shows it" [read: Engine/ScriptTemplates.swift:78]. That is untrue on a deck key, which shows the braces. Fix: fill the label once, in `DeckButton.resolved(with:)`, so the Stream Deck, the phones, the Deck window and the designer all agree.

2. **On a 15-key Stream Deck, setup picks the wrong first deck.** `GetStarted.deck(forApp:fitting:)` prefers a deck that matches the device's size [read: Engine/GetStarted.swift:54-63]. The Pro Tools, Logic and Live default decks are 3×4 [read: Packs/*/decks/1-*.json]. Simulating the ranking, an MK.2 user gets Pro Tools **Markers**, a list deck that reads "No markers yet: press Refresh". Logic users get Transport and markers, and Live users get Arrangement [inferred: ranking re-run in Python over the pack JSON]. The Pro Tools guide tells them to put Tracking on the Stream Deck instead [read: docs/getting-started-pro-tools.md:19]. Also, `defaultDeck(for:)` takes the first deck of the right size from an unordered dictionary, ignoring the app [read: App/AppModel.swift:729-733]. Fix: make the starter default decks 3×5, the 15-key size, and rank list decks and All commands last. `defaultDeck` should use `GetStarted.deck` for the app in front.

3. **Every deck is a phone tab.** The phone shows every top-level deck and surface as a tab [read: Surfaces/src/app.ts:361-372]. With the Pro Tools pack alone, that is about 16 tabs [inferred: 13 top-level decks plus 3 surfaces]. SoundFlow can hide a deck from the phone [read: changelog 5.1.10]. Also, `running.has(b.label)` marks a key as running only when its label matches the command's name [read: app.ts:333]. Fix: send each deck's app in the snapshot, show the front app's decks first, put the rest behind a "More decks" tab, and add a "Show on phones" toggle.

4. **Toggles take hand-built rules.** A key that follows the app's real state is what SoundFlow users keep asking for [read: forum -11329], but here it takes two state rules written by hand [read: DecksScreen.swift StateRulesEditor]. Fix: a "Shows on/off from…" control in the key inspector. Pick a state key that a pack keeps up to date, give the on label, icon and colour, and the rules are written for you.

5. **Neo.** SoundFlow has had basic Neo support since 5.8.0. SonicFlow's site says SoundFlow has "not Neo" [read: Site/index.html:105], which is now wrong.

6. **The designer has no copy, paste, duplicate or undo for keys.** SoundFlow has had Cut, Copy and Paste since 4.3.0 [read: changelog].

7. **Users can't generate decks.** The All commands generator exists only in Python at build time [read: scripts/make-starter-packs.py:1264-1300]. A user with 40 commands tagged "ADR" can't get a deck of them in one step [inferred]. A list deck covers data from state, but not a set of commands.

## Build list (in priority order)

1. **Live text on deck keys.** Size **S**. **Mac:** no for the code and tests, a quick look on hardware later. Move `liveText` somewhere both kinds of item can use it, and apply it in `DeckButton.resolved(with:)`. Files: `Engine/SurfaceLayout.swift`, `Engine/Models.swift`, `Core/Workspace.swift`, `App/AppModel.swift`, `App/Decks/DecksScreen.swift` (DeckKey), `App/Compact/CompactViews.swift`, `Tests/EngineTests/SurfaceLayoutTests.swift`, `docs/user-guide.md` (Decks).

2. **The right first deck.** Size **S**. **Mac:** no. Make the default decks 3×5 by filling the three spare keys in the generator, and rank list decks (`list != nil`) and All commands last. `defaultDeck(for:)` should go through `GetStarted.deck` with the app in front. Files: `Engine/GetStarted.swift`, `App/AppModel.swift`, `scripts/make-starter-packs.py`, `Packs/{pro-tools,logic-pro,ableton-live}-starter/decks/1-*.json`, `Tests/EngineTests/GetStartedTests.swift`, `docs/getting-started-*.md`.

3. **Phone tabs follow the app, with a hide flag.** Size **M**. **Mac:** no for the engine and the web page, yes for the toggle in the designer. Add `app` and `hideOnPhones` to the snapshot's DeckView and order the tabs by the front app. Fix the running check so it uses the command rather than the label. Files: `Engine/Models.swift` (Deck), `Core/Workspace.swift`, `Server/SurfaceServer.swift` (SurfaceSnapshot), `Surfaces/src/app.ts`, `App/Decks/DecksScreen.swift`, `Tests/EngineTests/TargetAndDeckTests.swift`.

4. **A one-step on/off key.** Size **S–M**. **Mac:** yes, for the SwiftUI inspector. A `StateRule.toggle(key:on:)` helper in the engine, and a picker that lists the state keys packs keep. Files: `Engine/Models.swift`, `App/Decks/DecksScreen.swift` (ButtonInspector, StateRulesEditor), `Packs/*/pack.json` (stateWatches), `docs/user-guide.md`.

5. **Stream Deck Neo, and the site correction.** Size **M**. **Mac:** yes, plus a Neo, to confirm. Its product ID, key size, info screen and touch keys need checking against python-elgato-streamdeck and Elgato's HID docs [inferred: not checked this round]. Change the site's SoundFlow cell to "basic Neo since 5.8.0, no touch display" now, since that is a fact we can already state. Files: `Triggers/StreamDeckProtocol.swift`, `Engine/Models.swift` (Deck.presets), `Tests/TriggersTests/TriggersTests.swift`, `Site/index.html`, `docs/user-guide.md`.

6. **Key copy, paste, duplicate and undo in the designer.** Size **S**. **Mac:** yes. Add Cmd-C, Cmd-V and Cmd-D on the selected key, Copy and Paste in the key's right-click menu, and undo through `UndoManager` for place, swap and clear. Files: `App/Decks/DecksScreen.swift`.

7. **Make a deck from commands.** Size **M**. **Mac:** no for the engine, yes for the menu item. Port the All commands paging (sub-decks with More and Back) to a Swift `DeckGenerator`, so the generator script and the Library ("New deck from tag or selection…", at the device's size) share one code path. Files: new `Engine/DeckGenerator.swift`, `App/Library/LibraryScreen.swift`, `App/Decks/DecksScreen.swift`, `scripts/make-starter-packs.py`, `Tests/EngineTests/`.

## Sources

- soundflow.org: /docs/decks/designing-decks, /pinning-decks, /add-to-deck, /mobile-devices, /docs/how-to/stream-deck/setting-up, /docs/help/stream-deck, /docs/glossary, /changelog.
- forum.soundflow.org: -11170, -12522, -13659, -11329, -14586 (search snippet only).
- Nothing was run on a Mac or on Stream Deck hardware.
