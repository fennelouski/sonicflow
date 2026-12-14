# Changelog

## Unreleased

- Packs can carry surfaces in `surfaces/`. Exporting a pack takes them (`sonicflow-cli pack-export --surface <id>`) with the commands their keys use, and the pack review counts them and warns about a surface key whose command is missing. The Pro Tools starter has a tracking surface for phones.
- Keys can show app state. A pack's `stateWatches` read whether a menu item is ticked, such as Options > Loop Playback, while the app is in front, and keep a state key up to date for state rules. Pro Tools starter 1.8.0 lights **Loop on** while Loop Playback is on and **Click off** while the click is on. **Add app state** in the state rules editor lists the keys, Troubleshooting shows **Key lights** that can't read their menu, and `sonicflow-cli lint` checks watches.
- The app no longer lists or asks for the Microphone permission. It was for voice commands, which aren't built yet.
- Every key on the starter decks has an icon: an SF Symbol, drawn on the Stream Deck and on phones (Pro Tools starter 1.7.1, Logic Pro and Ableton Live starters 1.1.1). `sonicflow-cli lint` checks SF Symbol names in pack decks and suggests the right one for a typo.
- New **Surfaces** screen: design a phone or tablet page with buttons, faders, labels and groups on a grid, for phone or tablet sizes, upright or landscape, blank or from a deck. Phones show it as a tab and scale it to fit. Faders pass `{{surfaceValue}}` and `{{surfaceValue127}}` and keep their position across phones. **Open on a device** shows a QR code that opens the surface. `sonicflow-cli lint` checks surface files.
- Phones: a key's own colour no longer gets green text while it's active; the green outline shows it instead.
- A Wake or device trigger can name a Stream Deck by serial number, to tell two of the same model apart.
- MIDI Learn listens to a CC for a moment longer and picks Endless encoder (with its encoding) or Value when the control's messages make that clear.
- Setup's last screen helps you make your own first command: pick an app and a menu item that opens a window or folder, and it saves and runs a two-step macro you can then edit or give a shortcut. **Put it on a deck** puts it on a free key of the app's deck, or a My commands deck, and shows that deck on your Stream Deck and phones.
- Pro Tools starter 1.7.0: edit modes (Shuffle, Slip, Spot, Grid), edit tools (Smart, Selector, Grabber, Trim, Zoomer, Pencil, Scrubber), track taller and shorter, and next and previous track view, with a Tools deck. Every shortcut is from Avid's Pro Tools Shortcuts guide.
- Phones show keys' SF Symbol and image icons, drawn on the Mac and sent with the deck (only image files inside the library), and outline a key in red for a few seconds after its command fails, as the Stream Deck does. Icons sit above the label.
- Hand-written deck files can leave out `stateRules` and key IDs, and `sonicflow-cli lint` now checks decks: that each reads, and that keys fit the grid and don't share a position.
- Updating a pack shows what changes first: its notes since your version, commands and decks added, changed, renamed and removed, new permissions, and your triggers, deck keys and presets that use a command the update removes. Packs can say what's new in `changes` in pack.json; indexes carry it, Browse packs shows it next to Update, and so does the website. `sonicflow-cli pack-diff` prints the comparison.
- MIDI triggers have modes: Press, Release (for hold-to-talk), Value (faders and knobs pass `{{midiValue}}`) and Endless encoder (three common encodings, `{{dialSteps}}`/`{{dialDelta}}` like a dial, an optional command for turning left). Fast fader moves and encoder turns are combined instead of dropped.
- New trigger, **Wake or device**: run a command when this Mac wakes, or when a Stream Deck, MIDI device or phone connects or disconnects, optionally only one whose name matches. The command gets `{{triggerDevice}}`.
- Packs can have tags (`"tags": ["mixing", "post"]` in pack.json). Pack indexes carry them, Browse packs shows them as filters and search matches them, and lint checks them. The starter packs are tagged.
- `sonicflow-cli lint` checks script commands' calls against the script API: a misspelt method (with a suggestion), an `action("…")` name that isn't an action, and `input.x` that's a near miss of one of the command's inputs. **Check** in the script editor does the same after the syntax check.
- Check my DAW reminds you to turn on Pro Tools' tool tips, and warns when "Displays have separate Spaces" is on with more than one display. Known issues covers both, automatic date and time, and Stream Deck power, hubs and KVMs.
- Website: a three-step "how it works" strip; a DAW settings FAQ; plainer claims ("button decks", "keys, pads and events", shortcuts and MIDI staying on each Mac); and the comparison adds a Triggers row where SoundFlow is ahead, SoundFlow's paid store and Pro-only tablet app, and that SonicFlow's packs are free from any index.
- A Choose step (or `choose(…, { onStreamDeck: true })` in a script) can show its choices on a Stream Deck's keys, with page keys and Cancel, and asks on screen when no Stream Deck is connected.
- Show deck also switches connected phones and tablets, every one or the one you name.
- Right-click a macro step and choose Copy as script to get the script line that does the same thing.
- Pro Tools starter 1.6.0: Bypass insert (1 to 10 on the selected track, with a preset for each), Go to memory location (presets for 1 to 9, or any number), and Invert clip polarity through AudioSuite.
- The script editor suggests what can come next as you type, from the script API's type definitions: after `keys.`, `app("…").`, `.window("…").`, a control or `input.`, or with Esc. The signature and description of what you're typing show under the script.
- Website: an overnight-jobs card, macro-to-script on the scripting card, and the comparison lists the SoundFlow pages it was checked against and when.
- The script editor has an Insert menu of common lines (and a line that clicks the control under the pointer), and a console showing each step of the last run, what `log()` wrote and the error, with Stop while it runs.
- Pro Tools starter 1.5.0: Clip gain up and down (also a Stream Deck + dial, in place of Undo, which is still a key), and Reverse clip and Normalize clip through AudioSuite.
- Website: the phone section shows a real screenshot of the phone page (the Pro Tools pack's Mixing deck), taken by the end-to-end test, in place of a drawing.
- SoundFlow scripts: `trackScrollToView()` works, through Track > Scroll to Track.
- A macro's Test menu can make a script copy: a new command that runs the same steps as a script, with readable lines for common steps and every setting kept on the rest. `sonicflow-cli to-script <command ID>` prints it.
- Pause keyboard shortcuts with Ctrl-Option-Cmd-P or Run > Pause Keyboard Shortcuts, to type in your DAW without them firing. MIDI, OSC and Stream Deck keep working.
- The Triggers screen has a keyboard map: your shortcuts on a Mac keyboard by modifier keys, for every app or one, marking real clashes, keys an app's shortcut takes over, and keys from pack shortcut sets.
- A Show deck step (and `showDeck()` in scripts) puts a deck on every Stream Deck or on one you name, so one key can open your mixing deck on the second Stream Deck.
- You can add your own presets to pack and team commands. They're kept apart from the pack, so updates don't remove them, and they show up in search, pickers and deck keys like any other preset.
- Pro Tools starter 1.4.0: Insert EQ3 and Insert Dyn3 compressor put the plug-in on the first free insert (A to E) of the selected track, trying the mono version and then the stereo one. A fixes.json spells the plug-in menus "plug-in" for Pro Tools before 2024.10. Pop-up paths now work on plain buttons that open a menu, like Pro Tools' insert selectors. Route to bus, Add send and Alt versions now say to duplicate them to change their lists.
- Website: the hero shows the Pro Tools pack's real Mixing deck with a caption, with a second button to check a SoundFlow script; Packs is in the header; a Pro Tools pack strip lists what's in it; the comparison adds presets and touch-surface rows; the closing section points to what works now.
- Fixed: a sub-deck on a Stream Deck had no way back. Sub-decks now show a Back key on the first free key (or one you labelled Back), and the deck editor shows where it goes.
- Fixed: key icons (SF Symbols, emoji and images) now show on Stream Deck keys, above the label. Images stored in the library show in the deck editor too.
- Help and the website have a Compatibility page made from the packs: each pack's app, version, command count and renamed labels, and that none has been tried on a real Mac yet. `sonicflow-cli compatibility` prints it, and CI checks it's current.
- Copy report on a run copies it as Markdown for a bug report or forum post: versions, each step with its result and time, and the failure. The command's steps are added only if you choose. `sonicflow-cli report` prints the last failed run.
- A command's Test menu can add it to a deck's first free key, or give it a keyboard shortcut (in its app or everywhere), with a warning when the keys are already used. Its shortcuts show under its name and in the palette.
- Setup's last step can check your DAW: whether it's open and which version, whether its menus are in English, and a dry run of its commands that lists what was found, what couldn't be fully checked and what's missing. Nothing is clicked.
- The UI inspector opens from Run > UI Inspector (Option-Cmd-I), the menu bar, Library > New and a failed run. It lists the controls around the one under the pointer, pauses while you hold Option or point at SonicFlow, and copies a step or a script line. Pick on screen and the inspector scope a control in a Pro Tools track header to that track and save the Edit and Mix windows as `Edit: *` and `Mix: *`.
- Troubleshooting's Open the step opens the command with the failed step selected.
- Failures show where you're looking: after a command fails, the floating indicator stays up for 8 seconds over your DAW with Run again and Show log, and the command's deck keys turn red for that time. Dry runs and stops don't count.
- Help: a Requirements and known issues article covers macOS and DAW needs, each permission, and fixes for a stale Accessibility permission after a rebuild, a Stream Deck held by Elgato's app, and renamed menu items. Troubleshooting links to it. The website lists it in the docs.
- Stream Deck setup: SonicFlow notices when Elgato's Stream Deck app is open and offers to quit it. Each Stream Deck can be named, flashed to identify it, given its own brightness and a deck to start on; these are kept for this Mac. Before, brightness reset at each launch and applied to every device at once.
- Website: a Script check page lists which lines of a pasted SoundFlow script won't run yet, using the same rules as the app's import. It runs in the browser.
- New Wait > No dialogs step waits until the app has no dialog, modal window or sheet open. SoundFlow scripts' `waitForNoModals` and `trackDeselectAll` now run. Not yet tried in Pro Tools.
- A deck can be its app's default, shown when the app comes forward. The starter packs mark their first deck (Tracking, or Arrange in Live).
- Packs can suggest keyboard shortcuts, off until you turn the set on under Triggers. The Pro Tools starter's set maps 1 to 0 to Open insert 1 to 10 in the Edit window. Lint checks pack shortcuts.
- Decks can follow the focused window as well as the app, such as one deck for Pro Tools' Edit window and another for its Mix window.
- Decks: drag a command from the list beside the grid onto a key. The key takes the command's name and lights while it runs.
- Pro Tools starter 1.2.0: Open insert 1 to 10 opens a plug-in on the selected track, like SoundFlow's default 1–0 keys, with an Inserts deck. Pack commands can be scripts.
- Pro Tools track helpers in SoundFlow scripts: `visibleTrackNames`, `selectedTrackNames`, `selectedTrack`, `trackGetByName`, `trackSelectByName`, `trackSetMuteByName`, `trackSetSoloByName`, and on a track `trackSelect`, `muteButton`, `soloButton`, `isMuted` and `isSoloed`. Not yet tried in Pro Tools.
- Targets can say `within`: only look inside a control whose label matches, such as one track's header. In SoundFlow scripts, a control's own collections now search inside it; looking inside a control found without a title stops with advice instead of searching the whole window, and the import lists those lines.
- `ui.click` can click with the pointer while holding keys (`modifiers`), and at a point measured from the control's top-left corner. `mouseClickElement` in SoundFlow scripts uses this.
- The product is now called SonicFlow.
- SoundFlow scripts are built to run unchanged (not yet tried on a Mac): common `sf.ui`, `sf.keyboard`, `sf.wait`, `sf.interaction`, `sf.system` and `sf.file` calls become steps. Paste a script into Library > New, open its .js file, or run `sonicflow-cli import-soundflow`; the import lists lines that won't run yet. In SonicFlow's own scripts, `confirm()` now answers right away and `log("…")` can be called directly.
- Pack indexes: Library > New > Browse packs reads an `index.json` from any HTTPS address, downloads the pack you pick, checks its SHA-256 and shows the pack review. `sonicflow-cli pack-index` writes an index for a folder of packs; `packs` and `pack-get` search and install from one. The website publishes an index of the starter packs.
- Fixed: adding a setting no longer resets saved preferences.
- Pro Tools starter 1.1.0: Loop on and Click off set the state instead of toggling it; New vocal track names the track in the New Tracks dialog; Print stems bounces each stem bus and waits for each bounce; Alt versions asks you to set up each version, then bounces and names it; Route to bus and Add send pick from the bus submenu; Stop all is now Play or stop, and Color tracks is now Color palette, which is what they do.
- Dry runs take a check that only works on a Mac, such as whether a menu item is ticked, as true instead of failing.
- Setup asks which DAW you use before the design, installs only the starter packs for the DAWs you pick, offers to bring your SoundFlow scripts across, and makes your name optional. It warns before you continue without Accessibility, and tells you to quit Elgato's app if a Stream Deck isn't found.
- Fixed: choosing to import AppleScripts during setup now opens the import when the library appears.
- The SoundFlow import lists `sf.soundflow.runCommand` lines, whose SoundFlow command IDs need changing. The migration guide covers Convert to Script, templates and presets, and what doesn't come across.
- Fixed: a dry run no longer fails steps inside a dialog that an earlier, previewed step would have opened. They show "Not checked", and the update check no longer reports them as broken.
- Pop-up menus can take a submenu path, such as `["plug-in", "EQ", "EQ3 7-Band (mono)"]`, and label fixes apply to each name. New `ui.list` action lists every matching control; SoundFlow scripts' `allItems` and `popupMenuSelect` with submenus now work.
- Logic Pro and Ableton Live 12 starter packs. Picking a DAW during setup picks its pack.
- Renamed labels: a pack's `fixes.json` swaps menu items, control labels and window titles that an app renamed in a given version range, and the run log notes each swap. `sonicflow-cli lint` checks these files, and pack review lists them.
- Stream Deck + dials and touch strip: each dial on a deck runs a command for turning left, right, pressing or tapping, and the strip shows their labels. The Pro Tools starter pack has a Stream Deck + deck.
- `{{name ?? fallback}}` in step settings.
- Fixed: two saves of a command in the same millisecond could keep the older one as the newest history version.
- Presets: one command with saved answers, each usable on its own deck key, trigger, OSC address or `flow.runCommand` step as `commandID#preset`.
- Event triggers: run a command when an app opens, quits or comes forward, when a window opens or closes, when a file lands in a folder, or at a set time.

## 0.1.0

The first version, with the V1 feature set:

- Macros and JavaScript scripts, with dry run, step through and a step-by-step run log that says why a run stopped.
- Control of any Mac app through menus, buttons, keys, mouse, windows and AppleScript, plus files, shell, MIDI and OSC.
- Decks for Stream Deck, the menu bar, a floating strip and paired phones and tablets.
- Triggers from the keyboard, MIDI, OSC, Stream Deck and phones, scoped to an app or window.
- Team libraries over a shared folder or git, with roles, reviews, conflicts and brand kits.
- Themes, four designs, packs with permission review, AppleScript import and a command-line tool.
