# Round 23 research: iZotope RX starter pack, Live's hard-to-map commands, Logic patches, SoundFlow news, the site

Written 15 December 2026. Each claim is marked [read: source] or [inferred]. "repo:" is a path in `/home/user/sonicflow`.
SonicFlow is free for everyone, forever. Nothing here proposes a tier, trial or paywall. SoundFlow's plans appear only as facts.

Sources read in full or in part:
- **RX11M** = iZotope RX 11 Manual (English PDF, 12.5 MB), `https://www.native-instruments.com/fileadmin/ni_media/downloads/manuals/RX/RX_11_Manual_English.pdf`, extracted with `pdftotext`. Chapter 70 is the shortcut table (pp. 219–227). docs.izotope.com and the old S3 help for RX 10/11 return 403 [read: curl].
- **RX12RN** = RX Advanced release notes, `https://www.izotope.com/en/products/release-notes/rx-advanced-release-notes`.
- **L12M** = Ableton Live 12 Manual PDF dated 2026-10-01, `https://cdn-resources.ableton.com/resources/pdfs/live-manual/12/2026-10-01/live12-manual-en.pdf`, plus the HTML chapters `live-keyboard-shortcuts` and `arrangement-view`. **L12RN** = `https://www.ableton.com/en/release-notes/live-12/`.
- **PTRG** = Pro Tools Reference Guide 2025.10 PDF (as in round 22).

---

## 1. iZotope RX starter pack

### 1a. Which RX, which bundle ID
- **RX 12 is current.** 12.0.0 shipped 28 April 2026; 12.1.0 on 15 October 2026. macOS Sonoma 14.7, Sequoia 15.7, Tahoe 26.4 [read: RX12RN]. iZotope was sold to Boris FX (announced 2 July 2026); 12.1.0 notes say "CHANGED Branding in product and installer" and add "BorisFX license activation" [read: RX12RN; search summaries of borisfx.com and trade press].
- **RX 12's notes list no shortcut or menu changes** [read: RX12RN]. RX 12 adds Scene Rebalance, Stems View, Trim Silence, a module search bar and a resizable History panel [read: https://www.izotope.com/en/products/rx/whats-new]. So RX 11's table below is the best public source for RX 12 too [inferred; check on a Mac].
- **Bundle IDs change with the major version.**
  - RX 12: a public setup script records that "the RX on this Mac was the standalone "iZotope RX 12 Audio Editor", com.izotope.RX12", and that the ID "changes with its version" (an older one was `com.izotope.RXPro`) [read: https://raw.githubusercontent.com/sevmorris/mrk/HEAD/assets/preferences/audio-hijack-defaults.sh].
  - RX 11: a nix-darwin config writes defaults to `com.izotope.RX11` (and lower-case `com.izotope.rx11`) [read: https://raw.githubusercontent.com/tshasan/nix/HEAD/modules/hosts/personal-mac/default.nix]. A defaults domain is usually the bundle ID [inferred].
  - App path: `/Applications/iZotope RX 12 Audio Editor.app` [read: same script's glob `/Applications/iZotope RX * Audio Editor.app`].
  - `com.izotope.rx` is the ID of `iZRX11Core.bundle`, a library, not the app [read: GitHub code search hit in a crash log].
- **SonicFlow today** knows `com.izotope.RX10` and `RX11` only [read: repo `Engine/AutomationError.swift:154-166`, `App/Studio/ConnectionsScreen.swift:20` lists RX10 alone]. A command has one `app` bundle ID [read: repo `docs/command-format.md:36`]. One RX pack therefore can't cover RX 10, 11 and 12 without a change (build item 2).

### 1b. Editions
- RX 11 Standard and Advanced share one manual; Advanced-only items are tagged ADV [read: RX11M ch. 2].
- **RX Elements has no Audio Editor** in RX 10/11: it's six plug-ins (De-click, De-clip, De-hum, De-reverb, Voice De-noise, Repair Assistant) [read: search summary of izotope.com pricing page and a support article titled "I Cannot Find the RX 10 / 11 Elements Standalone Audio Editor" (403 when opened)]. RX 12 Elements: not confirmed.
- RX 11 module table, Standard and Advanced both: Breath Control, De-bleed, De-click, De-clip, De-crackle, De-ess, De-hum, De-plosive, De-reverb, Dialogue Isolate with De-reverb, Fade, Gain, Mouth De-click, Music Rebalance, Normalize, Repair Assistant, Spectral De-noise, Spectral Repair, Voice De-noise, Batch Processor, Module Chain, Find Similar, Instant Process. Advanced only: Ambience Match, Azimuth, Center Extract, De-rustle, De-wind, Deconstruct, Dialogue Contour, EQ Match, Leveler, Spectral Recovery, Wow & Flutter, multichannel [read: RX11M pp. 2–4].
- The manual contradicts itself on Dialogue Isolate: the comparison table says Standard and Advanced, the Module List says ADV [read: RX11M pp. 3, 67]. Chapter 33 says "STD & ADV" [read: RX11M p. 113].
- Repair Assistant's **Open Module Chain** button is Advanced only [read: RX11M p. 59].
- RX 12: Breath Control and De-bleed are "Included in RX Standard and Advanced"; Ambience Match, Azimuth and Center Extract "Included in RX Advanced" [read: izotope.com/en/products/rx/compare via fetch]. Prices: RX 12 Elements $99, Standard $399, Advanced $1,399 [read: whats-new fetch].

### 1c. Default Mac shortcuts (RX 11 Audio Editor)
All from RX11M ch. 70 [read], "Default Mac Shortcut" column, with RX's command name.

| Job | Mac key | RX command name |
|---|---|---|
| Open / Save / Save As | Cmd+O / Cmd+S / Shift+Cmd+S | File.Open / File.Save / File.SaveAs |
| Overwrite Original File | Opt+Cmd+S | File.SaveOverwriteOriginal |
| Export… / Export Selection… | Cmd+E / Shift+Cmd+E | File.Export / File.ExportSelection |
| Open Batch Processing window | Cmd+B | File.BatchProcessing |
| **Send Connect clips back to host** | **Cmd+Return** | File.SendConnectClipsBackToHost |
| Discard Connect clips | Cmd+Delete | File.DiscardConnectClips |
| Undo / Redo | Cmd+Z / Shift+Cmd+Z (or Cmd+Y) | Edit.Undo / Edit.Redo |
| Select All / Deselect | Cmd+A / Cmd+D | Edit.SelectAll / Edit.Deselect |
| Trim to Selection | Cmd+T | Edit.TrimToSelection |
| Find Similar Event window / Next / Previous | Cmd+F / Shift+Cmd+F / Opt+Cmd+F | Edit.FindSimilarEvent… |
| Add Marker or Region | M | Edit.AddMarkerOrRegion |
| Toggle Instant Process | I | Edit.EditorCursorMode.ToggleInstant |
| Preview / Preview Bypass | Shift+Space / Shift+B | Transport.PreviewOrStop / TogglePreviewBypass |
| Play or Stop / Loop | Space / Cmd+L | Transport.PlayOrStop / ToggleLooping |
| Zoom to selection / Zoom out full | Cmd+\ / Cmd+0 | Zoom.TimeSelection / Zoom.AllOutFull |
| Open Module Chain window | C | View.ToggleModuleChainVisible |
| Markers window / Spectrum / Waveform Stats | Opt+M / Opt+R / Opt+D | View.Toggle… |
| Cursor tools: time / time-freq / freq / lasso / brush / wand | T / R / F / L / B / W | Edit.EditorCursorMode.… |

Module pairs, open and process ("Apply") [read: RX11M pp. 225–227]:

| Module | Open | Process | Module | Open | Process |
|---|---|---|---|---|---|
| De-clip | Shift+1 | Cmd+1 | Gain | Shift+Opt+6 | Opt+Cmd+6 |
| De-click | Shift+2 | Cmd+2 | EQ | Shift+Opt+7 | Opt+Cmd+7 |
| De-hum | Shift+3 | Cmd+3 | Mixing | Shift+Opt+8 | Opt+Cmd+8 |
| Voice De-noise | Shift+4 | Cmd+4 | Loudness | Shift+Opt+4 | Opt+Cmd+4 |
| De-plosive | Shift+5 | Cmd+5 | Time & Pitch | Shift+Opt+3 | Opt+Cmd+3 |
| Spectral Repair | Shift+6 | Cmd+6 | Plug-in | Shift+Opt+5 | Opt+Cmd+5 |
| Deconstruct (ADV) | Shift+7 | Cmd+7 | Resample | Shift+Opt+9 | Opt+Cmd+9 |
| De-reverb | Shift+8 | Cmd+8 | Leveler (ADV) | Shift+Opt+0 | Opt+Cmd+0 |

Also "Learn Voice De-noise" Shift+Opt+Cmd+5 and "Suggest De-hum" Shift+Opt+Cmd+4 [read: p. 227].

**No default key** (not in the table) [read: RX11M ch. 70]: Repair Assistant, Spectral De-noise, Dialogue Isolate, Mouth De-click, Normalize, Fade, Breath Control, De-ess. For these use the **Modules** menu, which has three parts: **Open Module Window**, **Learn** and **Render** ("Render settings for any module on the current selection without opening the associated module window") [read: RX11M pp. 42–43]. Exact submenu item titles need a Mac [inferred].
- Repair Assistant opens from "the Repair Assistant button in the upper right-hand corner"; choose Voice or Music, click Learn, then **Render** "in the bottom right-hand corner" [read: RX11M pp. 58–59].
- A module's apply button is **Render**; Compare is the other footer button [read: RX11M pp. 59, 65].
- Fade has no fade-in/out keys: its Fade Type menu holds the curve, and "Fade in: Log" style settings are applied by Render or by Instant Process in Fade mode [read: RX11M p. 161].
- Undo History is a pane in each file tab; items can be renamed; Export History writes XML [read: RX11M ch. 9].

**The manual disagrees with itself** — probe these on a Mac [read: RX11M pp. 39, 220–222]:
- Select All: Cmd+A (table) vs "[Ctrl/Cmd-Shift-D]" (menu chapter); Reselect: Shift+Cmd+D (table) vs Esc (menu chapter).
- Close All is listed as "shift+V", which is also Paste Special > Mix. Almost certainly a typo.
- The Cut and Copy rows have their command names swapped.
- Safe choice: use only the module keys, Cmd+Return, Cmd+B, C, I and Cmd+F to Cmd+T, and use menu clicks for the rest [inferred].

### 1d. RX Connect round trip (Pro Tools)
[read: RX11M ch. 68, pp. 204–206]
1. Select the clip(s); open RX Connect "from the AudioSuite Noise Reduction menu". The plug-in is named per version: the Audition section calls it "RX 11 Connect" [read], so in Pro Tools it is probably **AudioSuite > Noise Reduction > RX 11 Connect** (or **RX 12 Connect**) when menus are organised by category [inferred].
2. Choose **Repair** ("Send For Repair") rather than **Reference**, then click **Send**. RX opens with the clip.
3. Edit in RX; then **Send back**, a button "at the top of the window" / "in the RX file tab display", or Cmd+Return.
4. Back in Pro Tools, click **Render** in the RX Connect AudioSuite window.
- AudioSuite options matter: Clip-by-clip or Entire selection; Mono or Multi-input; Overwrite files, Create individual files or Create continuous files. Mono mode can exceed the 32-file limit.
- SoundFlow staff tell users to set Pro Tools' "Organize Plugin Menus By:" to "Category & Manufacturer" for their RX Connect command [read: https://forum.soundflow.org/-12392, 6 April 2024].
- Pro Tools 2025.10 also ships **iZotope RX Spectral Editor** as an ARA plug-in: Clip > iZotope RX Spectral Editor > Edit, or Track > … > Edit [read: PTRG pp. 1305–1306].

**SonicFlow bug found:** `pt-send-rx` clicks AudioSuite > **Other** > RX Connect, then Send, without choosing Repair [read: repo `Packs/pro-tools-starter/commands/pt-send-rx.json`]. The manual names the Noise Reduction category and a versioned plug-in name. Use the AudioSuite-by-name step, matching `RX * Connect`, and click Repair before Send [inferred].

### 1e. What SoundFlow offers for RX
- "over 300 pre-made commands", "30+ pre-installed iZotope RX decks". Jobs: "Access all iZotope RX menu items", "Instantly recall iZotope RX Module, Module Chain, and Batch Processor presets", "Open, Learn, Render, and Close iZotope RX modules", "Quickly select Edit tools", "Send audio from Pro Tools to iZotope … and send it back", "Export your audio files with custom settings". Needs "An active SoundFlow Cloud Pro subscription", SoundFlow 5.8, "iZotope RX or iZotope RX Advanced" [read: https://soundflow.org/integrations/izotope-rx].
- One template is named "RX Connect: Send to iZotope" in package "iZotope RX" [read: forum -12392].
- Changelog: RX 11 support in 5.6.0 (20 February 2024); `sf.ui.izotope.izotopeExportToProTools` and `sf.ui.proTools.clipConsolidateAndOpenInIzotope` fixed in 6.0.5 (27 November 2025) [read: https://soundflow.org/changelog]. No RX 12 entry appears [read: same].
- Exact SoundFlow command names aren't public beyond these [read: store pages list only community packages].

---

## 2. Ableton Live: Link Tracks and other hard-to-map commands

**soundflow.org's Live page** lists "Customize hard-to-map commands like "Link Tracks"", "Access all Ableton Live menu items", "over 850 ready-to-use commands", public beta, "SoundFlow 5.10.5+ and an active SoundFlow Pro trial or subscription", "Ableton Live 12.1+", "System language set to English" [read: https://soundflow.org/integrations/ableton-live].

**Link Tracks** [read: L12M §6.14.1; also Live 11 manual §6.13.1]:
- "Selected tracks can be linked by using the **Link Tracks** command in the track header's context menu." Also from a Group Track header's context menu.
- Add tracks to an existing link: select them, hold Cmd and choose Link Tracks on a linked track's header.
- Remove: "**Unlink Track(s)** option in the track or Group Track header's context menu."
- No menu bar item and no shortcut: it isn't in the shortcut chapter [read: L12M §42]. Live 11 has it too, so no version rule [read: Live 11 manual].
- Linked tracks share clip moves, selection, "… Time" commands, split, consolidate, fades, arming and take-lane edits [read: L12M §6.14.2].
- SonicFlow needs `ui.rightClick` on the selected track's header with `item: "Link Tracks"` [read: repo `docs/actions.md:121-130`]. The header's accessibility target is unknown. SoundFlow mapped "most of Ableton Live 12's UI to the accessibility tree" in 5.9.0 (23 October 2024) [read: changelog], so Live 12 exposes it [inferred]. Needs a Mac probe.

**Other Live commands with no default key, or new keys, that the Live starter lacks** [read: repo `Packs/ableton-live-starter/commands/` list]:

| Command | Where in Live | Key | Version | Source |
|---|---|---|---|---|
| Undo History | View menu | Cmd+Opt+Z | 12.1+ | [read: L12RN 12.1; L12M §5.4.2] |
| Bounce Track in Place | track title bar / clip context menu | none | 12.2+ (replaces Freeze and Flatten) | [read: L12M §20.1; L12RN 12.2] |
| Bounce Group in Place / to New Track | Group Track context menu | none | 12.2+ | [read: L12M §20.2] |
| Consolidate Time to New Scene | Create menu / selection context menu | none | — | [read: L12M ch. 7, Session View] |
| Slice to New MIDI Track; Convert Harmony / Melody / Drums to New MIDI Track | Create menu / clip context menu (audio clip selected) | none | — | [read: L12M ch. 13] |
| Copy Time | Edit menu | Cmd+Shift+C | 12.4+ ("The shortcut for capturing MIDI has been removed") | [read: L12RN 12.4] |
| Paste Time / Delete Time | Edit menu | Cmd+Shift+V / Cmd+Shift+Delete | 12 | [read: L12M §42] |
| Capture MIDI | Control Bar button | none since 12.4 (was Cmd+Shift+C) | — | [read: L12M §19.10; L12RN 12.4] |
| Chase MIDI Notes; Delay Compensation | Options menu | none | — | [read: L12M ch. 10 (MIDI editing) and §23.3] |
| Edit Info Text | Edit menu | none | — | [read: L12M] |
| Save Live Set As Template… / As Default Set… | File menu | none | — | [read: L12M §5] |

- The repo's "Flatten has no default shortcut, so there is no Flatten command" [read: repo `docs/research/daw-shortcuts.md:41`] is now moot: Flatten became Bounce Track in Place in 12.2 [read: L12RN].
- Whether Capture MIDI is also a menu item isn't stated in the manual [read: L12M]. Click the Control Bar button by its accessibility label, or probe [inferred].
- SonicFlow's `live-menus` probe lists every menu [read: repo `Engine/Probes.swift:120-125`]. It reads no context menus; add one for the track header (build item 8).

---

## 3. Logic Pro: patches and "Recall Track Presets"

**What SoundFlow means.** The Logic page lists "Recall Track Presets and Channel Strip settings" [read: https://soundflow.org/integrations/logic-pro]. A staff reply (8 November 2024) says the "Recall Track Preset" command presets "only work for recalling presets from the "Settings" popup menu on channel strips", not Library patches. A user script loads Library patches through Logic's search field with one mouse click [read: https://forum.soundflow.org/-13874]. The template sits in the package's "Track Functions" folder [read: search summary of the forum]. In SoundFlow's Pro Tools package, "Recall Track Preset on Selected Track" takes `trackPresetPath` such as `["Avid", "Channel Strips", "Bass Amp"]` [read: https://forum.soundflow.org/-14982, 24 April 2025].

**Logic 11 and 12: the Library**
- "click the Library button in the control bar (or double-click the track header) to open the Library. Choose a patch category from the list on the left, then choose a patch from the list on the right. You can quickly move through the patches in the list using the Up and Down Arrow keys." Only patches matching the track type are offered [read: https://support.apple.com/en-us/guide/logicpro/lgcp689ae6e8/11.2/mac/14.4].
- Show/Hide Library is **Y** in 11.0 to 12.x [read: repo `docs/research/round20-keys-inserts-missing-calls.md:85`, from Apple's tables].
- Saving: the Library's Save button stores the current patch as a custom patch in a User Patches folder; Delete removes one [read: search summaries of Apple's 10.x "Save custom patches" and the 11.2 page title].

**Logic 13: the Browser** [read: https://support.apple.com/109503, Logic Pro release notes, 13.0 section; latest listed 13.0.1]
- "Press B to open or close the Browser. Pressing Y now toggles Smart Controls view."
- "Press Command-F to open the Browser with the search field selected".
- "**Press Return to add the selected patch on a new track, or Command-Return to load the selected patch on the selected track.**"
- "Save a track as a patch from the Browser or the track header context menu."
- So in 13, loading a patch by name needs no mouse: Cmd-F, type the name, move to the result, Cmd-Return [inferred: whether the first result is selected after typing, and whether Down is needed, is unknown].

**Compared with the Logic starter** [read: repo `Packs/logic-pro-starter/commands/`]:
- Has: Show Browser (B, 13 only), Smart Controls (B before 13, Y in 13), copy, paste, next and previous channel strip setting.
- Lacks:
  - **Show Library** (Y before 13). B before 13 is Smart Controls, so the Library needs its own command [inferred].
  - **Load patch by name**: 13 by keys as above; 11/12 by Y, then the Library's search field [inferred].
  - **Save track as patch**: in 13 from the track header context menu; in 11/12 the Library's Save button [read: above].
  - **Recall channel strip setting by name**: the inspector channel strip's Setting pop-up, which is what SoundFlow's template drives [read: -13874]. SonicFlow's `ui.popUpFind` can do this if a Mac shows the pop-up's accessibility title [inferred].

---

## 4. SoundFlow news since 15 December 2026 (facts only)

Nothing new was announced by the time this was checked (about 13:30 UTC, 15 December 2026):
- **Changelog**: newest entry is SoundFlow 6.2.4, 7 July 2026 (Nuendo 15; universal binaries for `sfcli`, `sfeucon` and `sfpace` because of Tahoe Intel warnings; lower idle CPU) [read: https://soundflow.org/changelog].
- **News page**: newest item is "SoundFlow 6.0 Released" [read: https://soundflow.org/news]. The home page leads with "SoundFlow 6.1 Released" (Session and Learning Assistants) [read: https://soundflow.org].
- **Forum** (latest list): activity on 15 December is support threads only. Titles include "Copy to Send no longer opens while running a SoundFlow script in Pro Tools 2026.11.x" (opened 10 December) and "SoundFlow actions are slow and laggy…" [read: https://forum.soundflow.org/latest JSON]. So Pro Tools 2026.11 exists [read: same].
- **Prices** unchanged from the site's row: Free; AI $10, Pro $12, Pro AI $20 a month; first 30 days of Cloud Pro free [read: https://soundflow.org/pricing/personal]. SonicFlow's row says "$10 to $20 a month" [read: repo `Site/index.html:94`].

---

## 5. Marketing site: five gaps against soundflow.org

soundflow.org's home page has two release banners, "Create more. Click less.", a "Get 30 days for free" and a "Download now (macOS)" button, "Trusted by the industry" logos, named artist quotes, an eight-card "features at a glance" grid and a link to per-app integration pages [read: https://soundflow.org]. Each integration page has a video, a "Getting Started Guide" link and a Requirements list [read: integration pages].

SonicFlow's live page [read: https://sonicflow.nathanfennel.com/ and repo `Site/index.html`]:

1. **The header's main button says "Changelog" but goes to `#download`**, the hero, not the changelog [read: live HTML `<a class="b p" href="#download">Changelog`; repo `scripts/build-site.mjs:131` uses `#download` on the home page whatever the stage]. **Change:** while pre-release, link it to `changelog.html` on every page; keep `#download` for the released stage.
2. **"Send to RX" is on the hero deck, but there's no RX pack, card or answer**, while SoundFlow names iZotope RX on its home page [read: live HTML line 48; soundflow.org]. **Change:** after build item 1, add "In the iZotope RX starter pack" with a Needs line: RX 11 or 12 Standard or Advanced, because Elements has no editor; English menus; Pro Tools menus by category for Send to RX. Add the FAQ "Does it work with iZotope RX?".
3. **The feed is the only way to hear about the release, and it's at the bottom.** The hero says "Not released yet · will need macOS 14 or later" with no feed link; the bottom card says "There's no mailing list: follow the changelog feed" [read: live HTML]. **Change:** put "Follow the changelog feed" (`changelog.xml`) in the hero status line, next to See what's built.
4. **Proof is prose only.** SoundFlow uses logos and quotes; SonicFlow rightly has none and explains why in an FAQ answer [read: live HTML "Has anyone used it yet?"]. **Change:** add a dated "Checked on every build" strip near the top. Fill it at build time from the checks the worklog already records: 361 tests, 425 pack files linted, 22 pages at 390 px, the phone page in a real browser [read: repo `WORKLOG.md` round 22 Checks]. Link it to the changelog.
5. **The comparison table is long on the home page.** It has 25 rows in the middle of the page [read: repo `Site/index.html` "How the two compare"]; SoundFlow keeps a short features grid. **Change:** show 6 deciding rows (Account, Internet, Price, Stream Deck and phones, Your own macros, Team sharing), and put the rest in a `<details>` "All 25 rows". The layout test should still pass at 390 px [inferred].

---

## 6. Prioritized build list for round 23
Everything below goes in the one free version; nothing is a paid tier.

| # | Item | Size | Testable on Linux? | Files |
|---|---|---|---|---|
| 1 | **iZotope RX starter pack** from §1c–1d. Module open/process pairs; Repair Assistant, Spectral De-noise, Dialogue Isolate, Mouth De-click, Normalize, Fade and Gain by Modules > Render / Open Module Window; Module Chain (C); Batch Processor (Cmd+B); Find Similar (Cmd+F, next, previous); Instant Process (I); Preview (Shift+Space); Send back (Cmd+Return); Discard (Cmd+Delete); Export (Cmd+E); Overwrite Original (Opt+Cmd+S); add marker; trim. Decks for repair and delivery. The pack description says Standard or Advanced. | M | Yes: pack files, lint, deck tests. Titles need a Mac. | `scripts/make-starter-packs.py`, new `Packs/izotope-rx-starter/`, `Site/site.json`, `docs/getting-started-rx.md` |
| 2 | **One pack for RX 10, 11 and 12**: let a command's `app` match a family (for example `com.izotope.RX*`, or an `appAlternates` list); add RX12 to `AppNames` and Connections. | S/M | Yes (Core tests, lint) | `Core` command model and lint, `Engine/AutomationError.swift:150-166`, `App/Studio/ConnectionsScreen.swift:20`, `docs/command-format.md` |
| 3 | **Fix Send to RX** and add **Render RX Connect**: AudioSuite by name (`RX * Connect`, Noise Reduction or iZotope), click Repair, then Send; a second command clicks Render in the RX Connect window. | S | Yes (pack + lint) | `Packs/pro-tools-starter/commands/pt-send-rx.json`, `scripts/make-starter-packs.py` |
| 4 | **Live, menu and key commands**: Undo History (Cmd+Opt+Z, ≥12.1), Consolidate Time to New Scene, Slice and Convert Harmony/Melody/Drums to New MIDI Track (Create menu), Copy Time (≥12.4), Paste Time, Delete Time, Chase MIDI Notes. | S | Yes | `scripts/make-starter-packs.py`, `Packs/ableton-live-starter/` |
| 5 | **Live, context-menu commands**: Link Tracks, Unlink Track(s), Bounce Track in Place (≥12.2) through `ui.rightClick` on the selected track header. | M | Script yes; target needs a Mac | same, plus `Engine/Probes.swift` |
| 6 | **Logic patches**: Show Library (Y, <13); Load patch by name (13: Cmd-F, type, Cmd-Return; <13: Y plus the search field); Save track as patch; Recall channel strip setting by name through the inspector's Setting pop-up (`ui.popUpFind`). | M | Packs yes; behaviour needs a Mac | `scripts/make-starter-packs.py`, `Packs/logic-pro-starter/` |
| 7 | **Site**: header button to the changelog while pre-release; feed link in the hero; "Checked on every build" strip; short comparison with `<details>`; RX card and FAQ after item 1. | S | Yes (`site.test.js`, `layout.test.js`) | `scripts/build-site.mjs:131`, `Site/index.html`, `Site/site.json` |
| 8 | **Mac probes**: `rx-menus` (Modules > Open Module Window / Learn / Render titles, File menu, the Send back button); `live-track-context` (track-header right-click items); `logic-setting-popup`. | S | Probe definitions yes; running needs a Mac | `Engine/Probes.swift` |

---

## 7. Still unverified
- RX 12's bundle ID is from one third-party script; RX 11's (`com.izotope.RX11`) is from a defaults domain, not an `Info.plist`. Whether the Boris FX rebranding in 12.1 changed the app name or ID.
- RX 12's default shortcuts: assumed equal to RX 11's (RX 12 notes are silent).
- RX 11 manual contradictions: Select All (Cmd+A or Shift+Cmd+D), Reselect, Close All (shift+V).
- Exact Modules menu item titles in RX ("Open Module Window > De-click"?), and whether Repair Assistant is in that menu.
- The RX Connect AudioSuite name in Pro Tools ("RX 11 Connect" / "RX 12 Connect") and its category; the Repair/Reference control's accessibility type.
- RX 12 Elements: whether it has the Audio Editor.
- Whether Live 12's track-header context menu is reachable through accessibility, and the header's control target.
- Whether Capture MIDI is in a Live menu as well as the Control Bar.
- Logic 13: whether typing in the Browser search selects the first result, so Cmd-Return loads it with no arrow key.
- Logic 11/12: the Library's search field and Save button accessibility titles; the inspector Setting pop-up's title.
- Apple's guide pages beyond "Choose a patch" (11.2) were rate-limited (HTTP 429); the 13.0 facts come from the release notes only.
