# Round 25: SonicFlow's design compared with SoundFlow's

Checked 15 December 2026. Sources are public pages only: nothing was signed up for or installed. forum.soundflow.org renders client-side, so forum content comes from fetched summaries and quotes may be shortened. SonicFlow was read from the design canvas (artifact `ad18e83d…`, version `1797352809-7619`, 31 boards), `App/` (26 Swift files, only parse-checked on Linux), `Themes/Builtin/*.json` and `WORKLOG.md`. There is no PRD or Screens file in `docs/`; the canvas is the Screens design.

## 1. SoundFlow's design: what users like and dislike

**Liked**
- **Living inside Pro Tools (v6).** Sound On Sound: setup "has been stripped of friction", with no separate install or login screen, and the Learn tab's interactive tutorials "hugely improve onboarding". Decks can float on another screen. https://www.soundonsound.com/reviews/soundflow-6
- **Visual keyboard map.** SOS praises it for avoiding conflicts. Users said it "really helps me visualize the shortcuts". https://forum.soundflow.org/-1024/keyboard-map
- **Decks.** Production Expert: a 5×3 deck with sub-decks reaches "hundreds of functions", and a button "staring me right in the face" helps people find features. https://www.production-expert.com/production-expert-1/soundflow-logic-pro-integration-explored
- **Command search.** Cmd-K (5.0.4) and Ctrl-F12 list apps, decks and surfaces first (5.6.0). View-based search arrived in 6.1.0. https://soundflow.org/changelog
- **Script completion** (Monaco): type `sf.`, F2 shows an action's properties, and a red underline marks errors. https://soundflow.org/docs/how-to/custom-commands/using-code-completion

**Complained about**
- **Navigation.** "Moving through folders" is "the most frustrating and time-consuming aspect" (https://forum.soundflow.org/-14400/favorite-folders-tab-and-ability-to-color-folders-in-soundflow). The editor is "a bit cumbersome to navigate", with "a lot of clicking and scrolling" in one window. Users also ask for several windows, for dark mode, and for a way to see what uses a command (https://forum.soundflow.org/-14785/a-pile-of-feature-requests). Editor tabs only arrived in 6.1.0.
- **Hidden editor shortcuts.** They sit in an undocumented right-click palette (https://forum.soundflow.org/-8862/shortcuts-for-working-with-script-editor-code-in-sf).
- **Trigger conflicts** from default trigger sets clash with Pro Tools keys (https://forum.soundflow.org/-6746). There is also no searchable keyboard map (-1024).
- **Stream Deck text.** Key fonts can't be changed (https://forum.soundflow.org/-4825/fonts-and-sizes), and they shrank in 5.4.3 (https://forum.soundflow.org/-10602).
- **Account and internet** are required. The editor is Mac-only, and the learning curve is steep (SOS). Dark-mode bugs appear in the changelog (6.0.6, 6.0.9).
- **Docs.** Screenshots in the deck and macro guides have empty alt text (https://soundflow.org/docs/decks/designing-decks, https://soundflow.org/docs/macros/create-your-first-macro).

## 2. SonicFlow's design at a glance

- **Tokens** (`App/Design/Design.swift`, Console Amber):
  - Colors: background #141517, surface #22252A, border #33373D, text #F2F3F4, muted #A9AFB6, accent #F2A93B, ok #4FD1B5, error #FF9B8C.
  - Type: IBM Plex Sans and Mono, 28/16/14/13 pt, with 11 pt uppercase mono labels. Buttons are 44 pt tall.
  - Muted text passes AA everywhere (6.4–10.9:1 on surface), and themes are contrast-checked on import (`Themes/Theme.swift:148`).
  - Control borders are only about 1.5:1 against the background, and the surface is 1.19:1 against it. That is below the 3:1 that WCAG 1.4.11 asks of input outlines.
- **Shell** (`App/RootView.swift`): an 11-item sidebar in three groups (Library, Decks, Surfaces, Triggers; Studio: Team, Branding, Sync, Connections; App: Settings, Troubleshooting, Help). Only the Console and Studio shells exist. Minimal and Touch fall through to `default: ConsoleShell()`, so the Setup card that says "Menu bar and a search palette. Nothing else." is not true.
- **Canvas coverage.** It is strong on onboarding, Check my DAW, the macro editor, deck state rules, the surface designer, troubleshooting and mobile. It has **no board** for the main Library list, the Decks grid screen, the Triggers table or the command palette (the palette appears only as a small part of the Compact board). Every board is dark. KeypadTriggers uses #6B7178 on #1B1D20 at 10 px for unlit keys (3.4:1).
- **Keyboard.** Cmd-K palette, Cmd-N/Shift-Cmd-N, Cmd-R, Cmd-S, Shift-Cmd-[ ], panic Ctrl-Opt-Cmd-. and Opt-Cmd-D/I. There is no Cmd-1… for screens and no Cmd-F for search. Library rows use `onTapGesture` inside a `LazyVStack` (`LibraryScreen.swift`), so arrow keys and VoiceOver actions don't reach them.
- **Accessibility code.** `TeamScreen`, `BrandingScreen` and `SyncScreen` have no accessibility modifiers at all. Nothing reads `colorSchemeContrast`, Reduce Motion or Differentiate Without Color. Text size runs 0.85–1.4× (`SettingsScreen.swift:69`).

## 3. Task by task

| Task | SoundFlow | SonicFlow | Rating (SonicFlow vs SoundFlow) |
|---|---|---|---|
| First run, connect a DAW | In Pro Tools 2025.10+, near zero steps. Standalone needs a web account, email check, a download behind login and a second sign-in (about 13 steps, `docs/research/soundflow-comparison.md`) | 4 steps with no account. Permissions explained with deep links. A Downloads-folder warning. Check my DAW dry-runs every command, and phones pair by QR in place (`Onboarding.swift`, canvas Main/Permissions/Setup/CheckMyDAW) | **Better** outside Pro Tools. **Worse** on presence inside the DAW |
| Find and run a command | Cmd-K / Ctrl-F12, with apps, decks and surfaces first | Cmd-K palette ranks the front app's commands first and shows shortcuts and recents. Library search has "In steps and code". But the palette only runs commands (no open, edit, add to deck, decks or settings), and the Library list can't be arrowed through | **Par** |
| Build a macro without code | About 11 clicks (New, Add Action, browse or search, New trigger, RECORD, app scope) | About 9 clicks. "Start from" templates. Menu paths are read from the app's real menus. Unknown `{{var}}` warnings, dry run, step through and a guided tour. But **Add to deck** and **Add keyboard shortcut** are hidden under the **Test** menu (`LibraryScreen.swift` header) | **Better**, with a hierarchy fix needed |
| Edit a script | Monaco: completion, inline red underlines, F2 property hints | `CodeEditor.swift` is a plain `NSTextView`: completion after a dot, a hint line, a Check button and a console. No syntax colour, no line numbers, errors not marked on their line | **Worse** |
| Design a Stream Deck deck | Select a key, then Add Existing Command and a search popup. Size picked from a dropdown. Pin a deck to drag onto it. Key fonts can't be changed | Drag a command onto a key, or drag keys to swap. Icon picker with symbols, emoji and pictures. State rules with a live "Now true", keys from a list, and warnings for smaller devices (canvas DeckStateRules/DeckList/IconPicker) | **Better** |
| Assign triggers | Per command, above the editor. Keyboard map not searchable. Default sets clash with Pro Tools | One table for key, MIDI, OSC, Stream Deck, keypad, phone and events. Learn, a keyboard map with conflict colours, and pack shortcut sets **off** by default. But "Add trigger" pre-fills Ctrl-Opt-1 and the first command, and Where shows bundle IDs (`com.avid.ProTools`) | **Better**, with rough edges |
| Browse and install packs | A large store with tags | Sheet hidden in **New › Browse packs…**, with a raw "Index address" field on top (`PackBrowser.swift`). The permission review before install is good | **Worse** on finding packs, **better** on trust |
| Run error, fix a broken step | Error log; "Get help" posts logs to the forum | The failure card names the step and "Likely causes", with Open the step, Step through, UI inspector, screenshot, Copy report and an update check for every command (`TroubleshootingScreen.swift`) | **Better** |
| Settings | Kept in the cloud | Appearance, Devices, Permissions, Shortcuts, Updates and Privacy tabs. Themes are JSON files and team locks are tagged. But two of the four "Designs" aren't built | **Par** |
| Themes and contrast | Dark only, with dark-mode bugs and requests for dark mode | 6 themes, Light/Dark/Auto, accent and density, and an AA check on text. Weak control borders. Light mode is never shown on the canvas | **Better** |
| Accessibility | Nothing published. Context-menu key navigation improved in 6.0.6. Empty alt text in docs | Text-size slider, 44 pt targets, some VoiceOver labels and a keyboard palette. But gaps in the list, tabs and Studio screens, and no system accessibility settings honoured | **Par** (better on text size, not yet proven with VoiceOver) |

## 4. Build list

Highest value first. Each item makes SonicFlow clearly better rather than copying SoundFlow.

**P1. A Library you can navigate (M).** This answers SoundFlow's top navigation complaint.
- In `App/Library/LibraryScreen.swift` `LibraryList`, replace the `LazyVStack` with `.onTapGesture` by `List(selection: $model.selectedCommandID)`. That gives arrow keys, Return to run, Space to dry-run, and VoiceOver rows for free.
- Add a "Group by" menu (App / Source / None) with collapsible sections.
- Pin three smart sections at the top: **Favorites**, **Recent**, and **Needs attention** (last run failed, flagged by the update check, or in review).
- Add a "Used by" count to each row (data already in `CommandHistory`).
- Add a **Library** board to the canvas.

**P2. A palette that does more than run (M).** In `App/Compact/CompactViews.swift` `PaletteContent`:
- Return runs. Cmd-Return opens the command in the editor, Opt-Return dry-runs, Cmd-D adds it to a deck and Cmd-T adds a trigger.
- Search decks ("Show deck…"), surfaces, sidebar screens and Help articles too, under section headers ("For Pro Tools", "Decks", "Go to").
- Show the keys in a footer. Redraw the palette on the canvas `Compact.dc.html` at full size.

**P3. Triggers belong in the editor header (S).** In `CommandEditor.header` (`LibraryScreen.swift`):
- Under the name, add a row of chips, one per trigger (⌨ Ctrl-Opt-B · Pro Tools, 🎛 MIDI CC 20, ▦ Tracking key 4, 📱 phone), each opening its editor, plus "+ Trigger" with Learn.
- Show conflicts inline on the chip.
- Take Add to deck and Add keyboard shortcut out of the **Test** menu, so it holds only Dry run and Step through.
- Update the canvas `MacroEditor.dc.html`.

**P4. Keyboard-only and VoiceOver pass (M).**
- In `SonicFlowApp.swift`, add a "Go" menu: Cmd-1…Cmd-9 for sidebar screens, Cmd-F for Library search and Cmd-, for Settings.
- In `Design.swift`, give `PBButtonStyle` and `SelectableStyle` a visible 2 pt accent focus ring.
- Make `EditorTabBar` tabs and `CommandRow` real `Button`s with a combined label ("Bounce and file, Pro Tools, 6 steps, last run failed").
- Add labels and header traits to `TeamScreen`, `BrandingScreen` and `SyncScreen`, which have none now.

**P5. Contrast tokens and system settings (S).**
- Add a `controlBorder` token (#6B7178: 3.7:1 on the background, 3.1:1 on surfaces) for `PBTextField`, checkboxes and segmented controls in `Design.swift` and `Themes/Builtin/*.json`, and add it to `Contrast.check` at 3:1.
- In `RootView.swift`, honour `colorSchemeContrast == .increased` (use the high-contrast palette) and Differentiate Without Color (✓/✕ glyphs beside the run-status dots in `CommandRow` and `StepRow`).
- Raise the text-size maximum to 1.75 and add Cmd-+ / Cmd-−.
- On the canvas, raise unlit keypad text to #9AA0A6 (6.4:1) and add one light-mode board.

**P6. A script editor that shows its errors (M/L).** In `App/Library/CodeEditor.swift`:
- Token colours (keywords, strings, numbers, `flow.` calls), using a small tokenizer on `NSTextStorage`.
- Line numbers from an `NSRulerView`.
- Mark the line from Check and lint with an error-coloured underline and a gutter badge.
- Mark the gutter with each step's pass or fail from the last run (`ScriptConsole` already has the data).

Monaco has none of the run-result markers, so this goes beyond par.

**P7. "Fix this step" instead of only "Open the step" (M).** When a target isn't found, the failure card (`TroubleshootingScreen.swift` failure card, canvas `Troubleshooting.dc.html`) lists the closest controls actually in the window: "Create" not found; "Create Track" and "OK" are there. Each comes with **Use this one**, which rewrites the step's target and re-runs from that step. The UI inspector and update check already have the data. SoundFlow sends people to the forum for this.

**P8. Keep the Designs promise (S to remove, M to build).** In `RootView.swift`, either:
- add a `MinimalShell` (no main window at launch; menu bar plus palette; Settings opens as a small window) and a `TouchShell` (decks grid first, 64 pt targets, 1.3× text), or
- remove the Minimal and Touch cards from `Onboarding.swift` (`applyDesignTheme`), Settings, and the canvas `Setup.dc.html` and `Settings.dc.html` until they exist.

**P9. Packs get a place, and the sidebar gets shorter (M).**
- Add "Packs" under Library in `Sidebar` (`RootView.swift`): installed packs with update badges and changelogs, and Browse shown in place rather than as a sheet.
- Move "Index address" into a collapsed "Use another index" field in `PackBrowser.swift`.
- Hide Team, Branding and Sync behind one "Studio" item until a team is joined, so a solo user sees 8 sidebar items, not 11.
- Rename Connections to "Devices".
- Add canvas boards for Packs and the Decks grid.

**P10. Better trigger editor defaults (S).**
- In `TriggersScreen.swift`, "Add trigger" opens in Learn mode ("Press a key, pad or button") with an empty command search, instead of Ctrl-Opt-1 and the first command.
- Where defaults to the command's own app.
- Replace the bundle-ID text field in `AppField` (`MacroEditor.swift`) with an app menu showing app names and icons: running apps plus detected DAWs. Keep the ID under "Advanced".
- Add a search field to the keyboard map sheet ("which key runs Bounce?").

## Sources
- soundflow.org: /docs, /docs/decks/designing-decks, /docs/macros/create-your-first-macro, /docs/how-to/custom-commands/using-code-completion, /docs/glossary, /changelog
- forum.soundflow.org: -14785, -14400, -1024, -8862, -4825, -10602, -6746, -6720
- https://www.soundonsound.com/reviews/soundflow-6
- https://www.production-expert.com/production-expert-1/soundflow-logic-pro-integration-explored
- https://tapeop.com/reviews/gear/149/workflow-platform-for-creatives
- No YouTube, Gearspace or Reddit pages with UI opinions turned up in searches.
