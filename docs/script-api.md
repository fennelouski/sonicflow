# Script API

Scripts are JavaScript, run in JavaScriptCore inside the app. Every function returns a promise; use `await`. Scripts can do everything a macro can, plus loops, logic and text handling. Types for editors are in `ScriptAPI/types/automation.d.ts`.

```js
const daw = app("com.avid.ProTools");
await daw.activate();
await daw.menu("Track", "New...").click();
const dialog = await daw.window("New Tracks").wait({ timeoutMs: 3000 });
await dialog.popUp("Track Format").select("Mono");
await dialog.button("Create").click();
await keys.type(input.trackName ?? "Lead Vox");
await keys.press("return");
```

New > Start from > Scripts has short scripts to begin with, each tested against this API: see `Engine/ScriptTemplates.swift`.

## Apps, windows and controls

- `app(bundleID)`: `activate()`, `launch()`, `quit()`, `isRunning()`, `menu(...path)`, `window(title)`, `windows()`, `press(key)`, `type(text)`.
- `menu(...)`: `click()`, `isEnabled()`, `isChecked()`.
- `window(title)`: `wait()`, `focus()`, `close()`, `move(x, y)`, `resize(w, h)`, and the control finders below.
- Control finders on an app or window: `button(label)`, `popUp(label)`, `checkBox(label)`, `radio(label)`, `textField(label)`, `slider(label)`, `text(label)`, `tab(label)`, `table(label)`, `element({ role, label, identifier, path, index })`. `await window.table("Files").read()` gives `{ columns, rows: [{ cells, selected, values }] }`, where `values` names each cell by its column; every table the label matches is read, so a header table and its rows come back as one.
- Controls: `click()`, `doubleClick()`, `rightClick()`, `set(value)`, `select(value)`, `get()`, `exists()`, `scrollTo()`, `read()` (a table), `wait()`, `waitGone()`.

## Input

- `keys.press("cmd+shift+n")`, `keys.type(text)`, `keys.hold(key)`, `keys.release(key)`.
- `mouse.click(x, y)`, `mouse.move(x, y)`, `mouse.drag(x1, y1, x2, y2)`, `mouse.scroll(dx, dy)`.

## Files and the system

- `files.copy(path, to)`, `files.move(path, to)`, `files.trash(path)`, `files.rename(path, to)`, `files.exists(path)`, `files.readText(path)`, `files.writeText(path, text, { append })`, `files.createFolder(path)`, `files.list(path, pattern)`, `files.zip(path, to)`, `files.reveal(path)`.
- `clipboard.get()`, `clipboard.set(text)`.
- `shell(command)`, `appleScript(source)`, `openURL(url)`, `notify(message, title)`.
- `showDeck(deck, device)` shows a deck, by ID or name, on every Stream Deck and phone, or on the one you named (as Settings and Devices name it). Naming a designed surface shows it on phones; Stream Decks keep their deck.
- `midi.note(note, options)`, `midi.cc(cc, value, options)`, `osc.send(host, port, address, ...args)`.

Packs that use `shell`, `appleScript`, `files.writeText` or the network are reviewed once before their first run.

## Asking and waiting

- `prompt(question, default)`, `choose(question, options)`, `confirm(question)`. `choose("Which marker", [], { fromState: "protools.markers" })` offers a list in live state and gives the chosen item, so `.number` and `.itemTitle` are there. `confirm` returns true or false right away, so it works with or without `await`.
- `wait(ms)`.

## Pro Tools selection and counters

`proTools` reads and sets Pro Tools' edit selection and Main Counter through the Edit window, which must be open. None of it has been tried in Pro Tools yet.

- `proTools.selection()` gives `{ start, end, length, counter }` as the counter shows them, such as `"1:04.000"`. `proTools.setSelection({ start, end, length })` types into the fields you give and leaves the others.
- `proTools.selectionInSamples()` and `proTools.setSelectionInSamples({ start, length })` work in samples: the counter switches to Samples for the read or write and back afterwards. Give `length` alone to keep the start.
- `proTools.counterMode()` and `proTools.setCounterMode("Timecode")` read and switch View > Main Counter. `await proTools.withCounter("Samples", async () => { … })` runs a function in a mode and puts the old one back, even if the function throws.
- `await proTools.forEachSelectedClip(async (clip) => { … }, { minimumLength: 480 })` runs a function on each clip in the selection, on one track: it puts the cursor at the selection's start and presses Control-Tab to select each next clip, gives the function `{ index, start, end }` in samples, selects that clip again after it, and puts the whole selection back at the end. `minimumLength`, in samples, skips short clips such as fades. It gives how many clips it ran on.
- `await proTools.forEachClipInTrack(async (clip) => { … })` does the same for every clip on the selected track, from the session start.
- `proTools.setSelectionInTimecode({ start: "01:00:00:00", length: "00:00:03:00" })` sets the selection in timecode whatever the counter shows, switching to Timecode and back.
- `proTools.nudge()` reads the nudge value, and `proTools.setNudge("00:00:00:01.00")` sets it: the Nudge pop-up's time scale is chosen from how the value is written (`00:00:00:01.00` Timecode, `0:00.100` Min:Secs, `0|0|240` Bars|Beats, `0+01` Feet+Frames, a plain number samples; anything else leaves the scale as it is), then the value is typed into the nudge field. `proTools.setGrid("1/16 note")` chooses from the Grid pop-up. Both need the Grid/Nudge controls showing in the Edit window's toolbar, and say so if they aren't.
- `proTools.markers()` gives the session's markers and memory locations, `[{ number, name, time, selected }]`, from Window > Memory Locations: the window opens for the read and closes again if it was closed, and its columns are found by their titles, so it reads both the layout before Pro Tools 2023.12 and the one after. If the window hides the Numeration or Name column, it says so. `proTools.goToMarker(3)` goes to a location by number with the numeric keypad, with no window; `goToMarker(3, { extend: true })` grows the selection to take it in. `proTools.stepMarker(1)` goes to the next location after the current one, in number order, and `stepMarker(-1)` to the one before. `proTools.addMarker("Bridge", { number: 9 })` adds a location at the playhead with keypad Enter and fills in the New Memory Location dialog. Not yet tried in Pro Tools.
- `proTools.selectedTrackNames()` lists the selected tracks, from the Track List. `proTools.selectTracks(["Vox", "Gtr"])` selects them, by a click near the top-left of each track's name (Command-click after the first); `{ add: true }` keeps the tracks already selected.
- Through Pro Tools' scripting interface (Avid's Pro Tools Scripting SDK, Pro Tools 2023.3 or later), with no clicks and nothing on screen: `proTools.solo(names, value)` and `proTools.mute(names, value)` take `true` (the default), `false` or `"toggle"` and give the new state; `proTools.setTrackState(names, "Record arm", true)` also takes Hidden and Inactive; `proTools.sdkSelectTracks(names, { add })` selects by name; `proTools.tracks("Soloed")` lists tracks as `{ name, type, selected, muted, soloed, recordArmed, hidden }` (All, Selected, Muted, Soloed or VCA); and `proTools.sdk("GetSessionName")` sends any SDK command, by name or number, with an optional body, and gives Pro Tools' answer. See [Pro Tools' scripting interface](pro-tools-sdk.md).
- `await proTools.forEachSelectedTrack(async (name, index) => { … })` selects each selected track on its own in turn, with the same time selection, runs the function, then selects them all again and puts the time selection back, even if the function throws. With `forEachSelectedClip` inside, it covers clips on several tracks, which a single Control-Tab loop can't.

## Other commands, variables and state

- `run(commandID, inputs)` runs another command and waits for it.
- `action(name, params)` runs any action from the action reference.
- `input` holds the command's inputs and per-Mac variables.
- `vars.get(name)`, `vars.set(name, value)` share values with macro steps.
- `state.set(key, value)` changes state that deck buttons react to.
- `log.info`, `log.warn`, `log.error` write to the run log.

Each call shows up in the run log as a step, so a script failure reads like a macro failure: which call, what it was looking for, and why it stopped.

Scripts written for SoundFlow's `sf` API also run. See [SoundFlow scripts](soundflow-scripts.md).

## The editor

As you type, suggestions come from this API's type definitions (`ScriptAPI/types/automation.d.ts`): type a dot after `keys`, `app("…")`, `.window("…")` or a control and the list shows what can follow; press Esc for suggestions anywhere else. `input.` lists the command's inputs. The line under the script shows the signature and description of what you're typing. **Check** looks for syntax errors without running anything. **Insert** adds common lines, such as clicking a menu item, waiting for a window or asking for text, filled in with the command's app; **Click the control under the pointer** gives you three seconds to point at a button in your DAW and adds a line that clicks it. The console under the script shows each step of the last run with its time, what `log()` wrote and the error if it failed, and **Stop** while it runs.

`sonicflow-cli lint` also checks each script's calls without running it: a method that isn't in this API (`keys.pres`, with "Did you mean press?"), an `action("…")` name that isn't in the action reference, and `input.name` that's a near miss of one of the command's inputs (`input.trackNme`). Other `input` names are left alone, since per-Mac variables are there too. It follows calls that start from `keys`, `app("…")`, `input` and the other names above; values you keep in your own variables aren't checked.

## From a macro

A macro's **Test** menu has **Make a script copy**: a new command that runs the same steps as a script, so you can add loops, conditions and your own logic. The macro stays as it is. To copy just one step, right-click it in the step list and choose **Copy as script**. Common steps become readable lines such as `await keys.press("cmd+s")` or `await app("com.avid.ProTools").menu("Track", "New...").click()`; steps with retries, timeouts or other settings become `await action("ui.setValue", {...})` with every setting kept. `{{name}}` values work as before, and step notes become comments.
