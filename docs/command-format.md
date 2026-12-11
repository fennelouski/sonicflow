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
| `presets` | Named sets of input values. |
| `steps` | The steps, in order. |
| `onError` | `"stop"` (default), `"continue"`, or `{ "run": "<cleanup command id>" }`. |
| `requires` | `appVersion` constraint, checked before the first step. |
| `destructive` | Asks to save the session first. |

Unknown fields are kept when the app saves the file.

## Steps

Every step has an `action` and that action's settings (see the action reference). Any step can also have:

| Field | |
|---|---|
| `timeoutMs` | How long to wait for what the step needs. |
| `retries` | Try again this many times before failing. |
| `optional` | A failure is logged and the command carries on. |
| `disabled` | Skipped. |
| `saveAs` | Store the step's result as a variable: `{{name}}` in later steps. |
| `note` | Shown in the editor. |

`flow.if`, `flow.repeat`, `flow.forEach` and `flow.try` hold nested steps in `then`, `else`, `steps` and `catch`.

## Targets

A target describes a control: `role`, `label`, `identifier`, `window`, `index`, and `path` (child indexes from the window down). They're tried in that order, so a label change falls back to the identifier and then the position.

## Variables

`{{name}}` in any text setting is replaced at run time. Names come from inputs, `saveAs`, per-Mac variables set in Settings (such as `{{bounceFolder}}`), and `{{room}}`.

## Scripts

```js
/* @command
{ "schemaVersion": 1, "id": "util-hello", "name": "Say hello", "inputs": [] }
*/
const name = await prompt("Your name", "friend");
await notify(`Hello, ${name}`);
```

The header holds the same fields as a macro, without `steps`.
