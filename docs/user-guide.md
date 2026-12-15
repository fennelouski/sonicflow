# User guide

SonicFlow runs commands in your DAW and every other Mac app. A command is a list of steps, such as "choose Track > New…, wait for the New Tracks window, set the format to Mono, click Create". You run a command from a deck button, a keyboard shortcut, a MIDI pad, the command palette, the menu bar or a paired phone.

New here? Start with the page for your DAW: [Pro Tools](getting-started-pro-tools.md), [Logic Pro](getting-started-logic.md) or [Ableton Live](getting-started-live.md). Each says which settings the starter pack expects and which commands to try first.

## The library

Commands and decks live in a library folder: `~/Library/Application Support/SonicFlow`. It has three layers:

- **Personal**: yours. Anything you make goes here first.
- **Team**: shared with a studio through a shared folder or a git repository. See Team and Sync below.
- **Packs**: installed from a pack file. Read-only; duplicate a command to change it. SonicFlow comes with starter packs for Pro Tools, Logic Pro and Ableton Live, plus studio utilities.

When a personal command has the same ID as a team command, yours wins on your Mac. The library list marks it "Overrides team".

Commands you open stay open as **tabs** above the editor, up to eight, and come back next time you open SonicFlow. A tab with unsaved changes has a dot; switching to another tab and back keeps them, and closing it asks first. Shift-Cmd-] and Shift-Cmd-[ move between tabs; right-click a tab for **Close other tabs**.

Search finds commands by name, tag and app. Tick **In steps and code** to look inside them instead: menu paths, control names, keys, file paths and script lines, with where each match is. It's the quickest way to find every command that chooses File > Bounce Mix… after a DAW update renames it. `sonicflow-cli grep "Bounce Mix"` does the same in Terminal. A command's settings list what uses it: decks, surfaces, triggers and other commands.

Every file is plain JSON (or JavaScript for scripts), so you can read, diff and keep it in version control. See the command format.

## Getting started

Setup pairs a phone without leaving it: **Pair one** shows the QR code right there, and the phone's name appears once it joins. Its last screen offers to **Show** your DAW's main deck on the Stream Deck or phone you connected, picking one the Stream Deck's size if there is one. Afterwards, **Get started** on the Help screen lists six first steps (run a command, check your DAW, connect a device, make a command, give it a shortcut, design a surface) and ticks each as you do it. **Hide** puts it away. **Run setup again**, under Something not working? on the Help screen, goes back through setup; nothing you made is removed. Checking your DAW in setup links its getting-started page, which opens over setup.

## Making a macro

Setup's last screen makes one with you: pick an app (Finder, or your DAW if a starter pack covers it) and a menu item that opens a window or folder (with your DAW open, only items its menu bar really has; Ableton Live is offered only then), and **Save and run** saves a two-step macro (bring the app forward, choose the item) to your library and runs it. **Put it on a deck** then puts it on a free key of the app's deck (or a My commands deck) and shows that deck on your Stream Deck and phones, so you can press it there. Open it in the Library to add steps.

1. Press **New command** in the Library, or Cmd-N. **New > Start from** gives you a starting point instead of a blank list, filled in with your DAW: choose a menu item, press a shortcut, ask for a name and type it, fill in a window and press a button, turn a menu setting on or off and light the key, or rename every file in a folder. Each step's note says what to change.
2. Add steps with **Add step**. Each step is one action: click a menu item, click a button, type text, wait for a window, run a shell command and so on. The action reference lists them all.
3. To point a step at a button or field, use **Pick on screen**: you get three seconds to hover over the control, and SonicFlow records its role, label and position. Labels are tried first, so the step keeps working when a window moves. A control inside a Pro Tools track header is scoped to that track (`Lead Vox - * Track`), and the Edit and Mix windows become `Edit: *` and `Mix: *`, so the step works in any session.
4. Press **Dry run** to check every step can find what it needs without clicking anything, then **Run**. Because nothing is clicked, a dialog that a step would open never opens, so steps inside it show **Not checked** instead of failing.

The **UI inspector** (Run > UI Inspector, Option-Cmd-I, or the menu bar) shows what's under the pointer as you move it: role, label, window, the controls it sits inside, and how a step would find it. Hold Option to keep what it shows while you move to **Copy as step** or **Copy as script**; it also pauses over SonicFlow's own windows.

To put a command on a deck or a key without leaving it, use the **Test** menu: **Add to deck** puts it on the deck's first free key, and **Add keyboard shortcut…** records keys for it, in its app or everywhere, and warns if they're already used. Its shortcuts show under its name and in the palette.

Steps can retry, be optional, save their result with **Save as** for later steps (`{{name}}`), and nest inside **If**, **Repeat** and **For each** steps. A step can also say what to tell you if it fails (**If this fails, say**), such as "Select a track first".

A `{{name}}` that nothing sets (no input, Save as, Set variable, For each, trigger or this Mac's variables) shows a warning above the steps, with "Did you mean" when it's close to one that is set, so a typo doesn't type an empty name into your DAW. Add `?? fallback` to use a value when it isn't set: `{{take ?? 1}}`. `sonicflow-cli lint` checks the same.

For numbers, add a **Calculate** step and **Save as** a name: `tempo + 1`, `round(level * 100)` or `clamp(bar + 4, 1, 999)`. It takes + - * / %, brackets, min, max, round, floor, ceil, abs and clamp, and names of earlier variables, with or without braces. A name that isn't set stops the step and says so; `{{tempo ?? 120}}` uses 120 instead. **Pad to digits** gives a whole number with zeros in front, such as `07`, for names like Take 07; inside Repeat or For each, `iteration` counts 1, 2, 3. **Next number** adds one to the last number in a name and keeps its zeros: Mix v12 becomes Mix v13, Take 07 becomes Take 08, and a name with no number gets 2. Each starter pack has **Save as next version**, which uses it on the name the Save As window suggests. **Read button state** puts a state key, such as one a pack's OSC feedback sets, into a variable first.

**Inputs** ask for values when the command runs, such as a track name. Presets save a set of input values under a name, like "Backing vocal".

New to the editor? **Help > Editor Tour** walks through a first macro: it points at Add step, the inspector, the step list, the Test menu and Save, and waits while you add a step and do a dry run. On a script it walks through the code editor, Insert, Check, a dry run, the console and the Script API reference instead. It's offered once on a new macro and a new script.

### Presets

One command can have several saved sets of answers. On the command's **Inputs** tab, add a preset, name it ("Backing vocal") and fill in the values it should use; leave a value empty to ask each time. Presets show up in search, the palette and every command picker, so each can have its own deck key or trigger.

**Pin** a preset (the pin on its card) to show it first in search and the palette, and under Pinned presets in the menu bar. Pins are kept in `personal/pinned-presets.json`, so you can pin presets on pack and team commands too.

Pack and team commands can't be changed, but you can still add your own presets to them. Their **Inputs** tab shows the command's presets, then **My presets**: add yours and click **Save my presets**. They're kept in `personal/my-presets.json`, so a pack update or team sync leaves them alone, and they aren't shared with anyone. If a pack later adds a preset with the same name or ID, the pack's wins.

## Step through

**Step through** runs a command one step at a time. Before each step you choose Run, Skip or Stop. Use it to find which step fails, or to watch a new command the first time.

**Run from here** starts at the step you right-click and skips the ones above it, so you can try a fix to step 5 without redoing steps 1 to 4. The skipped steps show as skipped in the run log. Anything they would have saved, such as a name you're asked for, isn't set, so start higher up if a later step needs it. From Terminal: `sonicflow-cli run <command> --from 5`.

## When a command fails

The run log keeps every run. A failed run says where it stopped and why, in plain words: "Stopped at step 4 of 6. It was looking for the Create button in the New Tracks window and didn't find it after 3 seconds." It lists likely causes and, if Screen Recording is allowed, keeps a screenshot.

You don't need SonicFlow in front to see a failure. For 8 seconds after a command fails, the floating indicator over your DAW says what went wrong, with **Run again** and **Show log**, and the command's keys on your Stream Deck and phone turn red.

The **Troubleshooting** screen also has health checks for permissions, hardware, the phone server and sync, and an **update check** that dry-runs every command after you update your DAW. When an update renames a menu item or button, a pack can carry the new name in its `fixes.json`, and SonicFlow uses whichever name fits the version you have. The run log says when it did. See [Making packs](packs.md#renamed-labels).

To ask for help with a run, use **Copy report** on it in the run log. It copies the run as text, with versions, each step's result and the failure, ready to paste. The command's own steps are added only if you pick **Copy report with the command's steps**, since they can hold file paths and names. `sonicflow-cli report` prints the last failed run the same way.

The **panic key** (Ctrl-Opt-Cmd-period by default) stops everything and releases any held keys and mouse buttons.

## Scripts

When a macro isn't enough, make a script: **New script**, or Cmd-Shift-N. Scripts are JavaScript with the same actions as macros. See the script API.

To start from something that already runs, choose **New > Start from > Scripts**: a first script that chooses a menu item, ask then type the answer, choose then run a command, open a window and press its button, keep a list for a deck's keys, count up and show it on a key, or rename every file in a folder. Each is short, says in comments what to change, and is set for your first DAW.

## Decks

A deck is a grid of buttons for a Stream Deck, the menu bar, the floating strip or a phone. Make one on the **Decks** screen: choose a size that matches your hardware, then drag commands from the list beside the grid onto keys. Click a key to change its label, command, icon and color; drag one key onto another to swap them. The square beside the icon field opens the **icon picker**: symbols by group or by name, emoji, or a picture pasted from the clipboard, taken from an app's icon, or chosen from a file. Pictures are made 144 pixels square and saved in `personal/icons`, up to 512 KB. An icon can be an SF Symbol (`sf:mic.fill`), an emoji, or a PNG, JPEG or GIF in the library folder; phones and tablets show them too, but only images inside the library, so a deck can't show a phone any other file on the Mac. A key can open a sub-deck instead of running a command. On a Stream Deck, a sub-deck shows a **Back** key on its first free key, or on a key you label Back yourself; if every key is used, the last one becomes Back. Each DAW starter has an **All commands** deck: a key for each kind of command opens pages that hold every command in the pack, with More to the next page and Back to All commands. Sub-decks aren't phone tabs; the phone shows Back beside the deck's name.

**State rules** change a key's look while something is true, such as red while record is armed. A running command sets `command.<id>.running`; scripts set any key with `state.set(key, value)`. Packs can also keep app state up to date while the app is in front, read from ticked menu items: the Pro Tools starter sets `protools.loop` and `protools.click`, so **Loop on** reads "Loop is on" when Loop Playback is on. **Add app state** in the key's state rules lists the keys your packs keep.

**Keys from a list.** A deck's free keys can come from a list in live state, such as track or marker names: **Fill from a list…** above the grid names the state key that holds the list and the command each key runs. Every Stream Deck and phone then shows a key per item, and pressing one runs the command with `{{item}}`, `{{itemTitle}}`, `{{itemIndex}}` (its place in the list, from 1) and `{{itemIndex0}}` (from 0), plus an object's own fields; choose which of the command's inputs the item's name or place goes to. Your own keys stay where they are. When there are more items than free keys, the last free key is **More**, which pages on and wraps round. Fill the list from a script (`state.set("markers", ["Verse", "Chorus"])`), a State set step, or an app's OSC replies. To light the key for the item that's selected now, name the state key that holds it and whether it holds the name or the place (from 1, or from 0 as AbletonOSC counts). The Ableton Live over OSC pack's **Tracks** deck lists Live's tracks by name, selects the one you press, and lights the selected one.

Give a deck an app and it shows up on your Stream Deck, and on paired phones showing a deck, when that app comes to the front. A phone on a designed surface, or on Search or Mixer, stays where it is. Add a window name, such as `Mix: *`, and it shows only while that window is focused: one Pro Tools deck for the Edit window and another for the Mix window. Switching to the app shows its deck with no window name until a named window is focused; dialogs don't change the deck. If an app has several decks with no window name, tick **App's default deck** on the one to show; the starter packs mark their first deck.

**Setting up a Stream Deck.** Only one app can use a Stream Deck at a time. If Elgato's Stream Deck app is open, SonicFlow says so on **Connections**, **Settings** and during setup, with a button that quits it; remove it under System Settings > General > Login Items so it doesn't open again at login. Each connected Stream Deck gets a name field, a brightness slider and **Identify**, which flashes it so you can tell two apart. On **Connections**, **Starts on** picks the deck it shows when it connects. SonicFlow keeps these for this Mac, by the device's serial number. To change decks from a command, add a **Show deck** step (under System): pick the deck and, if you like, which Stream Deck or phone shows it (by the name on Connections); otherwise every connected one does. It doesn't change the deck a Stream Deck starts on. A **Choose** step can ask on the Stream Deck instead of on screen: tick **Ask on the Stream Deck** and its choices fill the keys, with « and » to turn pages and Cancel on the last key. In a script, `await choose("Which mix", ["Main", "TV"], { onStreamDeck: true })`. With no Stream Deck connected, it asks on screen. A Choose step can also offer a list from live state instead of fixed options: put its key, such as `protools.markers`, in **Choose from state**, and the step saves the chosen item, so later steps use `{{choice.number}}` or `{{choice.itemTitle}}`.

On a Stream Deck +, a 2×4 deck also has four dials. Click a dial under the grid to give it a label for the touch strip and a command for turning left, turning right, pressing and tapping the strip. Turning passes `{{dialSteps}}`, how many clicks the knob moved, so a command can repeat with `"times": "{{dialSteps ?? 1}}"`. The Pro Tools starter pack has a Stream Deck + deck with zoom, nudge, clip gain and clip-edge dials.

## Triggers

Triggers connect inputs to commands: keyboard shortcuts, MIDI notes and CCs, OSC addresses, Stream Deck keys, X-keys keys and pedals, and phone buttons. Press **Learn** and touch the key or pad. Packs can suggest shortcuts too: the Pro Tools starter pack's set makes 1 to 0 open inserts 1 to 10 on the selected track in the Edit window. Turn a set on under **Shortcuts from packs**. **Keyboard map** on the Triggers screen draws your shortcuts on a Mac keyboard, one set of modifier keys at a time, for every app or just one; a key with two shortcuts in the same place is outlined in red, since only one can run; a dashed outline means an app's or window's shortcut takes over from a wider one there; keys from a pack's shortcut set say "pack". Hover over a key to see each shortcut and where it works, and click it to open its trigger.

**MIDI pads, faders and encoders.** A MIDI trigger runs on **Press** by default. **Release** runs on a note-off or a CC back to zero; put a Press trigger and a Release trigger on the same pad for hold-to-talk. **Value** runs as a fader or knob moves, at most 20 times a second, with the latest position as `{{midiValue}}` (0 to 127) and `{{midiValue01}}` (0 to 1). **Endless encoder** reads a knob that turns forever: turns pass `{{dialSteps}}` and `{{dialDelta}}` like a Stream Deck dial, quick turns are added up rather than dropped, and you can give turning left its own command. Encoders send turns in one of three ways (1/127, 65/63 or 1/65; manuals call them relative 1, 2 or 3); if turning right counts as left, pick another. When you **Learn** a CC, keep moving the control for a moment: if it sends small repeated steps SonicFlow sets Endless encoder and its encoding, and if it sweeps through many values it sets Value. Every MIDI trigger also gets `{{midiValue}}`, the note's velocity or the CC's value.

**X-keys keypads and foot pedals.** P.I. Engineering's X-keys XK-24, XK-60 and XK-80 keypads and the X-keys foot pedal work as triggers: press **Learn** and press the key or pedal. Keys are named by column and row, such as column 2, row 1, and pedals as left, middle and right. A trigger learned on one keypad answers that model only; one keypad's key can also run a different command in each app, like any trigger. SonicFlow reads the keypad directly, so there's nothing else to install, but keypads set to X-keys' Hardware Mode (they type their own stored keys) send it nothing: SonicFlow says so when one connects, and X-keys' own software switches it back. Keys with a trigger light in their first backlight colour (blue on most keypads), so the lit keys show what the keypad does; while a key's command runs its second colour (red) flashes, and it stays red for a few seconds if the command fails. A key whose command's deck key is lit by its state, such as Loop on while Loop Playback is ticked, shows both colours. Connected keypads are listed under Connections > Hardware, and **A device connects** triggers can name one, such as `*XK-24`, to show a deck or open a layout when it's plugged in. Written from P.I. Engineering's documentation and not yet tried on a keypad.

**Pausing shortcuts.** Press Ctrl-Option-Cmd-P (or choose Run > Pause Keyboard Shortcuts) when you need to type in your DAW, such as a track name, without your shortcuts firing. The menu bar icon changes and its menu says they're paused; press the same keys to turn them back on. MIDI, OSC and Stream Deck keep working, and so do the panic and palette keys. Change the key in Settings > Shortcuts. Quitting SonicFlow turns them back on. A trigger can work everywhere, in one app, or in windows whose title matches a pattern like `Mix: *`. The most specific one wins.

Triggers can also wait for something to happen instead of a key press:

- **An app or window.** Run a command when an app opens, quits or comes forward, or when it opens or closes a window whose title matches, such as `Bounce*`. Window events need Accessibility permission.
- **Wake or device.** Run a command when this Mac wakes from sleep, or when a Stream Deck, MIDI device or paired phone or tablet connects or disconnects, such as to put a deck back on the Stream Deck you just plugged in. Narrow it to a name such as `Stream Deck XL*` or `nanoKONTROL*`; Stream Decks go by model name or serial number (to tell two of one model apart; the command also gets `{{triggerDeviceSerial}}`), MIDI devices by the name macOS gives them, phones by the name they were paired with. The command gets the name as `{{triggerDevice}}` and the kind as `{{triggerDeviceKind}}` (`streamDeck`, `midi` or `phone`). Devices already connected when SonicFlow opens don't count as connecting.
- **A new file.** Run a command when a file matching a pattern such as `*.wav` lands in a folder and stops growing, so a finished bounce can be renamed, zipped or uploaded. The command gets the file's path as `{{triggerFile}}`.
- **A time.** Type `every day 02:00`, `weekdays 9:30`, `mon,thu 21:00` or `2026-12-24 03:00`. Schedules run while SonicFlow is open. A time missed by more than 15 minutes, say while the Mac slept, is skipped and you're told, so an overnight bounce never starts at lunchtime.

App and window events also hand the command `{{triggerApp}}` and `{{triggerWindow}}`. Every event trigger that matches runs; scopes don't apply to them.

Triggers stay on each Mac, because hardware differs by room. The screen warns when a shortcut is already used by macOS or by your DAW.

## Phones and tablets

On **Connections**, press **Pair**. Scan the QR code with the phone's camera, or open the address shown on the same Wi-Fi and enter the code. The phone shows your decks, a search box and transport buttons. Pairing is per device and can be revoked at any time. The connection is encrypted with this Mac's own certificate; the browser warns about it the first time, and the Connections screen shows its fingerprint so you can check.

### Designing a surface

**Surfaces** lays out a page of your own for a phone or tablet. Choose a screen size (phone or tablet, upright or on its side), then add **Buttons**, **Faders**, **Labels** and **Groups**, or drag a command from the list onto the canvas to make a button for it. Drag an item to move it and its corner to resize it; everything snaps to an 8-point grid, arrow keys nudge, and moving a group moves what's inside it. Start blank, or **From a deck** to get its keys as buttons in the same grid.

An **XY pad** sets two values with one finger, for pan and width or a filter's cutoff and resonance: its command gets `{{surfaceX}}` and `{{surfaceY}}` (0 to 1, Y from the bottom) and `{{surfaceX127}}` and `{{surfaceY127}}`, about 15 times a second while the point moves, and every phone shows the same point. A **text field** is a box to type in and a Go key: Go runs its command with what was typed as `{{surfaceText}}`, such as a bar number for Go to bar or a marker name, and keeps the last text in `surface.<surface>.<item>` for a label to show. **Keyboard** picks letters, numbers or timecode (digits, with the colons put in for you). **Images** show a picture from your library (such as `personal/icons/booth.png`) or an SF Symbol (`sf:mic`), behind buttons and faders, for a logo or a diagram of the room; give one a label and screen readers say it. Buttons work like deck keys, state rules included, or can show a deck or another surface on the phone (**When pressed**). A fader runs its command as it moves, about 15 times a second, with `{{surfaceValue}}` (0 to 1) and `{{surfaceValue127}}` (0 to 127); the Mac remembers where it was left, so every phone shows the same position. **Value reads as** sets what's shown under a fader: percent, 0 to 127, decibels (0 dB at three quarters, +6 dB at the top, as on most mixers) or pan (L100 to C to R100). Only the reading changes; the command gets the same values. **Moves from where it is** stops a touch from making the fader jump to your finger: the fader stays put and then moves by as much as your finger does, which suits levels another phone or a script may have moved. **When let go, runs** runs a second command once when your finger lifts, after the last move: with the final `{{surfaceValue}}`, or for a spring-back fader with `{{surfaceDelta}}` for how far the whole drag went. **Value key** names the state key that holds a fader's position (otherwise `surface.<surface>.<item>`): set it from a script or a State set step, such as `mix.vocal` to `0.75`, and the fader moves on every phone. **Springs back to the middle** makes a fader relative, for nudging and jog: it rests in the middle, returns there when you let go, and its command gets how far it moved since it last ran, `{{surfaceDelta}}` (-1 to 1) and `{{surfaceDelta127}}` (whole 1/127 steps; a tiny move can be 0, and its part of a step carries over to the next run, so a slow drag adds up to the same steps as a quick one), plus `{{surfaceSteps}}`, whole steps where the whole fader is worth **Steps across the whole fader** (24 unless you change it), for a command that presses a key once per step. Moves that arrive close together, or while the command is still running, are added up for the next run, so none are lost and a slow command never falls behind. A button's or label's text can show a state key's value: `Tempo {{protools.tempo}}`, or `{{protools.tempo ?? –}}` with a fallback while the key isn't set. On and off show as on and off. Labels take state rules too, to change colour or text. Under the canvas the designer lists anything that needs fixing: a button with no command or a missing one, an item smaller than 44 points (too small for a finger), items that overlap or run off the screen. `sonicflow-cli lint` checks surface files the same way.

A **List** shows a row for each item of a list in live state, such as the session's markers or tracks from the Pro Tools starter's Refresh commands, and scrolls when there are more rows than fit. Set the state key it reads, the command a tap runs (it gets the row as `{{itemTitle}}`, `{{itemIndex}}` and an object's own fields, such as `{{number}}`, as a list deck's keys do), and optionally a state key that names the selected row, which is lit. Lists come with SonicFlow like every other item, with nothing extra to sign up for.

**Presets** let one layout do the same job for several inserts, tracks or sends. Add presets, such as Insert A to Insert E, and the keys each sets, such as `slot` (A to E) and `insert` (1 to 5). Phones show the presets as buttons above the layout. Write `{{slot}}` in a label, such as `Bypass {{slot}}`, and it reads Bypass C under Insert C; a command run from the layout gets the chosen preset's values as inputs, so a key named like one of its inputs fills that input, unless the button's own preset sets it. Every phone shows the same choice, and the Mac remembers it. The Pro Tools starter's **Pro Tools inserts (phone)** surface is an example. The designer warns about a preset with no name, two with the same name, and a key some presets leave out.

Phones show each surface as a tab beside your decks and scale it to fit their screen. **Open on a device** shows a QR code that opens the surface directly, and pairs the phone too while a pairing code is showing.

Other apps can run commands with OSC: send `/sonicflow/run <command id>` to the port set on Connections.

## Team and Sync

A team library is a folder of commands and decks that several Macs share. Make one on the **Team** screen with a shared folder (iCloud Drive, Dropbox, Google Drive or a NAS) or a git repository, then **Invite someone**: they get a code or an invite file.

Members use everything and propose changes; editors change team commands; admins also manage the brand kit and locked settings. When the same file changes on two Macs, both versions are kept until someone chooses on the **Sync** screen.

## Command line

`sonicflow-cli` runs, lints and serves the same library from Terminal. Run it with no arguments for help. `sonicflow-cli probe` records what a DAW's menus and windows show, as Markdown and JSON, to check commands against your version or to attach to a bug report; it only opens, reads and closes.
