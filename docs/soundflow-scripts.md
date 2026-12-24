# SoundFlow scripts

Common SoundFlow scripts are built to run unchanged in SonicFlow; none has been tried on a Mac yet. Each `sf.*` call becomes one step, so it gets SonicFlow's waits, retries, timeouts, [renamed-label fixes](packs.md#renamed-labels) and run log. Calls wait for their step to finish, as in SoundFlow, so scripts don't need `await`.

## Bringing a script across

- **Library > New > Paste SoundFlow script…**: paste the script, name it, and see what won't run yet before you add it.
- Open a SoundFlow `.js` file in SonicFlow, or drag it onto the app.
- From a terminal:

```
sonicflow-cli import-soundflow "Bounce mix.js" --name "Bounce mix"
```

The import picks the app from the script's first `sf.ui.proTools`, `sf.ui.logic`, `sf.ui.abletonLive` or `sf.ui.app("…")`. It lists each line that uses a call SonicFlow can't run yet, with what to do instead. You can still add the script and change those lines in the script editor.

## What works

| SoundFlow | Runs as |
|---|---|
| `sf.ui.proTools`, `sf.ui.logic`, `sf.ui.abletonLive`, `sf.ui.finder`, `sf.ui.app("bundle id")` | that app |
| `appActivate()`, `appActivateMainWindow()`, `appEnsureIsRunning()`, `isRunning` | `app.activate`, `app.launch`, `app.isRunning` |
| `menuClick({ menuPath, targetValue })` | `menu.click`; Enable and Disable only click when the checkmark needs to change |
| `getMenuItem(...path).isMenuChecked`, `.isEnabled`, `.exists`, `.elementClick()` | `menu.isChecked`, `menu.isEnabled`, `menu.click` |
| `windows.whoseTitle.is("X").first`, `mainWindow`, `focusedWindow`, `windows.allItems` | a window; `allItems` lists open windows |
| `.allItems` and `.count` on controls, such as `popupButtons.whoseDescription.startsWith("Insert selector").allItems` | `ui.list`; each item then targets its own match, and `title.value` reads its title |
| `buttons`, `popupButtons`, `checkBoxes`, `textFields`, `groups`, `children`, … `.whoseTitle`, `.whoseDescription`, `.whoseLabel`, `.whoseRole` with `.is`, `.startsWith`, `.endsWith`, `.contains`, then `.first` | a control target: role, label (wildcards for startsWith, endsWith and contains) and window |
| `elementClick()` | `ui.click`; `ui.rightClick` with `actionName: "AXShowMenu"` |
| `mouseClickElement({ isShift, isCommand, isOption, isControl, relativePosition })` | `ui.click` with the pointer, holding those keys, at `relativePosition` from the top-left corner (other anchors aren't supported yet); `ui.doubleClick` with `clickCount: 2`, `ui.rightClick` with `isRightClick` |
| A control's own collections, such as `track.buttons.whoseTitle.is("Mute").first`, `outlines.first.rows` or `table.children.whoseRole.is("AXRow").allItems[1].children…` | a target with `within` or `inside` set, so only that control's inside is searched, however deep the chain goes. `children` lists a control's own children, not everything further down |
| `elementWaitFor({ waitType, timeout })` | `wait.element`, `wait.elementGone`, `wait.window` |
| `checkboxSet({ targetValue })` | `ui.setValue` or `ui.click` for Toggle |
| `popupMenuSelect({ menuPath })`, including submenus such as `["plug-in", "EQ", "EQ3 7-Band (mono)"]` | `ui.setValue` on the pop-up menu with the path; renamed-label fixes apply to each name. With `isRightClick: true`, `ui.rightClick` with `item`, which opens the control's context menu and chooses the item, such as `["Commit..."]` on a track name. Not yet tried on a Mac |
| `popupMenuSelect({ menuSelector })`, `popupMenuFetchAllItems().menuItems` | `ui.popUpItems` opens the menu, reads each item's `path` and closes it; the function picks one, which `ui.setValue` then chooses. With `isOption`, `isShift` and so on, `popupMenuSelect` holds those keys while it chooses, so Pro Tools can change every track. With `isRightClick: true`, both use the control's right-click menu. Not yet tried in Pro Tools |
| `frame`, `position`, `isEnabled`, `role`, `title` and `description` on a control; `frame` on a window | `ui.list` with `details` |
| `trackListMenu({ menuItemName })`, `trackOpenListPopupMenu().popupMenu.menuClickPopupMenu({ menuPath })` | Show, Hide and Show Only for all, selected, inactive, audio, MIDI, instrument, aux and VCA tracks, through Pro Tools' scripting interface (2023.12 or later). Other items stop with advice. Not yet tried in Pro Tools |
| `elementSetTextFieldWithAreaValue({ value })` | `ui.setValue` |
| `.exists`, `.value.value`, `.value.intValue`, `.isCheckBoxChecked`, `.invalidate()` | `ui.exists`, `ui.getValue`; `invalidate` does nothing, because SonicFlow always looks controls up fresh |
| `sf.keyboard.press({ keys, repetitions })`, `sf.keyboard.type({ text })` | `keys.press` for each key in a comma-separated list, `keys.type` |
| `sf.wait({ intervalMs })`, `sf.waitFor({ callback, timeout })` | `wait.time`; `waitFor` checks the callback every 100 ms |
| `sf.soundflow.runCommand({ commandId, props })` | `flow.runCommand` with `props` as inputs. Use a SonicFlow command ID |
| `sf.interaction.displayDialog`, `popupSearch`, `popupText`, `notify` | `input.prompt`, `input.choose`, `input.confirm`, `system.notify` |
| `sf.system.exec({ commandLine })`, `execAppleScript({ script })` | `system.shell`, `system.appleScript` (reviewed once, like any shell or AppleScript step) |
| `sf.clipboard.getText()`, `setText()` | the clipboard steps |
| `sf.file.exists`, `directoryExists`, `directoryGetFiles` (with `isRecursive`), `directoryCreate`, `readText`, `writeText`, `readJson`, `writeJson`, `copy`, `move`, `delete`, `copyToClipboard`, `open` | the file steps and `system.openURL`. `delete` moves the file to the Trash. A script from a pack that writes text files or deletes is reviewed once, like a shell step |
| `sf.interaction.selectFile`, `selectFolder`, `selectFromList` | macOS's own pickers, or `input.choose` when only one item can be picked. Cancel stops the script. Not yet tried on a Mac |
| `sf.app.proTools…` | Pro Tools' scripting interface, with `tracks.allItems` and `memoryLocations.allItems`: see [Pro Tools' scripting interface](pro-tools-sdk.md) |
| `.matches(/…/)`, and two text filters on one collection | the controls are listed, then each is checked |
| `isPlaying`, `trackShowByName`, `trackVisibilityHideSelected`, `mainWindow.sessionPath` | Pro Tools' scripting interface, 2023.12 or later for showing and hiding |
| `dialogWaitForManual`, `newMemoryLocationDialog`, `trackGetVisibleTracks`, `trackGetSelectedTracks`, `trackOutputSelect`, `mainWindow.title` | a window, the tracks, or the track's output pop-up |
| `sf.ui.frontmostApp`, `sf.ui.finder.selectedPaths`, `firstSelectedPath`, `sf.system.newGuid()`, `sf.app.launch({ path })` | the app in front, the files selected in Finder, a new ID, and opening an app by its path |
| `sf.mouse.getPosition`, `setPosition`, `click`, `simulateDrag({ startPosition, endPosition, isOption })` | `mouse.position`, `mouse.move`, `mouse.click`, and `mouse.drag`, which holds the keys until the button is up |
| Pro Tools tracks: `visibleTrackNames`, `trackNames`, `visibleTrackHeaders`, `selectedTrackNames`, `selectedTrack`, `selectedTrackHeaders`, `selectedTrackCount`, and `selectedTracks` with `names`, `count`, `trackHeaders` and `firstTrack` | `ui.list` of the Edit window's track headers, and of the Track List rows titled "Selected. …". `trackNames` only lists tracks that aren't hidden |
| `trackGetByName({ name })` → `{ track }`, `trackSelectByName({ names, deselectOthers })`, `trackSetMuteByName`, `trackSetSoloByName({ trackNames, targetValue })`, `trackDeselectAll()` | the track's header; deselecting Option-clicks the first selected name; selecting Command-clicks each name after the first; `track.trackSelect()`, `trackSetMute({ targetValue })`, `trackSetSolo({ targetValue })`, `longName`, `titleButton`, `muteButton`, `soloButton`, `isMuted`, `isSoloed` |
| `audioSuiteOpenPlugin({ category, name })` → `{ window }`, `getAudioSuiteWindow(name)`, `firstAudioSuiteWindow`, `window.audioSuiteRender()` | AudioSuite > category > name, or Pro Tools Search (Pro Tools 2022.4 and later) when there's no category; the window is matched as `Audio*Suite: <name>*`; Render clicks the Render button and waits for the progress dialog to close, unless `waitForRenderEnd: false`. Not yet tried in Pro Tools. |
| `selectionGet()`, `selectionSet({ selectionStart, selectionEnd, selectionLength })`, `selectionGetInSamples()`, `selectionSetInSamples(...)`, `mainCounterSetValue({ targetValue })` → `{ oldValue }`, `mainCounterDoWithValue({ targetValue, action })`, `getCurrentTimecode()` → `{ stringValue }` | the Edit window's Main Counter and Edit Selection fields; setting clicks a field, types and presses Return, and only the fields you give change; the samples calls switch View > Main Counter to Samples and back, unless `skipCounter: true`. Edit Selection Start and End are named from SoundFlow's API, not yet seen in Pro Tools. Not yet tried in Pro Tools. |
| `confirmationDialog`, `confirmationButtonDialog` | Whichever dialog Pro Tools has open with at least one button, since it also leaves blank hidden windows. `okButton`, `deleteButton`, `buttons.whoseTitle.is(...)`, `exists` and `elementWaitFor` (including `waitType: "Disappear"`) work on it. On the Mac, an untitled window with a button counts as a dialog, and so does a titled one whose own buttons include OK or Cancel. Not yet tried in Pro Tools. |
| `mixWindow` | Pro Tools' Mix window. With only that window open, `trackGetByName` gives the track's strip in it |
| `trackInsertOrSendSelect`, `trackInsertToggleShow` → `{ window }`, `trackInsertToggleBypass`, `trackInsertToggleActive`, `insertButtons`, `insertSelectorButtons`, `sendButtons`, `sendSelectorButtons` | On a track header, inserts and sends A to J (numbers 1 to 10). `trackInsertOrSendSelect` follows `pluginPath` when the menu has it, and otherwise finds its last item by name, wherever the menu keeps it, so a path that says `plug-in` also works where Pro Tools 2024.10 and later say `plugin`. It replaces a plug-in already on the slot, and with `selectForAllSelectedTracks` it does the same on each selected track in turn. `skipWhenValueIs` skips a track whose selector already shows that value. `pluginSelector` isn't supported; pass a `pluginPath`. `trackInsertToggleShow` clicks the insert, and `trackInsertToggleBypass` Command-clicks it; with `targetValue: "Enable"` or `"Disable"` they leave an insert that is already open or bypassed alone. The send controls have the same titles as the inserts (Send selector A, Send Assignment A), as a public SoundFlow error report shows; none of these has been tried in Pro Tools yet. |
| `selectionGetInfo`, `selectionDoStartAndEndOfSelection` | `selectionGetInfo().isEmpty` is true when Edit > Trim Clip > To Selection is greyed out, the test SoundFlow's staff use for whether the selection holds audio; its other fields stop with advice. `selectionDoStartAndEndOfSelection` runs `doStartAction` with the selection at its start and `doEndAction` at its end, each a point or `markLength` samples long (the end one ends at the selection's end), then puts the selection back. Not yet tried in Pro Tools. |
| `toolsSelect({ tool })`, `editModeSet({ mode })` | Pro Tools' default keys: Command-1 to 7 for Zoomer, Trim, Selector, Grabber, Scrubber, Pencil and Smart; Option-1 to 4 for Shuffle, Slip, Spot and Grid. Only choosing one is supported, not `action: "Toggle"` or `"Disable"`. Not yet tried in Pro Tools. |
| `memoryLocationsGoto({ memoryLocationNumber })`, `memoryLocationsGotoDelta({ delta })`, `memoryLocationsCreate({ memoryLocationNumber, name })`, `memoryLocationsEnsureWindow({ action, restoreWindowOpenState })`, `memoryLocationsShowWindow()`, `memoryLocationsWindow`, `sf.proTools.memoryLocationsFetch()` → `{ collection: { List } }` | period, the number and period on the numeric keypad; a delta steps from the location the Memory Locations window shows as current, in number order; Create presses keypad Enter and fills New Memory Location's number (its first text field) and name (its second), then clicks OK; the window opens from Window > Memory Locations, and closes again after the action with `restoreWindowOpenState`; Fetch reads the window's table and gives each location's `number`, `name` and `mainCounterValue`. With `extendSelection`, the selection is read in samples, the location recalled, and the selection set from the earlier start to the later end. Not yet tried in Pro Tools. |
| `selectionSetTimecode({ selectionStart, selectionEnd, selectionLength })`, `nudgeSet({ value })` → `{ value }`, `gridSet({ gridValueName })` | the counter goes to Timecode for the selection and back; the Edit window's "Grid/Nudge Cluster": the "Nudge value" pop-up's time scale follows the value's format, the value is typed into the nudge field, and the "Grid Value" pop-up takes the grid name. The titles come from SoundFlow users' scripts and aren't yet checked in Pro Tools |
| `sf.surfaces.get(id)`, `.defaultInstance`, `.setState({...})`, `.setDefaultState`, `.setFormStateIn`, `.state`, `.show({ device })`, `event.surface` | a SonicFlow surface, named by the part of SoundFlow's ID after the last colon; state goes to `surface.<id>.<key>`, which labels show and faders can follow; `show` opens it on every phone, or on the one named with `sf.devices.mobile.getByName("…")`; `event.surface` is the surface a command ran from. Every phone shares one instance, and `hide` isn't supported: show another deck instead. |
| `clipDoForEachSelectedClip({ action, minimumLength })` → `{ clipCount }`, `clipDoForEachClipInTrack(...)`, `clipDoForEachClip({ scope })` | one track at a time (the track loop starts from the session start, and `scope` is `"InSelection"` or `"InTrack"`); with `onError: "Continue"` a clip whose action fails is logged and the loop goes on: it saves the selection, puts the cursor at its start and presses Control-Tab to select each next clip, until a clip starts past the selection's end. The action gets `{ index, start, end }` in samples, each clip is selected again after its action, and the selection is put back at the end. `minimumLength`, in samples, skips short clips such as fades. Not yet tried in Pro Tools. |
| `event.props` | the command's inputs |
| `log(...)`, `alert(message)`, `confirm(message)`, `globalState`, `throw 0` | the run log, a dialog, yes or no, values kept until SonicFlow quits, a quiet stop |

Every action also takes `onError: "Continue"`, an error callback or an error message as its second argument, and returns `{ success, error }`, as in SoundFlow.

## Not yet

- **Some Pro Tools track helpers:** `trackOpenPlugin` isn't a SoundFlow call; open a plug-in with `trackInsertToggleShow`. `trackScrollToView` uses Track > Scroll to Track, typing the track's name. A track has to be on screen to be selected, muted or soloed. The track helpers that are supported haven't been run against Pro Tools yet; they use control titles collected from public SoundFlow scripts and may need label fixes.
- **Other Pro Tools helpers:** `audioSuiteSetOptions` and `colorsSelect`. Of `selectionGetInfo`'s fields only `isEmpty` is read. Use window lookups and menu steps.
- **Other gaps:** `sf.file.readXml`.

All of these fail with a plain message naming the call.
