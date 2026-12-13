# SoundFlow scripts

SonicFlow runs common SoundFlow scripts as they are. Each `sf.*` call becomes one step, so it gets SonicFlow's waits, retries, timeouts, [renamed-label fixes](packs.md#renamed-labels) and run log. Calls wait for their step to finish, as in SoundFlow, so scripts don't need `await`.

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
| `elementClick()`, `mouseClickElement()` | `ui.click`, `ui.doubleClick` with `clickCount: 2`, `ui.rightClick` with `isRightClick` or `actionName: "AXShowMenu"` |
| `elementWaitFor({ waitType, timeout })` | `wait.element`, `wait.elementGone`, `wait.window` |
| `checkboxSet({ targetValue })` | `ui.setValue` or `ui.click` for Toggle |
| `popupMenuSelect({ menuPath })`, including submenus such as `["plug-in", "EQ", "EQ3 7-Band (mono)"]` | `ui.setValue` on the pop-up menu with the path; renamed-label fixes apply to each name |
| `elementSetTextFieldWithAreaValue({ value })` | `ui.setValue` |
| `.exists`, `.value.value`, `.value.intValue`, `.isCheckBoxChecked`, `.invalidate()` | `ui.exists`, `ui.getValue`; `invalidate` does nothing, because SonicFlow always looks controls up fresh |
| `sf.keyboard.press({ keys, repetitions })`, `sf.keyboard.type({ text })` | `keys.press` for each key in a comma-separated list, `keys.type` |
| `sf.wait({ intervalMs })`, `sf.waitFor({ callback, timeout })` | `wait.time`; `waitFor` checks the callback every 100 ms |
| `sf.soundflow.runCommand({ commandId, props })` | `flow.runCommand` with `props` as inputs. Use a SonicFlow command ID |
| `sf.interaction.displayDialog`, `popupSearch`, `popupText`, `notify` | `input.prompt`, `input.choose`, `input.confirm`, `system.notify` |
| `sf.system.exec({ commandLine })`, `execAppleScript({ script })` | `system.shell`, `system.appleScript` (reviewed once, like any shell or AppleScript step) |
| `sf.clipboard.getText()`, `setText()` | the clipboard steps |
| `sf.file.exists`, `directoryExists`, `directoryGetFiles`, `open` | `files.exists`, `files.list`, `system.openURL` |
| `sf.mouse.setPosition`, `sf.mouse.click` | `mouse.move`, `mouse.click` |
| `event.props` | the command's inputs |
| `log(...)`, `alert(message)`, `confirm(message)`, `globalState`, `throw 0` | the run log, a dialog, yes or no, values kept until SonicFlow quits, a quiet stop |

Every action also takes `onError: "Continue"`, an error callback or an error message as its second argument, and returns `{ success, error }`, as in SoundFlow.

## Not yet

- **Pro Tools track helpers:** `selectedTrackNames`, `trackSelectByName`, `trackGetByName` and the others. Click a track's name with `elementClick`, or use a menu or keyboard step.
- **Other Pro Tools helpers:** `confirmationDialog`, `waitForNoModals`, `audioSuiteOpenPlugin`, `memoryLocationsGoto`, `selectionGet`, `mainCounterDoWithValue`. Use window lookups and menu steps.
- **`sf.app.proTools`:** this uses Avid's scripting SDK, which SonicFlow doesn't connect to yet.
- **Other gaps:**
  - Filters by `whoseValue` or `matches`, and two text filters on one collection.
  - `menuSelector`, right-click pop-ups, and `sf.ui.frontmostApp`.
  - Recursive file listing, and `sf.file` reads and writes.
- **Nested lookups are flattened:** SonicFlow finds a control by role and label anywhere in its window, so `mainWindow.groups.first.buttons.whoseTitle.is("Solo").first` looks for any Solo button. Give the button's own title or description when a window has several.

All of these fail with a plain message naming the call.
