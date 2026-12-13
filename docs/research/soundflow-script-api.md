# SoundFlow script API (research, 13 December 2026)

For a compatibility layer that runs common SoundFlow scripts. Sources: the TypeDoc reference at https://soundflow.org/docs/api/globals (types only, and older than what scripts use), SoundFlow's architecture, error-handling, command-template and SFX docs, and a sample of 1,075 public forum topics on forum.soundflow.org that contain code. "Topics" means how many of those 1,075 use a call at least once.

## Conventions every action shares

- **Arguments:** one options object, plus an optional second argument: an error message, or a callback `(err) => void` that is called instead of throwing.
- **Common options:** `onError` (`"ThrowError"` or `"Continue"`; 37 topics use Continue), `onCancel`, `executionMode`.
- **Return value:** an object with `success`, `error` and `userCancelled`.
- **Throwing:** actions throw by default. `throw 0` stops a script silently (43 topics).
- **Templates:** command templates get their values as `event.props` (21 topics).

## Most-used calls

| Call | Topics | Notes |
|---|---|---|
| `.whoseTitle.is("X").first` | 218 / 262 | Collection filter. Other filters: whoseRole 63, whoseDescription 36, whoseValue 25, startsWith 24, contains 18, endsWith 9 |
| `.invalidate()` | 210 | Clears cached nodes and returns the node, so calls can chain. Can be a no-op if lookups are always live |
| `.elementClick()` | 204 | AX press. Optional `actionName` (AXPress, AXShowMenu…) |
| `sf.ui.<app>.appActivateMainWindow()` | 185 | |
| `.elementWaitFor({waitType, timeout})` | 139 | `waitType` is `"Appear"` or `"Disappear"` |
| `<app>.menuClick({menuPath})` | 144 | `targetValue` is Enable, Disable or Toggle; `looseMatch` |
| `.popupMenuSelect({menuPath})` | 130 | Or `menuSelector`; `isRightClick`, modifier flags, `useWildcards` |
| `sf.keyboard.press({keys})` | 129 | `repetitions`; comma-separated sequences such as `"down, down"`; `numpad enter` |
| `.windows` / `.floatingWindows` / `.mainWindow` | 126 / 122 | |
| `sf.ui.proTools.selectedTrack` / `selectedTrackNames` | 107 / 66 | Pro Tools only |
| `sf.wait({intervalMs})` | 104 | |
| `.value.value`, `.exists`, `.allItems` | 156 / 118 / 107 | |
| `sf.soundflow.runCommand({commandId, props})` | 74 | Maps to `flow.runCommand` with inputs |
| `trackSelectByName({names, deselectOthers})` | 69 | Pro Tools only |
| `getMenuItem(...).isMenuChecked` | 57 | |
| `.mouseClickElement({relativePosition, anchor})` | 61 | |
| `trackGetByName({name})` | 49 | Returns `{track}`, null when not found |
| `.elementSetTextFieldWithAreaValue({value})` | 48 | |
| `sf.keyboard.type({text})` | 41 | |
| `sf.ui.app(bundleID)` | 39 | Any app; Logic is the most common |
| `.checkboxSet({targetValue})` | 39 | |
| `sf.ui.proTools.waitForNoModals()` | 27 | |
| `sf.interaction.displayDialog({prompt, buttons, defaultAnswer})` | 19 | Returns `{button, text}` |
| `sf.system.exec({commandLine})` | 13 | Returns `{result, exitCode}`. Needs the shell permission |
| `sf.file.*`, `sf.clipboard.*`, `sf.interaction.notify`, `popupSearch` | <15 each | |
| Globals `log`, `alert`, `globalState` | 95 / 29 / 32 | |

## Element model

- `sf.ui` holds typed apps (`proTools`, `abletonLive`, `finder`, `izotope`, `frontmostApp`…) and `app(bundleID)`.
- Every element has collections such as `buttons`, `windows`, `groups`, `children`, `popupButtons`, `checkBoxes` and `textFields`.
- Each collection filters with `whoseTitle`, `whoseRole`, `whoseDescription`, `whoseValue` or `whoseLabel`, followed by `.is`, `.startsWith`, `.endsWith`, `.contains` or `.matches`. Filters chain, and `.first` picks a single element.
- Elements also expose `title.value`, `value.value`, `exists`, `isEnabled`, `isCheckBoxChecked`, `frame` and `getString(attr)`.
- Pro Tools-only helpers (track lists, AudioSuite, memory locations, counters) wrap menus and UI queries. Separately, `sf.app.proTools.*` calls the Pro Tools SDK and isn't publicly documented.

## Plan for SonicFlow

1. Cover the conventions, `sf.ui.app`/`proTools` with `menuClick`, the collection and filter chain down to `elementClick`, `elementWaitFor`, `exists` and `value`, plus `sf.keyboard`, `sf.wait`, `sf.soundflow.runCommand`, `sf.interaction.displayDialog`, `log`, `alert`, `globalState` and `throw 0`. That should run most short forum scripts.
2. Then the Pro Tools track helpers through the Edit window's track list, and `popupMenuSelect`.
3. Leave out `sf.app.proTools` until PTSL support exists.
