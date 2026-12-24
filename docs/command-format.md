# Command format

A macro is one JSON file in `commands/`. A script is one `.js` file that starts with a JSON header in a comment. Files are UTF-8 with sorted keys, so diffs stay small.

```json
{
  "schemaVersion": 1,
  "id": "01J8Z3K9Q2",
  "name": "New vocal track",
  "app": "com.avid.ProTools",
  "version": 3,
  "tags": ["tracking", "vocals"],
  "inputs": [
    { "key": "trackName", "type": "text", "prompt": "Track name", "default": "Lead Vox" }
  ],
  "steps": [
    { "action": "menu.click", "path": ["Track", "New..."] },
    { "action": "wait.window", "title": "New Tracks", "timeoutMs": 3000 },
    { "action": "ui.setValue", "target": { "role": "popUpButton", "label": "Track Format" }, "value": "Mono" },
    { "action": "ui.click", "target": { "role": "button", "label": "Create" } },
    { "action": "keys.type", "text": "{{trackName}}" },
    { "action": "keys.press", "key": "return" }
  ],
  "onError": "stop",
  "requires": { "appVersion": ">=2024.3" }
}
```

## Fields

| Field | |
|---|---|
| `schemaVersion` | File format version. Older files are migrated when read. |
| `id` | Stable ID. Decks, triggers and other commands refer to it. |
| `name` | Shown everywhere. |
| `app` | Bundle ID of the app the command is for. Commands for the same app run one at a time. |
| `version` | Bumped on every save. The last 20 versions are kept in `history/`. |
| `tags`, `summary`, `icon`, `favorite` | For search and the library list. |
| `inputs` | Values asked for at run time: `text`, `number`, `choice` (with `options`), `bool`, `file`. |
| `presets` | Named sets of input values. See below. |
| `steps` | The steps, in order. |
| `onError` | `"stop"` (default), `"continue"`, or `{ "run": "<cleanup command id>" }`. |
| `requires` | `appVersion` constraint, checked before the first step. |
| `destructive` | Asks to save the session first. |

Unknown fields are kept when the app saves the file.

## Variables

`{{name}}` in any step setting is replaced with a variable: an input, a step's `saveAs` result, a value passed by a trigger (`{{triggerFile}}`, `{{dialSteps}}`) or a machine value such as `{{room}}`. `{{track.name}}` reads inside an object. `{{name ?? 1}}` uses `1` when the variable isn't set. A setting that is exactly one placeholder keeps the variable's type, so `"times": "{{dialSteps ?? 1}}"` is a number.

## Presets

A preset runs the command with saved answers, so one "New vocal track" command can be "Backing vocal" on one key and "Talkback" on another:

```json
"presets": [
  { "id": "backing-vocal", "name": "Backing vocal", "inputs": { "trackName": "BV" } },
  { "id": "talkback", "name": "Talkback", "inputs": { "trackName": "TB" } }
]
```

Anywhere a command ID goes (deck keys, triggers, OSC, `flow.runCommand`, the command line), `<command id>#<preset>` runs a preset, such as `01J8Z3K9Q2#talkback`. The part after `#` matches the preset's `id`, or its name ignoring case when it has no `id`. Give presets an `id` so renaming one doesn't break the keys that use it. Inputs a preset leaves out are asked for as usual, and inputs passed in by the caller win over the preset's.

## Steps

Every step has an `action` and that action's settings (see the action reference). Any step can also have:

| Field | |
|---|---|
| `timeoutMs` | How long to wait for what the step needs. |
| `retries` | Try again this many times before failing. |
| `optional` | A failure is logged and the command carries on. |
| `failMessage` | What to say when this step fails, such as "Select a track first". It leads the failure message, and what went wrong follows. On a block such as `flow.if`, it covers the steps inside that have none. |
| `disabled` | Skipped. |
| `appVersions` | Only run on these versions of the command's app (or the step's own `app`), such as `"<13"` or `">=12, <12.3"`. Other versions skip the step, so two steps can press a key that changed between versions. If the app's version can't be read, the step stops the command. |
| `saveAs` | Store the step's result as a variable: `{{name}}` in later steps. |
| `note` | Shown in the editor. |

`flow.if`, `flow.repeat`, `flow.forEach` and `flow.try` hold nested steps in `then`, `else`, `steps` and `catch`.

## Targets

A target describes a control: `role`, `label`, `identifier`, `window`, `index`, and `path` (child indexes from the window down). They're tried in that order, so a label change falls back to the identifier and then the position.

`window` is a title, with `*` and `?` wildcards, or `@dialog` for whichever dialog, modal window or sheet is open, whatever its title. Save sheets differ between apps, so `{ "role": "textField", "window": "@dialog", "index": 0 }` finds the name field of any of them.

`value` matches the control's current value, with the same wildcards: `{ "role": "popUpButton", "window": "Playback Engine", "value": "* Samples" }` is the buffer-size pop-up whatever size it shows. Because the value changes with the control, a target with one also checks the control is as the command expects before it acts.

`within` limits the search to the inside of another control whose label matches, such as one Pro Tools track's header. Labels and `within` take `*` and `?` wildcards:

```json
{ "role": "button", "label": "Mute", "window": "Edit: *", "within": "Lead Vox - * Track" }
```

`inside` lists the controls it's in, outermost first, each found within the one before, for what a single label can't say. `direct` keeps to the last one's own children:

```json
{ "role": "button", "label": "Insert selector B", "window": "Mix: *",
  "inside": [{ "role": "group", "label": "Lead Vox - * Track" }, { "role": "group", "label": "Inserts A-E" }] }
```

`ui.click` normally presses a control the way VoiceOver does. Add `"modifiers": "cmd"` (or `shift`, `opt`, `ctrl`) to click it with the pointer while holding keys, `"mouse": true` to click it with the pointer, and `offsetX`/`offsetY` to click at a point measured from its top-left corner. Pro Tools needs this to select tracks: pressing a track's name opens Rename instead.

Menu paths (`menu.click`, and a list given to `ui.setValue` on a pop-up) match titles regardless of case, and `...` matches `…`. If no title matches exactly, one that differs only in hyphens or spaces is chosen, so `plugin` finds `plug-in`.

## Variables

`{{name}}` in any text setting is replaced at run time. Names come from inputs, `saveAs`, per-Mac variables set in Settings (such as `{{bounceFolder}}`), and `{{room}}`. A `system.calculate` step works out a number from them, such as `{ "action": "system.calculate", "expression": "tempo + 1", "saveAs": "tempo" }`. Its `expression` isn't filled in beforehand: it reads names itself, bare or in braces, so a name that isn't set stops the step with an error rather than leaving a gap. `{{tempo ?? 120}}` gives 120 when `tempo` isn't set.

## Scripts

```js
/* @command
{ "schemaVersion": 1, "id": "util-hello", "name": "Say hello", "inputs": [] }
*/
const name = await prompt("Your name", "friend");
await notify(`Hello, ${name}`);
```

The header holds the same fields as a macro, without `steps`.
